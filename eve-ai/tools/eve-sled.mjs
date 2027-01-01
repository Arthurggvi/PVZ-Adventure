// Isolated diagnostic, never a release engine or a source of training labels.
// Natural BP is repeated with the ORIGINAL prices. Change the purchase
// price after the draft, or settle a single Death reward per sled party.
// Pair by seed (offers swapped) including cases where the card stays unused.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {isMainThread,workerData} from 'node:worker_threads'
import {safe,engine,pairName,load,dispatch,serve,roll,record} from './eve-lab.mjs'
import {checkGame} from './eve-check-game.mjs'
import {data} from './eve-audit.mjs'
const [tag,source,cpu]=process.argv.slice(2)
const cfg=isMainThread?{tag,source}:workerData
const read=f=>JSON.parse(fs.readFileSync(f))
const dir=safe(cfg.tag),arm=cfg.tag+'-single'
const at=n=>path.join(dir,'runs',n+'.json')
const base=await engine(cfg.source)
assert.equal(base.CARDS.bobsled.cost,50)
const includes=d=>d.dz.includes('bobsled')||d.tz==='death'&&d.dz.includes('icecar')
function isolate(){
 const dst=safe(arm)
 fs.mkdirSync(dst)
 for(const k of ['shared','solo','package.json'])fs.cpSync(path.join(safe(cfg.source),k),path.join(dst,k),{recursive:true})
 function edit(k,from,to){
   const file=path.join(dst,'shared',k+'.js'),text=fs.readFileSync(file,'utf8')
   assert.equal(text.split(from).length,2)
   fs.writeFileSync(file,text.replace(from,to))
 }
 edit('zombies','if(u.reinforced)mate.reinforced=true','mate.party=u.uid\n    if(u.reinforced)mate.reinforced=true')
 edit('tarot','    credit(lost,25);proc(g,lost,25)\n    reduce(g,lost,1)',
  '    if(!v.party||!lost.parties?.[v.party]){\n'+
  '      if(v.party)(lost.parties??={})[v.party]=true\n'+
  '      credit(lost,25);proc(g,lost,25)\n      reduce(g,lost,1)\n    }')
 record(path.join(dst,'manifest.json'),{mode:'private-ablation',description:'Death once per sled squad. Other bonuses unchanged.',source:cfg.source})
}
if(!isMainThread){
 const once=await engine(arm),tools={}
 for(const id of [cfg.source,arm])tools[id]={...await load(id,'solo/features.js'),...await load(id,'solo/board.js')}
 serve(seed=>{
  const trials=[]
  for(const old of read(pairName(cfg.source,seed)).filter(includes)){
   const play=(candidate,fee)=>{
    const e=candidate?once:base
    assert.equal(e.CARDS.bobsled.cost,50)
    try{
     const d=roll(e,seed,old.flip,{ready(){e.CARDS.bobsled.cost=fee}})
     for(const key of ['offers','start','tp','tz','bp','bz','dp','dz'])assert.deepEqual(d[key],old[key])
     if(!candidate&&fee===50){
      for(const key of ['moves','profile','end','w','err'])assert.deepEqual(d[key],old[key])
     }
     if(!d.w){assert.equal(d.err.length,0);return null}
     const hidden=checkGame(e,d,tools[candidate?arm:cfg.source])
     const paid=d.profile.filter(r=>r[2]==='bobsled')
     return {p:+(d.w==='p'),t:d.time,plays:paid.length,bill:paid.reduce((x,r)=>x+r[3],0),first:paid.length?(paid[0][0]-d.start)/20:null,
       cost:d.stats[1][1],flags:d.stats[0][3],hidden,n:d.moves.length}
    }finally{e.CARDS.bobsled.cost=50}
   }
   const answers={base:play(false,50)}
   const card=old.dz.includes('bobsled')
   if(card)for(const fee of [75,100])answers['f'+fee]=play(false,fee)
   if(old.tz==='death'){
    answers.single=play(true,50)
    if(card)answers.both=play(true,75)
   }
   trials.push({seed,flip:old.flip,card,tp:old.tp,tz:old.tz,car:old.dz.includes('icecar'),answers})
  }
  record(at(seed),trials)
  return trials.length
 })
}else{
 const m=read(path.join(safe(source),'manifest.json'))
 assert.equal(m.mode,'full-3v3')
 const seeds=data(source).filter(n=>read(pairName(source,n)).some(includes))
 const meta={tag,source,version:createHash('sha256').update(fs.readFileSync(new URL(import.meta.url))).digest('hex'),ai:m.ai,rules:m.rules,seeds}
 const file=path.join(dir,'manifest.json')
 if(fs.existsSync(file))assert.deepEqual(read(file),meta)
 else{
   isolate()
   fs.mkdirSync(path.join(dir,'runs'),{recursive:true})
   record(file,meta)
 }
 await dispatch(new URL(import.meta.url),seeds.filter(seed=>!fs.existsSync(at(seed))),Number(cpu)||2,cfg,12)
 const all=seeds.flatMap(n=>read(at(n))),discarded=all.filter(r=>Object.values(r.answers).some(d=>!d))
 const rows=all.filter(r=>!discarded.some(x=>x.seed===r.seed))
 const sum=a=>a.reduce((n,v)=>n+v,0)
 const report={invalid:discarded.map(d=>d.seed),attempted:all.length,retained:rows.length}
 function compare(group,k,vs='base'){
  const list=group.filter(r=>r.answers[k]&&r.answers[vs])
  const cols=s=>list.map(d=>d.answers[s]),a=cols(vs),b=cols(k)
  if(!a.length)return
  const totals=xs=>Object.fromEntries(['p','plays','cost','bill','flags','hidden','n'].map(x=>[x,sum(xs.map(z=>z[x]))]))
  const diffs=a.map((x,i)=>b[i].p-x.p)
  const n=a.length,avg=sum(diffs)/n
  const cluster=new Map()
  for(let i=0;i<n;i++){
   const seed=list[i].seed
   cluster.set(seed,(cluster.get(seed)||0)+diffs[i]-avg)
  }
  const m=cluster.size,se=Math.sqrt(sum(Array.from(cluster.values(),v=>v*v))*m/Math.max(1,m-1))/n
  return {n,m,vs,k,prior:totals(a),after:totals(b),gain:diffs.filter(v=>v>0).length,loss:diffs.filter(v=>v<0).length,
    pp:[avg,avg-1.96*se,avg+1.96*se].map(x=>+(100*x).toFixed(1))}
 }
 for(const [key,items] of Object.entries({all:rows.filter(r=>r.card),dry:rows.filter(r=>r.card&&!r.car),paired:rows.filter(r=>r.card&&r.car),
  death:rows.filter(r=>r.card&&r.tz==='death'),other:rows.filter(r=>r.tz!=='death'),auto:rows.filter(r=>!r.card)})){
   const q=report[key]=[]
   for(const k of ['f75','f100','single','both']){
     if(key==='other'&&['single','both'].includes(k))continue
     const t=compare(items,k)
     if(t){q.push(t);console.log(key,k,t.n,t.prior.p,t.after.p,t.gain,t.loss,t.pp,t.prior.plays,t.after.plays)}
   }
   if(key==='death'&&q.length)q.push(compare(items,'both','f75'))
 }
 record(path.join(dir,'effect.json'),report)
 console.log('retained',rows.length,all.length)
}
