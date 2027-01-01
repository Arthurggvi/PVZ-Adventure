// Private, offline-only opening stress test. Retain the winner's purchase
// rhythm and intended squares for the first chess interval. Never inject
// units, refund a blocked move or show the plan to the opponent.
import assert from 'node:assert/strict'
import {load} from './eve-lab.mjs'

export function intentSequence(doc,side,until){
 assert(Number.isSafeInteger(until)&&until>0&&until<=60)
 const result=[]
 for(const r of doc.records){
   if(r.dt>=until*doc.H)break
   if(r.s!==side||r.cmd.kind!=='play')continue
   // Half-second bins. A click after the last half second is skipped.
   const at=Math.round(2*r.dt/doc.H)
   if(at>=until*2)continue
   const {id,x,y}=r.cmd
   result.push([at,id,x,y])
 }
 return result
}

export async function imitations(tag,e){
 const {priceError}=await load(tag,'shared/battle.js')
 const {spotError}=await load(tag,'solo/placement.js')
 const {inspect}=await load(tag,'solo/board.js'),{critical}=await load(tag,'solo/rollout.js')
 const {options}=await load(tag,'solo/options.js')
 const H=e.TICK_RATE
 const role=k=>{
   const d=e.CARDS[k]
   return d.economy||d.producer?'income':d.wall?'wall':d.line?'line':d.speed?'pressure':d.quick||d.enemy||d.trap?'counter':'support'
 }
 return function prepare(plan,limit){
   const stats={total:plan.length,exact:0,nearby:0,alternative:0,miss:0,switched:0,late:0}
   let j=0,next=0,done=false
   function choose(g,b){
     if(done||g.phase!=='battle')return e.decision(g,b)
     const s=b.side,t=g.tick-g.start
     if(t>=H*limit||!plan.length){
       done=true
       return e.decision(g,b)
     }
     if(t<next)return null
     next=t+3
     const view=e.perception(g,s),o=inspect(view)
     // Switch back to the tactical bot both if it must defend a kill,
     // and if there is a public race to finish early.
     const danger=critical(view,o)
     if(danger.p||danger.z){
       stats.switched=t+1
       done=true
       return e.decision(g,b)
     }
     if(j>=plan.length)return null
     const [slot,id,x,y]=plan[j],due=Math.round(slot*H/2)
     if(t<due)return null
     const delay=t-due
     const team=g[s],has=team.deck.includes(id)
     const ready=has&&!priceError(view,s,id)
     let cmd
     if(ready&&!spotError(view,s,id,x,y)){
        cmd={kind:'play',id,x,y}
        if(e.act(structuredClone(view),s,cmd))cmd=null
     }
     if(cmd)stats.exact++
     else if(has&&!ready&&delay<3*H)return null
     else{
       const list=options(view,s,o,b,true)
       let best=-Infinity
       for(const {cmd:c,score} of list){
         if(c.kind!=='play')continue
         const same=c.id===id
         if(role(c.id)!==role(id)&&!same&&delay<H)continue
         const weight=(same?9:role(c.id)===role(id)?4:0)+2*Number(c.y===y)-
           Math.abs(c.x-x)/e.COLS-Math.abs(c.y-y)/e.ROWS+Math.min(score/220,1)
         if(weight<=best||e.act(structuredClone(view),s,c))continue
         cmd=c;best=weight
       }
       if(!cmd&&delay<H)return null
       if(!cmd)stats.miss++
       else if(cmd.id===id)stats.nearby++
       else stats.alternative++
     }
     if(delay>H)stats.late++
     j++
     return cmd||null
   }
   return {stats,choose}
 }
}
