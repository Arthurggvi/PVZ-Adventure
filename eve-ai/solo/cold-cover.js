import {CARDS as C,FRONT,PICKS} from '../shared/cards.js'
import {iceEligible} from '../shared/touch-plants.js'
import {scout} from './scouting.js'

// A public, grounded body at ordinary contact. The battle still decides
// whether and when a specific unit is out of its leap or deployment state.
const stoppable=new Set(PICKS.z.filter(key=>iceEligible({tick:0},
  {...C[key],key,type:'z',x:FRONT,born:0})))
export function coldCover(x){
  if(!x.plant||x.ban||!x.us.start||x.team.tarot==='sun')return 0
  let threats=0,hits=0
  for(const k of x.foe){
    const v=scout[k]
    if(!v.mobile)continue
    const weight=.5+v.tempo
    threats+=weight
    if(stoppable.has(k))hits+=weight
  }
  // An unknown follow-up cannot justify a dedicated freeze slot when
  // every exposed advancing unit is immune. An empty hand is unresolved.
  if(threats&&!hits)return 0
  return Math.min(1,(hits+.6)/(threats+1))*(x.us.wall?.8:1)
}
