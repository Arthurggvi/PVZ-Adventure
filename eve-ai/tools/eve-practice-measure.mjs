// Frozen player introductions in the real practice controller. This is
// a paired synthetic regression and never an estimate of live human wins.
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import fs from 'node:fs'
import path from 'node:path'
import {isMainThread,workerData} from 'node:worker_threads'
import {safe,dispatch,serve,record} from './eve-lab.mjs'
import {signed,estimate} from './eve-crossover.mjs'
import {practiceSeat,userSeat} from './eve-practice-core.mjs'
const options=process.argv.slice(2)
const [tag,source,pilot,base,candidate,first,r,n,group]=options.filter(s=>!s.startsWith('--'))
const peer=options.find(s=>s.startsWith('--peer='))?.slice(7)
const c=isMainThread?{tag,source,pilot,base,candidate,first:+first,r:+r,group:group||'*',...(peer?{peer}:{})}:workerData
const p=await userSeat(c.pilot),a=await practiceSeat(c.base),b=await practiceSeat(c.candidate)
// Only historical intentions are portable across versions. Run the
// opponent, practice room and independent judge on the same rules per leg.
const q=c.peer?await userSeat(c.peer):p
assert.equal(a.e.RULE_VERSION,p.e.RULE_VERSION)
assert.equal(b.e.RULE_VERSION,q.e.RULE_VERSION)
if(c.peer){
 assert.deepEqual(a.e.PICKS,b.e.PICKS)
 assert.deepEqual(a.e.TAROTS,b.e.TAROTS)
 for(const k of ['HAND_SIZE','START_FUNDS','TICK_RATE','ROWS','COLS'])assert.equal(a.e[k],b.e[k])
}
const read=f=>JSON.parse(fs.readFileSync(f)),folder=safe(c.tag)
const file=i=>path.join(folder,'trials',i+'.json')
const fixture=read(path.join(safe(c.source),'manifest.json'))
assert(fixture.plans.length&&fixture.opening&&(c.peer||fixture.rules===a.e.RULE_VERSION))
for(const t of fixture.plans){
 const rival=a.e.others(t.side)
 assert(a.e.TAROTS.includes(t.tarot))
 assert(t.pick.every(k=>a.e.PICKS[rival].includes(k)))
 assert(t.ban.every(k=>a.e.PICKS[t.side].includes(k)))
 assert(t.sequence.every(([time,id])=>Number.isSafeInteger(time)&&a.e.CARDS[id]?.side===rival))
}
if(!isMainThread){
 serve(({i,idx})=>{
    const plan=fixture.plans[idx]
    const x=a.play(p,plan,i,fixture.opening),y=b.play(q,plan,i,fixture.opening)
    assert.deepEqual(x.own,y.own)
    assert.deepEqual(x.other,y.other)
    assert(x.side===plan.side&&y.side===plan.side)
    record(file(i),{i,idx,x,y})
    return idx+' '+x.side+' '+(+x.won)+'→'+(+y.won)
 })
}else{
 assert(Number.isSafeInteger(c.first)&&c.first>0&&Number.isInteger(c.r)&&c.r>0&&c.r<=400)
 const ids=c.group==='*'?fixture.plans.map((_,j)=>j):c.group.split(',').map(Number)
 assert(ids.length&&ids.every(v=>fixture.plans[v])&&new Set(ids).size===ids.length)
 let i=c.first
 const jobs=[]
 for(let k=0;k<c.r;k++)for(const idx of ids){
   while(!a.eligible(fixture.plans[idx],i)){
     assert(++i-c.first<=c.r*ids.length*30+200)
   }
   assert(b.eligible(fixture.plans[idx],i))
   jobs.push({i:i++,idx})
 }
 const hash=createHash('sha256')
 for(const key of ['eve-practice-core','eve-practice-measure','eve-imitation'])hash.update(fs.readFileSync(new URL(key+'.mjs',import.meta.url)))
 hash.update(JSON.stringify(fixture.plans))
 const location=path.join(folder,'manifest.json'),meta={...c,jobs,opening:fixture.opening,rules:p.e.RULE_VERSION,
   against:p.e.AI_VERSION,prior:a.e.AI_VERSION,next:b.e.AI_VERSION,hash:hash.digest('hex'),mode:'practice-simulation',
   ...(c.peer?{candidateRules:b.e.RULE_VERSION,candidateAgainst:q.e.AI_VERSION,intentRules:fixture.rules}:{})}
 fs.mkdirSync(path.dirname(file(1)),{recursive:true})
 if(fs.existsSync(location))assert.deepEqual(read(location),meta)
 else record(location,meta)
 await dispatch(new URL(import.meta.url),jobs.filter(d=>!fs.existsSync(file(d.i))),Number(n)||2,c,20)
 const pairs=jobs.map(k=>{
   const q=read(file(k.i))
   assert(q.i===k.i&&q.idx===k.idx)
   return q
 })
 const good=pairs.filter(({x,y})=>!x.unfinished&&!y.unfinished)
 assert(good.every(({x,y})=>x.audit&&y.audit))
 function stats(list){
   const sum=f=>list.reduce((u,q)=>u+f(q),0)
   const v=list.map(d=>Number(d.y.won)-Number(d.x.won))
   const up=v.filter(x=>x>0).length,down=v.filter(x=>x<0).length
   return {n:list.length,old:sum(d=>+d.x.won),next:sum(d=>+d.y.won),up,down,p:signed(up,down),delta:estimate(v),
     actions:sum(d=>d.x.moves+d.y.moves),rejected:sum(d=>d.x.failed+d.y.failed)}
 }
 const report={all:stats(good),p:stats(good.filter(d=>d.x.side==='p')),z:stats(good.filter(d=>d.x.side==='z')),
   byPlan:ids.map(idx=>({idx,...stats(good.filter(d=>d.idx===idx))})),unresolved:pairs.length-good.length}
 record(path.join(folder,'report.json'),report)
 for(const s of ['all','p','z'])console.log(s,JSON.stringify(report[s]))
 console.log('excluded pairs',report.unresolved)
}
