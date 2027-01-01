// Value a screen by the fire it can actually hold up. Every term uses
// exposed card abilities or a rules-versioned shooting-range measurement.
import {CARDS as C,START_FUNDS as bank} from '../shared/cards.js'
import {RULE_VERSION} from '../shared/version.js'
import {screens} from './screens.js'
import {scout} from './scouting.js'
import {output} from './output.js'
import {reach} from './afford.js'
const sat=x=>Math.max(0,Math.min(1,x))
const through=k=>screens.rules===RULE_VERSION?screens.through[k]/100:NaN
const reference=output.pea.focus
function lines(hand){
  let stopped=0,clear=0
  for(const k of hand){
    const d=C[k],v=scout[k],p=through(k)
    if(!d.line||!Number.isFinite(p))continue
    const wake=d.mushroom&&!hand.includes('coffee')?.5:1
    const repeated=sat(C.door.cd/v.period)*sat(bank/Math.max(1,v.setup))
    const damage=output[k].focus*wake*(.4+.6*repeated)
    stopped+=damage*(1-p)
    clear+=damage*p
  }
  return {stopped,clear}
}
function cover(v){
  const d=C[v.id]
  if(!d.screen||!(d.armor>=C.grave.hp))return 0
  // A slow or expensive screen blocks fewer independent advances.
  return sat(d.armor/C.door.armor)*sat(bank/d.cost)*sat(C.door.cd/v.period)
}
function pressure(v,fire){
  const {stopped,clear}=fire
  if(!stopped)return 0
  const body=Math.max(1,v.hp-C[v.id].armor)
  // Firing time before the screen crosses, capped at two normal reloads.
  const duration=Math.min(v.crossing,2*C.door.cd)
  const fraction=stopped/(stopped+clear)
  return sat(stopped*duration/body)*fraction*(1-sat(clear*duration/body))
}
// On the last ban, target available screens. If a screen has already
// been locked, estimate whether a new bypass would fill the actual gap.
export function obstruction(x,last){
  if(x.plant===x.ban||x.ban&&!last)return null
  const plant=x.plant?x.hand:x.foe
  const fire=lines(plant)
  if(x.ban){
    if(!fire.stopped)return null
    return v=>{
      const strength=cover(v)
      if(!strength)return 0
      const burden=strength*pressure(v,fire)*reach(x.table,C[v.id],true)
      return burden>=.12?178*burden:0
    }
  }
  let gap=0
  for(const k of x.foe){
    const v=scout[k],strength=cover(v)
    if(strength)gap=Math.max(gap,strength*(fire.stopped||fire.clear?pressure(v,fire):.25))
  }
  if(gap<.12)return null
  return v=>{
    const d=C[v.id],p=through(v.id)
    if(!d.line||!p)return 0
    const power=sat(output[v.id].focus*p/reference)
    const available=sat(bank/Math.max(1,v.setup))*reach(x.table,d,true)
    return 128*gap*power*available
  }
}

