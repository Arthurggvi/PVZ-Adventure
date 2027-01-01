// Compare two frozen policies, including picks, bans and unused policy RNG.
// Keep cold JIT time out of the timings. Alternate order and use common seeds.
import assert from 'node:assert/strict'
import {engine,roll} from './eve-lab.mjs'
import os from 'node:os'
try{os.setPriority(0,os.constants.priority.PRIORITY_BELOW_NORMAL)}catch{}
const [base,next,first='24660000',count='100']=process.argv.slice(2)
assert(base&&next&&Number.isSafeInteger(+count)&&+count>0&&Number.isSafeInteger(+first))
const engines=await Promise.all([engine(base),engine(next)])
assert.equal(engines[0].RULE_VERSION,engines[1].RULE_VERSION)
const stop=Symbol('stop'),timings=[[],[]]
function run(e,seed,flip,i,record){
 let result
 const config={brief:true,ready(g,d,b){
   result={moves:d.moves,err:d.err,prng:[b.p.roll(),b.z.roll()],tick:g.tick}
   throw stop
 }}
 const start=performance.now()
 try{roll(e,seed,flip,config)}catch(err){if(err!==stop)throw err}
 if(record)timings[i].push(performance.now()-start)
 assert(result);assert.equal(result.err.length,0)
 return result
}
for(let j=-8;j<+count;j++){
 const seed=+first+j,flip=j&1,i=(j&2)>>1
 const a=run(engines[i],seed,flip,i,j>=0)
 const b=run(engines[1-i],seed,flip,1-i,j>=0)
 assert.deepEqual(b,a,'BP mismatch on '+seed)
}
const stat=values=>{
 const v=values.slice().sort((a,b)=>a-b)
 const at=k=>+v[Math.floor(v.length*k)].toFixed(2)
 return {n:v.length,p50:at(.5),p90:at(.9),avg:+(v.reduce((a,b)=>a+b)/v.length).toFixed(2)}
}
const ratio=timings[1].map((t,i)=>t/timings[0][i])
console.log(JSON.stringify({base:stat(timings[0]),candidate:stat(timings[1]),relative:stat(ratio)}))
