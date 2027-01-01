import {CARDS as C,START_FUNDS as bank} from '../shared/cards.js'
import {output,profile} from './output.js'
import {reach} from './afford.js'
const sat=x=>Math.max(0,Math.min(1,x))
const single=output.pea.focus
// Holding the base weapon preserves an attack even when its upgrade is
// denied at the next ban. Avoid pricing the new body as two simultaneous guns.
export function option(x,v){
  const d=C[v.id],old=output[v.id]
  if(!d.line||d.requires||x.space<2||!x.us.start||x.us.reach>1||!old?.focus)return 0
  let next=0
  for(const k of v.upgrades){
    if(x.team.bans.includes(k)||x.hand.includes(k)||!C[k].line)continue
    const lift=Math.max(0,output[k].covered-old.covered,output[k].uncovered-old.uncovered)
    next=Math.max(next,sat(lift/(2*single))*sat(C.pea.cost/Math.max(1,C[k].cost)))
  }
  const late=x.team.tarot==='star'?sat((profile(v.id,1).focus-old.focus)/(2*single)):0
  const reserve=.6*reach(x.table,d)+.4*reach(x.table,d,true)
  const held=sat(old.covered*bank/(Math.max(1,v.setup)*single*1.4))
  return held*reserve*sat(next+late*.4)
}
