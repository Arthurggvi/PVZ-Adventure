// Build the scripted seat from the archived public preferences. The other
// player can interact only through a normal match. Simulate both sides live.
import {load} from './eve-lab.mjs'
import {imitations} from './eve-imitation.mjs'
export async function sparring(tag,e){
 const {banError,pickError}=await load(tag,'shared/draft.js')
 const prepare=await imitations(tag,e)
 return (side,plan={},opening=0)=>{
   const match=opening?prepare(plan.sequence,opening):null
   const player={...e,decision(g,brain){
     const cmd=match?match.choose(g,brain):e.decision(g,brain)
     if(!cmd||g.phase!=='draft'||brain.side!==side)return cmd
     const list=plan[cmd.kind]
     if(!list)return cmd
     const error=cmd.kind==='ban'?banError:pickError
     const view=e.perception(g,side)
     const id=list.find(id=>!error(view,side,id))
     return id?{...cmd,id}:cmd
   }}
   return {match,player}
 }
}
