// Natural games plus a single paired intervention. Alternative futures
// never replace the actual outcome on an identical pre-action input.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {isMainThread,workerData} from 'node:worker_threads'
import {fileURLToPath} from 'node:url'
import {engine,load,safe,record,dispatch,serve,begin,roll,pairName} from './eve-lab.mjs'
import {read,immutable,replica,hash,fingerprint} from './eve-snapshot.mjs'
import {matchedFutures,measureFutures} from './eve-futures.mjs'
import {collect,resume,verify} from './eve-resume.mjs'
import {reserved} from './eve-audit.mjs'
import {review} from '../evaluation/review.js'
import {visiblePosition} from '../solo/public-view.js'
import {scoreField} from '../solo/equity.js'
import {encode,scale,dimensions} from '../solo/equity-input.js'

const trace=(tag,k)=>path.join(safe(tag),'forks',k+'.json')
const offsets=[3,7,15,30,60]
function frames(e,m,at){
  const g=begin(e,m.seed,m.flip),out=[]
  let j=0
  for(const dt of offsets){
    const t=at+dt*e.TICK_RATE
    if(t>=m.end)break
    while(m.moves[j]&&m.moves[j][1]<t){
      const [s,when,...op]=m.moves[j++]
      e.advance(g,when-g.tick)
      assert.equal(e.act(g,s,e.unpack([when,...op])),'')
    }
    e.advance(g,t-g.tick)
    assert.equal(g.phase,'battle')
    out.push(encode(visiblePosition(g)).map(x=>Math.round(Math.max(-31,Math.min(31,x))*scale)))
  }
  while(j<m.moves.length){
    const [s,when,...op]=m.moves[j++]
    e.advance(g,when-g.tick)
    assert.equal(e.act(g,s,e.unpack([when,...op])),'')
  }
  e.advance(g,m.end-g.tick)
  assert.equal(g.phase,'over')
  assert.equal(g.winner,m.w)
  assert.deepEqual([g.p.stat.byCard,g.z.stat.byCard],m.uses)
  return out
}
function choose(r){
  const [first,...other]=r.comparison
  let best,margin=-Infinity
  for(const q of other){
    const diff=q.samples.map((v,i)=>v-first.samples[i])
    const gap=q.mean-first.mean-.25*(Math.max(...diff)-Math.min(...diff))
    if(gap>margin){margin=gap;best=q}
  }
  return best&&{other:best.move,margin,original:first.mean,candidate:best.mean}
}
function fork(a,b,seed,flip,models,futures){
  const turn=Math.floor(seed/4)%2
  const bucket=new Set()
  const {original,marks}=collect(a,seed,flip,({g,cmd,side})=>{
    if(!cmd||!side)return
    const at=(g.tick-g.start)/a.TICK_RATE
    const k=Math.floor((at-(seed%17))/45)
    if(k<0||bucket.has(side+k))return
    bucket.add(side+k)
    const [score,coef]=models[side]
    const r=review(g,side,cmd,score,coef,true)
    if(!r)return
    const q=choose(r)
    if(q)return {...q,at}
  },b)
  if(!marks.length||!original.w||original.err.length)return {original,probe:null}
  // Balance factions, preserve low-margin controls. The outcome is never
  // consulted to choose the point, the side, or the replacement action.
  const wanted=marks.filter(m=>m.side===(turn?'p':'z'))
  const pool=wanted.length?wanted:marks
  pool.sort((a,b)=>b.key.margin-a.key.margin||a.tick-b.tick)
  const selected=seed%3===0?(seed*113)%pool.length:0
  const m=pool[selected],{side,tick}=m,choice=m.key
  verify(m,original)
  const alt=resume(m,choice.other)
  if(!alt.w||alt.err.length)return {original,probe:null}
  if(choice.other)assert.deepEqual(alt.moves[0],[side,...a.pack(tick,choice.other)])
  const future={...alt,seed,flip,moves:original.moves.slice(0,m.i).concat(alt.moves)}
  const u=frames(a,original,tick),v=frames(a,future,tick)
  const n=Math.min(u.length,v.length)
  const pairs=[]
  for(let i=0;i<n;i++)if(u[i].some((x,j)=>x!==v[i][j]))pairs.push([offsets[i],u[i],v[i]])
  const delta=Number(alt.w===side)-Number(original.w===side)
  return {original,probe:{seed,flip,side,tick,...choice,played:m.expected,y:+(original.w==='p'),
    replacement:+(alt.w==='p'),delta,pairs,branches:matchedFutures(m,choice.other,futures-1)}}
}
function varied(e,level){
  if(level===3)return e
  return {...e,player:(s,_,key)=>e.player(s,level,key),decision(g,b){
    if(g.phase==='ready'||g.phase==='battle')b.level=3
    return e.decision(g,b)
  }}
}
async function worker(){
  const {tag,parents,first,corrections,diversity,futures}=workerData
  const models=await Promise.all(parents.map(async name=>{
    const e=await engine(name),net=(await load(name,'solo/position.js')).position
    return {e,value:[scoreField(net),net.calibration]}
  }))
  serve(seed=>{
    const offset=seed-first
    const one=models[offset%models.length],two=models[Math.floor(offset/models.length)%models.length]
    const pair=[]
    let probe=null
    for(const flip of [0,1]){
      const [a,b]=flip?[two,one]:[one,two]
      const mix=diversity&&offset%4===3
      const p=varied(a.e,mix?1+flip:3),z=varied(b.e,mix?2-flip:3)
      if(!reserved(seed)&&corrections&&offset%corrections===0&&flip===Math.floor(seed/2)%2){
        const x=fork(p,z,seed,flip,{p:a.value,z:b.value},futures)
        pair.push(x.original);probe=x.probe
      }else pair.push(roll(p,seed,flip,{other:z,brief:true}))
    }
    record(trace(tag,seed),{seed,probe})
    record(pairName(tag,seed),pair)
    return pair.map(m=>m.w).join('/')+' '+(probe?.delta??'-')
  })
}
export async function generate({tag,parents,first,pairs,workers,corrections=1,diversity=true,futures=1}){
  const dir=safe(tag)
  assert(parents.length)
  const refs=parents.map(replica)
  assert(Number.isSafeInteger(futures)&&futures>0&&futures<=33)
  const inputs=hash(['eve-population','eve-futures','eve-resume','eve-lab'].map(file=>fs.readFileSync(new URL('./'+file+'.mjs',import.meta.url),'utf8').replaceAll('\r\n','\n')).join('\0'))
  const cfg={tag,parents,refs,first,pairs,corrections,diversity,inputs,futures,mode:'population',rules:refs[0].rules,
    ai:refs[0].ai,hash:hash(JSON.stringify(refs)),collector:hash(fs.readFileSync(fileURLToPath(import.meta.url),'utf8').replaceAll('\r\n','\n'))}
  for(const x of [first,pairs,workers])assert(Number.isSafeInteger(x)&&x>0)
  assert(Number.isSafeInteger(corrections)&&corrections>=0)
  for(const folder of ['forks','pairs'])fs.mkdirSync(path.join(dir,folder),{recursive:true})
  const marker=path.join(dir,'manifest.json')
  if(!fs.existsSync(marker))for(const key of ['solo','shared','package.json'])
    fs.cpSync(path.join(safe(parents[0]),key),path.join(dir,key),{recursive:true})
  immutable(marker,cfg)
  assert.equal(fingerprint(tag),refs[0].digest)
  const seeds=Array.from({length:pairs},(_,i)=>first+i)
  await dispatch(new URL(import.meta.url),seeds.filter(k=>!fs.existsSync(pairName(tag,k))||!fs.existsSync(trace(tag,k))),workers,cfg,10)
  const changes=seeds.map(k=>read(trace(tag,k)).probe).filter(Boolean)
  const count=n=>changes.filter(k=>k.delta===n).length
  const stats={games:2*pairs,changed:changes.length,improved:count(1),worsened:count(-1),same:count(0),futures:measureFutures(changes)}
  record(path.join(dir,'countermoves.json'),{rules:cfg.rules,width:dimensions,scale,stats,changes})
  console.log(tag,stats)
  return stats
}
if(!isMainThread)await worker()
else if(process.argv[1]&&fileURLToPath(import.meta.url)===path.resolve(process.argv[1])){
  const args=process.argv.slice(2)
  const futures=Number(args.find(s=>s.startsWith('--futures='))?.split('=')[1]??1)
  const [tag,first,pairs,workers,rate,...parents]=args.filter(s=>!s.startsWith('--futures='))
  await generate({tag,first:+first,pairs:+pairs,workers:+workers,corrections:+rate,parents,futures})
}
