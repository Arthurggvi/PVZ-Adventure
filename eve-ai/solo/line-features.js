// Features of a hypothetical completed draft only. These are available on
// both rollout and live hands. Never index the model by opponent or seed.
import {CARDS as C,START_FUNDS,BASE} from '../shared/cards.js'
import {features,lineup} from '../solo/features.js'
import {modelFor,scout} from '../solo/scouting.js'
import {output} from '../solo/output.js'

const hand=['start','reach','answers','farm','wall','air','mobile','breach','tempo','late','damage','core']
const other=['cycle','bodies','ready','pressure','slow','host','bestCounter','worstGap','lowCost','first','stranded']
export const channels=[...features,...['p','z'].flatMap(s=>[...hand,...other].map(k=>s+'_'+k))]
const step=C[BASE.p].cd
function add(v,s,deck,other){
 const team=modelFor(s,deck)
 for(const k of hand)v.push(team[k])
 let cycle=0,bodies=0,ready=0,pressure=0,slow=0,host=0,lowCost=0,first=0,stranded=0
 const plant=s==='p'
 for(const k of deck){
   const u=scout[k],d=C[k]
   if(!u||d.economy)continue
   const need=u.partner.filter(key=>!deck.includes(key)&&
     (d.requires===key||d.mushroom))
   if(need.length){
     if(d.cost)stranded++
     continue
   }
   if(d.requires||d.mushroom)host++
   const fee=Math.max(.25,u.setup/START_FUNDS)
   const casts=Math.max(0,1+(step*3-u.first)/Math.max(1,u.period))
   const tempo=casts/Math.max(.5,fee)
   if(!u.first&&fee<=1)first++
   if(fee<=.5)lowCost++
   if(fee<=1)cycle+=casts
   if(plant){
     const w=output[k]
     if(w?.focus>0){
       pressure+=w.pack*tempo
       ready+=w.uncovered*tempo
       slow+=w.control*tempo
     }
     if(d.wall)bodies+=u.hp*tempo
   }else if(u.mobile){
     bodies+=u.hp*tempo
     ready+=tempo/Math.max(1,u.crossing)
     pressure+=u.wave*tempo
     slow+=u.blocker*tempo
   }
 }
 let bestCounter=0,worstGap=1
 for(const enemy of other){
   if(C[enemy].economy)continue
   let best=-1
   for(const k of deck)if(!C[k].economy)best=Math.max(best,scout[k]?.edge?.[enemy]||0)
   bestCounter+=best
   worstGap=Math.min(worstGap,best)
 }
 v.push(cycle,bodies/1000,ready,pressure,slow,host,bestCounter,worstGap,lowCost,first,stranded)
}
export function vector(p,z){
 const x=new Array(features.length).fill(0)
 for(const k of lineup(p,z))x[k]=1
 add(x,'p',p.deck,z.deck)
 add(x,'z',z.deck,p.deck)
 return x
}
