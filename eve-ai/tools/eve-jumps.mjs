// Offline paired skill accounting. The control and new AI share the deal,
// initiatives, opponent and rules. Nothing here is included by the live AI.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {isMainThread,workerData} from 'node:worker_threads'
import {safe,engine,load,begin,pairName,dispatch,serve,record} from './eve-lab.mjs'
import {estimate,signed} from './eve-crossover.mjs'
const [name,workers]=process.argv.slice(2)
const seedTag=isMainThread?name:workerData.name
const dir=safe(seedTag),read=f=>JSON.parse(fs.readFileSync(f))
const meta=read(path.join(dir,'manifest.json')),base=read(path.join(safe(meta.source),'manifest.json'))
assert(meta.mode==='compare'&&meta.independent!==false&&meta.side==='p'&&meta.single)
assert(meta.rules===base.rules)
const pathFor=f=>path.join(dir,'casts',f)
const e=await engine(seedTag)
const {KNIGHT,QUEEN,relocates}=await load(seedTag,'shared/chess.js')
const canBlock=(c,x,y)=>{
 if(x===c.x&&y===c.y)return true
 if(c.sign!==QUEEN)return false
 const ax=Math.round(c.ax),ay=c.ay
 const len=Math.max(Math.abs(c.x-ax),Math.abs(c.y-ay))
 for(let i=1;i<len;i++)if(ax+i*Math.sign(c.x-ax)===x&&ay+i*Math.sign(c.y-ay)===y)return true
 return false
}
function ledger(d){
 const g=begin(e,d.seed,d.flip),orders=[]
 let current
 const settle=t=>{
   if(current&&current.end<=t){
     e.advance(g,current.end-g.tick)
     current.complete=g.tick===current.end
     current.land=current.complete&&g.z.stat.steps>current.steps
     current=null
   }
   e.advance(g,t-g.tick)
 }
 for(const [s,t,...a] of d.moves){
   settle(t)
   const cmd=e.unpack([t,...a])
   let block
   if(current&&s==='p'&&cmd.kind==='play'&&canBlock(current,cmd.x,cmd.y)){
     // A one-input intervention here omits concurrent commands on both
     // sides only until this release. Keep hidden-state checks offline.
     const paid=e.price(g,'p',cmd.id)
     const wouldLand=q=>{
       const n0=q.z.stat.steps
       e.advance(q,current.end-q.tick)
       return q.tick===current.end&&q.z.stat.steps>n0
     }
     block={id:cmd.id,paid,at:t,open:wouldLand(structuredClone(g)),wouldLand}
   }
   assert.equal(e.act(g,s,cmd),'')
   if(block){
     block.shut=!block.wouldLand(structuredClone(g));delete block.wouldLand
     current.screens.push(block)
   }
   if(s==='z'&&cmd.kind==='skill'&&relocates(cmd.sign)&&!cmd.follow){
     assert(!current)
     current={...g.z.cast,steps:g.z.stat.steps,screens:[]}
     orders.push(current)
   }
 }
 settle(d.end)
 assert.equal(g.tick,d.end)
 assert.equal(g.winner,d.w)
 return {seed:d.seed,tp:d.tp,tz:d.tz,win:+(d.w==='p'),hidden:d.err.length,time:d.time,orders}
}
if(!isMainThread){
 serve(f=>{
   const b=read(path.join(dir,'pairs',f))
   const a=read(pairName(meta.source,b.seed))[base.mode==='cross'?0:b.flip]
   assert.equal(a.flip,b.flip)
   assert.deepEqual(a.offers,b.offers)
   assert.deepEqual(a.dp,b.dp)
   assert.deepEqual(a.dz,b.dz)
   assert(a.w&&b.w)
   const first=ledger(a),next=JSON.stringify(a.moves)===JSON.stringify(b.moves)?first:ledger(b)
   record(pathFor(f),[first,next])
   return a.w+'>'+b.w
 })
}else{
 const effect=read(path.join(dir,'effect.json'))
 const files=fs.readdirSync(path.join(dir,'pairs')).filter(x=>x.endsWith('.json')&&read(path.join(dir,'pairs',x)).w)
 assert.equal(files.length,effect.n)
 fs.mkdirSync(path.join(dir,'casts'),{recursive:true})
 await dispatch(new URL(import.meta.url),files,+workers||2,{name},64)
 const data=files.map(f=>read(pathFor(f)))
 assert.equal(new Set(data.map(([x])=>x.seed)).size,data.length)
 const sum=(a,f)=>a.reduce((n,q)=>n+f(q),0)
 const stats=a=>{
   const o=a.flatMap(v=>v.orders).filter(r=>r.complete)
   const paid=o.flatMap(v=>v.screens)
   const hit=o.filter(r=>!r.land&&r.screens.some(x=>x.open&&x.shut))
   const cards={}
   for(const q of hit){
     const v=q.screens.find(u=>u.open&&u.shut)
     cards[v.id]=(cards[v.id]||0)+1
   }
   return {wins:sum(a,r=>r.win),jump:o.length,land:o.filter(r=>r.land).length,
     knight:o.filter(r=>r.sign===KNIGHT&&r.land).length,
     attempts:paid.length,paid:sum(paid,r=>r.paid),intercepted:hit.length,cards}
 }
 const compare=d=>{
   const delta=d.map(([a,b])=>b.win-a.win),up=delta.filter(x=>x>0).length,down=delta.filter(x=>x<0).length
   return {before:stats(d.map(([a])=>a)),after:stats(d.map(([,b])=>b)),up,down,p:signed(up,down),change:estimate(delta)}
 }
 const info={all:compare(data),star:compare(data.filter(([a])=>a.tz==='star')),visible:compare(data.filter(([a,b])=>!(a.hidden||b.hidden)))}
 assert.equal(info.all.after.wins,effect.after.win)
 assert.equal(info.all.before.wins,effect.old.win)
 record(path.join(dir,'jumps.json'),info)
 console.log(JSON.stringify(info.all))
}
