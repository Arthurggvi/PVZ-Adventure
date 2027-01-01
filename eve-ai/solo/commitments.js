// Root BP only. Price the actions an affordable combination can unlock,
// then let the existing search test the reordered legal menu against replies.
import {CARDS as C,START_FUNDS as bank,GOAL} from '../shared/cards.js'
import {banRound} from '../shared/draft.js'
import {SUN_DISCOUNT} from '../shared/tarot.js'
import {scout} from './scouting.js'
import {payouts} from './payout.js'
import {composition} from './composition.js'
import {reach} from './afford.js'
import {coldCover} from './cold-cover.js'
import {option} from './host-value.js'
import {obstruction} from './obstruction.js'

const sat=x=>Math.max(0,Math.min(x,1))
const cycle=C.pea.cd,small=C.pea.cost
const armorRate=Math.round(scout.door.hp/C.door.cost)
const income=k=>sat(((payouts[k]?.total||0)-C[k].cost)/bank)
function cycleFire(x,v){
  const d=C[v.id]
  if(!d.line||d.requires||d.mushroom&&!x.hand.includes('coffee')&&x.space<2)return 0
  // A repeatable line with a wake-up payment makes two Sun discounts.
  // Both cards must be ready. The other card still costs a hand slot.
  const rebate=d.mushroom&&x.team.tarot==='sun'?SUN_DISCOUNT:0
  return v.setup-rebate<=small?sat(cycle/v.period):0
}
// The opening looks for a double discount or burst of income. At the last
// window the enabler and its upgrade cannot both be assumed to be available.
function denial(x,v,last){
  const {team,hand}=x,d=C[v.id],solar=team.tarot==='sun'
  if(!last){
    if(solar&&d.line&&d.mushroom)return 142
    return !solar&&d.quick&&d.producer?96:0
  }
  let value=0
  if(d.requires&&hand.includes(d.requires)&&!C[d.requires].economy&&d.cost<=small)
    value+=150*v.impact
  if(v.setup<=bank*1.5&&!d.requires&&d.line&&v.upgrades.some(k=>C[k].line&&C[k].cost<=small&&!team.bans.includes(k)))
    value+=124*sat(small*3/v.setup)
  if(!solar&&d.quick&&d.producer)value+=133
  return value
}
function plantPick(x,v,cheap,wake){
  const d=C[v.id],solar=x.team.tarot==='sun'
  if(v.id==='coffee'&&wake)return 24
  if(solar){
    if(!d.mushroom)return 0
    return cycleFire(x,v)*(78+25*Number(x.hand.includes('coffee'))-48*Number(cheap))
  }
  if(!x.us.start)return 0
  const pressure=sat(x.them.tempo/(1+x.us.tempo))
  if(!x.us.wall&&d.wall)return (69+38*pressure)*sat(small/d.cost)**2
  if(!x.us.wall&&!d.cost&&d.trap)return 52+12*pressure
  if(!x.us.farm&&d.quick&&d.producer)return 60*income(v.id)
  if(d.enemy&&v.setup<=small&&!x.them.breach&&x.us.reach>1)return 86
  return d.line&&!d.requires&&v.setup>bank&&!v.upgrades.length?-28*(1-reach(x.table,d)):0
}
function march(x,v,cheap){
  const d=C[v.id],solar=x.team.tarot==='sun'
  if(!v.mobile)return 0
  const haste=sat((C.grave.cd*2)/Math.max(1,v.crossing))
  const armor=sat(v.hp/(Math.max(1,d.cost)*armorRate))
  const spare=sat((bank-d.cost)/C.grave.cost)
  const reload=sat(3*C.grave.cd/v.period)
  // Diminishing need once several quick bodies are already available.
  // A heavy purchase can still win a branch with a credible funding path.
  const ready=sat((GOAL+1-cheap)/2)
  const wave=haste*armor*reload*spare*(120+(x.team.tarot==='star'?14:0))*ready
  if(v.setup<=bank)return wave
  const cash=.6*reach(x.table,d)+.4*reach(x.table,d,true)
  return -(1-cash)*(solar?31:98)*sat((GOAL-cheap)/2)
}
// Fast starters are particularly valuable against a hand that needs time
// to mature. Against Sun, cheap repeated casts are also an income engine.
// Re-evaluate the remaining bodies at the public second ban window.
function ordinary(x,v,tarot,last){
  if(tarot==='sun')return 0
  const d=C[v.id],cheap=d.cost<=C.grave.cost
  const first=v.mobile&&!d.initial&&cheap?69:0
  const momentum=v.mobile&&cheap&&d.speed>C.basic.speed&&v.hp>C.grave.hp?75:0
  if(tarot==='star')return first+momentum
  const routine=v.mobile&&cheap&&d.cd<=C.basic.cd
  const line=cheap&&d.line&&!d.edge&&v.hp>=C.grave.hp&&d.initial<=2*C.grave.cd
  if(x.team.tarot==='sun'){
    const disrupt=v.direct&&cheap?last?106:45:0
    return (routine?104:0)+(line?last?181:54:0)+disrupt
  }
  const cheapWave=v.mobile&&d.cost<C.grave.cost
  const shield=v.mobile&&v.hp>=3*C.grave.hp&&v.setup<=bank
  return first+momentum+(line?last?158:54:0)+(cheapWave?last?98:32:0)+(shield?62:0)
}
// A fast advancing unit outside the opening budget is a very different
// threat from a body that can cross a file on every ordinary reload.
function interrupt(x,v,last,tarot,blocked){
  if(!blocked)return ordinary(x,v,tarot,last)
  const d=C[v.id]
  const tandem=v.upgrades.some(k=>x.hand.includes(k))
  const low=d.cost<=C.grave.cost
  const repeat=sat(3*C.grave.cd/v.period)
  const pace=sat(2*C.grave.cd/v.crossing)
  const fast=v.mobile?pace*pace*repeat*sat((bank-d.cost)/C.grave.cost):0
  const volume=fast*sat(v.hp/(2*C.grave.hp))
  const sting=v.direct&&low?last?98:32:0
  const call=last&&tandem?141:0
  const line=last&&low&&d.line&&v.hp>C.grave.hp&&d.initial<=2*C.grave.cd?134:0
  return volume*(tarot==='sun'?204:323)+sting+call+line
}
export function commitments(g,s,moves){
  if(g.spar?.bot===s&&g.spar.style!=='auto')return
  const x=composition(g,s,true),last=x.ban&&banRound(g)===2
  const adjust=obstruction(x,last),cover=coldCover(x)
  const blocked=s==='p'&&g.p.bans.some(k=>income(k)>0||g.p.tarot==='sun'&&C[k].line&&C[k].mushroom&&scout[k].setup<=small)
  const cheap=x.ban?0:x.hand.filter(k=>x.plant?
    C[k].line&&scout[k].setup<=small:scout[k].mobile&&C[k].cost<=C.grave.cost).length
  const wake=x.plant&&!x.ban&&x.hand.some(k=>C[k].mushroom&&C[k].line)
  for(const m of moves){
    if(m.score < -120)continue
    const v=scout[m.id]
    if(adjust)m.score+=adjust(v)
    if(x.plant&&!x.ban&&x.team.tarot!=='sun'){
      const d=C[v.id]
      if(blocked){
        m.score+=87*option(x,v)
        if(x.us.start&&d.mushroom&&d.producer&&x.space>=2&&!x.us.farm)m.score+=91
      }
      if(d.trap&&!d.cost&&x.us.start&&cover)m.score+=blocked?110*cover:x.team.tarot==='star'?0:55+57*cover
    }
    if(x.plant)m.score+=x.ban?denial(x,v,last):plantPick(x,v,cheap>0,wake)
    else m.score+=x.ban?interrupt(x,v,last,g.p.tarot,blocked):march(x,v,cheap)
  }
  moves.sort((a,b)=>b.score-a.score)
}
