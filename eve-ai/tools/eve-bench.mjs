// Profile a frozen pilot in process. No browser, session or worker bindings.
import os from 'node:os'
import assert from 'node:assert/strict'
import {Session} from 'node:inspector/promises'
import {engine,roll} from './eve-lab.mjs'
import {createHash} from 'node:crypto'
const [source,start='14600000',count='10',mode='profile']=process.argv.slice(2)
const pilot=await engine(source)
try{os.setPriority(0,os.constants.priority.PRIORITY_BELOW_NORMAL)}catch{}
const accepted=createHash('sha256')
const run=i=>{
 const d=roll(pilot,+start+i,i&1,{brief:true})
 assert(!d.err.length&&d.w,'requires complete legal games')
 accepted.update(JSON.stringify([d.moves,d.w,d.end,d.profile.map(r=>r.slice(0,6)),d.stats]))
}
for(let i=0;i<3;i++)run(i)
const profiler=mode==='profile'?new Session():null
if(profiler){
 profiler.connect()
 await profiler.post('Profiler.enable')
 await profiler.post('Profiler.setSamplingInterval',{interval:700})
 await profiler.post('Profiler.start')
}
const t=performance.now(),clock=process.cpuUsage()
for(let i=0;i<+count;i++)run(i)
const total=process.cpuUsage(clock)
console.log('games',+count,'cpu ms',Math.round((total.user+total.system)/1e3),'wall ms',Math.round(performance.now()-t),'commands',accepted.digest('hex').slice(0,24))
if(profiler){
 const {profile}=await profiler.post('Profiler.stop')
 profiler.disconnect()
 const count={},mod={}
 for(const n of profile.nodes){
   const {url,functionName:name}=n.callFrame
   const short=url.split('/').slice(-2).join('/'),k=short+' '+name
   count[k]=(count[k]||0)+n.hitCount
   mod[short]=(mod[short]||0)+n.hitCount
 }
 const top=(x,n)=>Object.entries(x).sort((a,b)=>b[1]-a[1]).slice(0,n).map(([k,v])=>k+' '+(100*v/profile.samples.length).toFixed(1)).join(' | ')
 console.log('top',top(count,22))
 console.log('module',top(mod,20))
}