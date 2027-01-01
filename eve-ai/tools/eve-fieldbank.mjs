// Rebuild grouped board examples from complete pairs. Labels look forward,
// observations do not. One seed is one indivisible train/development unit.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {isMainThread,workerData} from 'node:worker_threads'
import {begin,dispatch,engine,serve,summary,safe,pairName,record} from './eve-lab.mjs'
import {globalCount,rowNames,formation} from './eve-formation.mjs'
import {CARDS,ROWS,TICK_RATE as H} from '../shared/cards.js'
import {RULE_VERSION} from '../shared/version.js'
import {inspect} from '../solo/board.js'
import {revenue} from '../solo/features.js'
import {boardValue,deckValue} from '../solo/value.js'
import {AI_VERSION} from '../solo/version.js'
import {perception} from '../solo/perception.js'
const [tag,workers,...labels]=process.argv.slice(2)
const read=f=>JSON.parse(fs.readFileSync(f))
const dir=safe(isMainThread?tag:workerData.tag)
const metaFile=path.join(dir,'bank.json'),width=globalCount+ROWS*rowNames.length
const bytes=2,scale=1024,header=6+2*ROWS,stride=width+header
const cadence=3*H,ahead=6*cadence
const file=id=>path.join(dir,'cases',id+'.i16')
const version=()=>{const h=createHash('sha256')
 for(const name of ['eve-fieldbank','eve-formation','eve-lab'])
   h.update(fs.readFileSync(new URL('./'+name+'.mjs',import.meta.url)))
 return h.digest('hex')
}
const codec=x=>Math.round(Math.max(-31,Math.min(31,x))*scale)
const atomic=(id,buf)=>{
  const dst=file(id),tmp=dst+'.tmp-'+process.pid
  fs.writeFileSync(tmp,buf)
  fs.renameSync(tmp,dst)
}
const laneEvents=g=>[...g.targets.map(v=>+(v>0)),...g.carts.map(v=>+(v===1))]
function example(x,t,win,flip,seat,last,active,forecast){
  const y=active.map((v,j)=>v?1-forecast[j]:-1)
  assert.equal(x.length,width)
  assert(x.every(Number.isFinite))
  const r=[win,flip,t,+seat,codec(last),active.reduce((a,v,i)=>a+v*2**i,0),...y,...x.map(codec)]
  assert.equal(r.length,stride)
  return Int16Array.from(r)
}
function encode(e,d,leg){
  const {seed,flip}=d,g=begin(e,seed,flip),rows=[]
  let j=0,k=0,i=0
  assert.deepEqual(d.offers,[g.p.offers,g.z.offers])
  assert(d.w&&d.end>0&&d.end<=29500)
  // Use the same tick order as roll(). Observe before either action.
  const offset=(Math.imul(seed^seed>>>7,2654435761)>>>0)%cadence
  for(let t=0;t<=d.end;t++){
    assert.equal(g.tick,t)
    if(g.phase==='battle'){
      const dt=t-g.start
      if(!dt){
        assert.equal(t,d.start)
        for(const s of ['p','z']){
          assert.deepEqual(g[s].deck,d['d'+s])
          assert.equal(g[s].tarot,d['t'+s])
          assert.equal(g[s].money,100)
        }
      }
      if(dt%100===0)assert.deepEqual([dt,summary(g,'p'),summary(g,'z')].flat(),d.cash[i++])
      if(dt%cadence===offset){
        const seat=(seed+flip+rows.length)&1,view=perception(g,seat?'z':'p')
        const board=inspect(view),r=revenue(view,board)
        const x=formation(view,board,r)
        const last=boardValue(view,board,deckValue(view.p,view.z),r)
        assert(Number.isFinite(last))
        rows.push({dt,x,active:laneEvents(view),seat,last})
      }
    }
    while(j<d.moves.length&&d.moves[j][1]===t){
      const [s,...q]=d.moves[j++],cmd=e.unpack(q)
      assert.deepEqual(e.pack(t,cmd),q)
      const prior=g[s].money,cost=cmd.kind==='play'?e.price(g,s,cmd.id):null
      assert.equal(e.act(g,s,cmd),'')
      if(cost!=null)assert.deepEqual([t,s,cmd.id,cost,prior,g[s].money],d.profile[k++].slice(0,6))
    }
    if(t!==d.end)e.advance(g,1)
  }
  assert.equal(g.phase,'over');assert.equal(g.winner,d.w);assert.equal(g.reason,d.reason)
  assert.deepEqual([j,k,i],[d.moves.length,d.profile.length,d.cash.length])
  assert.deepEqual([summary(g,'p'),summary(g,'z')],d.stats)
  assert.deepEqual([g.p.stat.byCard,g.z.stat.byCard],d.uses)
  assert(rows.length>0)
  const end=laneEvents(g),win=+(g.winner==='p')
  return rows.map(({dt,x,seat,last,active},i)=>example(x,dt,win,leg,seat,last,active,rows[i+ahead/cadence]?.active||end))
}

if(!isMainThread){
 const versions=new Map()
 serve(async ({name,seed,mode})=>{
   let e=versions.get(name)
   if(!e){e=await engine(name);versions.set(name,e);assert.deepEqual(CARDS,e.CARDS)}
   const d=read(pairName(name,seed))
   assert.equal(d.length,2)
   for(const [j,r] of d.entries()){
     assert.equal(r.seed,seed);assert.equal(r.flip,mode==='cross'?d[0].flip:j)
     if(mode==='cross')assert.deepEqual(r.offers,d[0].offers)
   }
   // An unsuccessful actor request was not a move or a training example.
   // Exclude the whole pair even if only one perspective was affected.
   const invalid=d.some(v=>v.err.length||!v.w)
   const rows=invalid?[]:d.flatMap((v,j)=>encode(e,v,j))
   const buf=Buffer.concat(rows.map(v=>Buffer.from(v.buffer)))
   atomic(seed,buf)
   return name+' '+seed+' '+rows.length
 })
}else{
 assert(+workers>0&&labels.length&&new Set(labels).size===labels.length)
 const hash=version(),seen=new Set(),jobs=[],sources=[]
 for(const name of labels){
   const m=read(path.join(safe(name),'manifest.json'))
   assert(['full-3v3','cross'].includes(m.mode)&&m.pairs>0)
   const keys=[]
   for(let i=0;i<m.pairs;i++){
     const seed=m.first+i
     if(seen.has(seed))continue
     assert(Number.isSafeInteger(seed)&&seed>0)
     seen.add(seed);jobs.push({name,seed,mode:m.mode});keys.push(seed)
   }
   assert(keys.length,'repeated seeds in '+name)
   sources.push({name,mode:m.mode,ai:m.ai||m.next,rules:m.rules,keys})
 }
 const meta={tag,hash,ai:AI_VERSION,rules:RULE_VERSION,scale,header,stride,globalCount,rows:ROWS,
   rowNames,cadence,ahead,hz:H,sources}
 if(fs.existsSync(metaFile))assert.deepEqual(read(metaFile),meta)
 else{
   fs.mkdirSync(path.join(dir,'cases'),{recursive:true})
   record(metaFile,meta)
 }
 await dispatch(new URL(import.meta.url),jobs.filter(({seed})=>!fs.existsSync(file(seed))),+workers,{tag},100)
 const digest=createHash('sha256'),invalid=[],stats={cases:0,positions:0,locked:0}
 for(const {seed} of jobs){
   const buf=fs.readFileSync(file(seed))
   assert.equal(buf.length%(stride*bytes),0)
   digest.update(String(seed)+'\0').update(buf)
   if(!buf.length){invalid.push(seed);continue}
   const count=buf.length/(stride*bytes)
   if(seed%5===0)stats.locked+=count
   stats.positions+=count;stats.cases++
 }
 assert(stats.cases>=jobs.length*.9)
 const input=digest.digest('hex')
 record(path.join(dir,'summary.json'),{...stats,invalid,input,hash})
 console.log(tag,stats,'excluded pairs',invalid.length,input)
}
