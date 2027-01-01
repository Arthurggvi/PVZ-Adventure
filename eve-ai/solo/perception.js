import {CARDS as C} from '../shared/cards.js'
import {sampleDelay} from './cadence.js'
import {publicGame} from '../shared/tarot.js'
function visible(g,u){
  if(u.visibleAt>g.tick||u.warpUntil>g.tick)return false
  if(u.born<=g.tick)return true
  const d=C[u.key]
  // Mirror client/projection.visibleUnit, which shows the last ten ticks
  // of a ground troop's emergence. Shooting still waits for the real born tick.
  return u.type==='z'&&u.born-g.tick<=10&&!d.edge&&!d.enemy&&!d.economy&&!u.aboard
}
// Opponent's action must be visible before it can influence planning.
export function perception(g,side){
  if(g.phase!=='battle')return publicGame(g,side)
  const units=g.units.filter(a=>a.side===side||visible(g,a))
  return {...g,units,seed:0,rng:0,skyCS:0,botSkyCS:0}
}
// Public observations only. On a copy, substitute policy randomness for future
// drops, weapon rolls, private card deals and later chess waves. Never advance
// the actual match or its generators. Compare roots with common random numbers.
export function samplePosition(g,s,seed){
  const t=g.tick
  const out={...g,seed,rng:seed^0x43f18ad5,events:[],prism:[],skyCS:t*5+sampleDelay(g,null,seed)}
  if(g.spar?.income<100)out.botSkyCS=t*5+sampleDelay(g,null,seed,true)
  out.units=[]
  for(const a of g.units){
    if(a.hp<=0)continue
    if(a.side!==s&&!visible(g,a))continue
    const u={...a}
    delete u.pulseSeed
    if((C[u.key].economy||u.key==='sunshroom'||u.key==='twin')&&u.cd>t&&!u.asleep){
      const wait=sampleDelay(g,u,seed)
      u.cd=t+Math.ceil(wait/5)
      u.cropOffset=(u.cd-t)*5-wait
    }
    if(u.misfire)u.misfire=Math.max((u.shots||0)+1,(seed+u.uid)%7+1)
    out.units.push(u)
  }
  return JSON.stringify(out)
}
