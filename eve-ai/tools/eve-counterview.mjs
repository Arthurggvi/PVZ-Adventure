// Public, synthetic board diagrams only. No human archives, future random
// stream, original seed, AI hidden memory or uploaded command tape in HTML.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {engine,safe,pairName,begin,record} from './eve-lab.mjs'
import {collect,verify,resume} from './eve-resume.mjs'

const [name,...selection]=process.argv.slice(2)
const read=file=>JSON.parse(fs.readFileSync(file))
const root=safe(name),meta=read(path.join(root,'manifest.json')),source=meta.source
const file=key=>path.join(root,key+'.json')
const archive=read(path.join(safe(source),'manifest.json'))
assert(archive.mode==='full-3v3'&&meta.mode==='loss'&&meta.subset==='train')
assert(archive.ai===meta.ai&&archive.rules===meta.rules&&archive.hash===meta.hash)
const hash=createHash('sha256')
for(const f of ['resume','turnback','lab'])hash.update(fs.readFileSync(new URL('./eve-'+f+'.mjs',import.meta.url)))
assert.equal(hash.digest('hex'),meta.version)
const e=await engine(source),s=meta.actor,H=e.TICK_RATE
const {TALENTS}=await import('../shared/chess.js')
const title=c=>!c?'留费':c.kind==='play'?e.CARDS[c.id].name:
 c.follow==='strike'?'追击':c.follow==='return'?'回位':c.kind==='skill'?'棋技 · '+TALENTS[c.sign].name:
 ({dig:'移除',capital:'迁都',repair:'修复'})[c.kind]||'应对'
const xy=(c,v)=>{
 if(!c)return null
 if(c.y!=null&&c.x!=null)return [c.x,c.y]
 const u=c.uid&&v.units.find(u=>u.uid===c.uid)
 return u?[Math.round(u.x),u.y]:null
}
function board(g){
 const v=e.perception(g,s),units=[]
 for(const u of v.units){
   if(u.hp<=0||u.y<0||u.y>=e.ROWS)continue
   const hp=Math.ceil(u.hp)
   units.push([Math.max(0,Math.min(e.COLS-1,Math.round(u.x))),u.y,u.side,e.CARDS[u.key].name,hp,!!u.asleep])
 }
 return {units,targets:v.targets,carts:v.carts.map(x=>Number(x===1)),bank:[v.p.money,v.z.money]}
}
function snapshot(g){
 return [g.p.money,g.z.money,g.p.stat.broken,g.carts.filter(x=>x!==1).length,
    g.p.stat.spent,g.z.stat.spent]
}
function exportPoint(seed,index){
 const row=read(path.join(root,'deals',seed+'.json')),d=read(pairName(source,seed))[row.flip]
 assert(row.seed===seed&&d.w===row.w&&d.w!==s)
 const pt=row.points.find(a=>a.index===index)
 assert(pt&&pt.arms.length>=2)
 const {original,marks}=collect(e,seed,d.flip,({side,i})=>side===s&&index===i?1:null)
 assert.deepEqual(original.moves,d.moves)
 assert.equal(marks.length,1)
 const mark=marks[0],t=d.start+pt.tick
 const control=verify(mark,d)
 function start(){
   const g=begin(e,seed,d.flip)
   for(const [actor,...op] of d.moves.slice(0,index)){
     e.advance(g,op[0]-g.tick)
     assert.equal(e.act(g,actor,e.unpack(op)),'')
   }
   e.advance(g,t-g.tick)
   assert.equal(g.tick,t)
   return g
 }
 const g=start(),v=e.perception(g,s)
 const choices=pt.arms.map((r,j)=>{
   const cmd=r.order?e.unpack(r.order):null
   if(r.order)assert(cmd)
   const trial=j?resume(mark,cmd):control
   assert.equal(trial.end,r.end);assert.equal(trial.w,r.w)
   assert.equal(trial.moves.length,r.moves);assert.equal(trial.err.length,r.hidden)
   const a=structuredClone(g)
   const paid=cmd?.kind==='play'?e.price(g,s,cmd.id):0
   const log=trial.moves,minutes=[]
   let k=0
   // Every frame below is the actual paid state, including at +0 s.
   const offsets=[0,5*H,10*H,20*H,30*H,60*H,90*H,d.end-t,r.end-t]
   for(const dt of [...new Set(offsets)].filter(o=>t+o<=trial.end).sort((x,y)=>x-y)){
     const target=t+dt
     while(k<log.length&&log[k][1]<=target){
       const [seat,...op]=log[k++]
       e.advance(a,op[0]-a.tick)
       assert.equal(e.act(a,seat,e.unpack(op)),'')
     }
     e.advance(a,target-a.tick)
     assert.equal(a.tick,target)
     minutes.push([dt/H,...snapshot(a)])
   }
   assert.equal(k,log.length)
   assert.equal(a.winner,r.w)
   assert.equal(a.phase,'over')
   const reply=log.find(([seat])=>seat!==s)
   return {action:title(cmd),pos:xy(cmd,v),paid,result:r.w,rank:r.rank,
     seconds:(r.end-t)/H,reply:reply?[title(e.unpack(reply.slice(1))),(reply[1]-t)/H]:null,
     replies:r.responses,minutes}
 })
 assert(choices.some(c=>c.result===s))
 return {tp:row.tp,tz:row.tz,actor:s,age:pt.tick/H,...board(g),choices}
}
const selected=selection.map(k=>{
 const [seed,i]=k.split('/').map(Number)
 assert(meta.jobs.some(j=>j.seed===seed))
 return exportPoint(seed,i)
})
assert(selected.length&&selected.length<=10)
const report=read(file('report'))
assert.equal(report.games,meta.jobs.length)
record(file('public'),{ai:meta.ai,rules:meta.rules,actor:s,report,selected})
console.log(name,selected.length,'recovered',selected.reduce((a,d)=>a+d.choices.length,0),'verified endings')
