// Identical input for seats and spectators. A public frame is immutable
// during evaluation. The Worker and sampled continuations own their copies.
import {perception} from '../solo/perception.js'
import {CARDS as C} from '../shared/cards.js'
function piece(u,t){
  const d=C[u.key]
  const crop=d&&(d.economy||u.key==='sunshroom'||u.key==='twin')
  const out={...u}
  // Only observed start and pause history may inform future production.
  if(crop&&!u.asleep){out.cd=t+1;delete out.cropOffset}
  if(u.misfire)out.misfire=1
  delete out.pulseSeed
  return out
}
const seat=a=>({...a,offers:[],reserve:[]})
export function visiblePosition(g){
  if(!g||g.phase!=='battle')return null
  const v=perception(g,'w')
  const strip=a=>{
    const q={...a}
    delete q.pulseSeed
    if(typeof q.seed==='number')q.seed=0
    if(q.owner?.pulseSeed)q.owner=piece(q.owner,v.tick)
    return q
  }
  return {...v,p:seat(v.p),z:seat(v.z),events:[],prism:[],
    units:v.units.map(u=>piece(u,v.tick)),shots:v.shots.map(strip),jobs:v.jobs.map(strip)}
}
