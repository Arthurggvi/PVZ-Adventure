// A causal draft policy can only act on features of currently exposed seats.
// No lookup by opponent, seed, player identity or future draw. All quantities
// here are functions of the unit rules, the shooting range, and public BP.
import {CARDS as C,START_FUNDS as bank,GOAL,slots} from '../shared/cards.js'
import {banRound} from '../shared/draft.js'
import {SUN_DISCOUNT as rebate} from '../shared/tarot.js'
import {scout} from '../solo/scouting.js'
import {output} from '../solo/output.js'
import {screens} from '../solo/screens.js'
import {RULE_VERSION} from '../shared/version.js'
const sat=x=>Math.min(1,Math.max(0,x)),bit=v=>+!!v
const low=C.sun.cost,cycle=C.grave.cd,dps=output.pea.focus
const bodies=GOAL*cycle
const direct=k=>C[k].line?output[k]?.covered||0:0
export const draftAxes=[
  'quickBody','fastHeavy','repeatWave','initial','screen','breach','targetBack','starReach','cutLife','costPressure',
  'cheapGun','finish','lockHost','upgrade','battery','hold','control','slowIncome','wake','instantIncome','unspent','area','late'
]
const offset=draftAxes.indexOf('cheapGun')
function state(g){
  const team=g.p,deck=team.reserve?.length?team.deck.concat(team.reserve):team.deck
  let power=0,battery=0,barrier=0,guns=0,answers=0,needs=0,threat=0
  for(const k of deck){
    const d=C[k]
    if(d.mushroom&&!deck.includes('coffee'))needs++
    if(d.wall||d.trap)answers++
    if(direct(k)){
      guns++
      power=Math.max(power,direct(k))
      battery+=direct(k)
    }
  }
  for(const k of g.z.deck){
    const v=scout[k]
    if(C[k].screen)barrier=Math.max(barrier,sat(v.hp/(dps*bodies)))
    if(v.mobile)threat=Math.max(threat,sat(v.hp/(Math.max(1,power)*v.crossing)))
  }
  return {team,deck,power,battery,barrier,guns,threat,answers,needs,
    sun:team.tarot==='sun',star:g.z.tarot==='star',solar:g.z.tarot==='sun',
    last:banRound(g)===2,free:slots(g,'p')-deck.length}
}
// How many times could it reappear before the first skill? How much can it
// carry across the board after the first round of incoming fire?
function deny(x,v,d){
  const cost=Math.max(low/2,d.cost)
  const early=sat((bodies-v.first)/bodies)
  const cheap=sat(low/cost),runs=sat((1+(2*bodies-d.initial)/v.period)/4)
  const live=bit(v.mobile),sprint=sat(2*cycle/v.crossing)
  const strength=sat(v.hp/(2*C.grave.hp))
  const repeated=sat(v.hp/(cost*7))*runs
  const fresh=1-sat(v.first/(2*cycle))
  const cover=bit(d.screen)*sat((d.armor||0)/C.grave.hp)
  const weight=sat(C.grave.cost*GOAL/cost)
  const reach=bit(v.breach||v.flank||v.mobile&&d.vehicle||d.edge&&d.line)
  const spend=sat((bank+rebate*bit(x.solar)*GOAL)/cost)
  return [
    live*cheap*cheap*runs*early,live*strength*sprint*cheap,live*repeated*spend,
    live*fresh*spend,cover*(x.last?1:.65)*weight,v.breach*live*weight,
    bit(v.direct)*weight,bit(x.star)*reach*weight,live*strength*weight*sat(cycle/v.period*2),
    bit(x.solar)*live*cheap*runs
  ]
}
function invest(x,v,d){
  const k=v.id,q=output[k],gun=bit(direct(k))
  const paid=Math.max(1,v.setup-(x.sun&&d.mushroom?rebate:0))
  const lowCost=sat(low/paid),usable=sat(bank/paid)
  const host=d.requires&&x.deck.includes(d.requires)?direct(d.requires):0
  const power=Math.max(0,direct(k)-host),eff=sat((power/paid)/(dps/low))
  const gate=sat((power-x.power/3)/(dps*2)),soon=sat((bodies-v.first)/bodies)
  const ready=x.guns>0||v.core
  const timed=bit(x.guns>0)*sat((GOAL*2-x.guns)/GOAL)
  const defended=x.barrier&&screens.rules===RULE_VERSION?x.barrier*(1-(screens.through[k]||0)/100):0
  let upgrade=0
  if(!x.last&&x.free>=2&&gun)for(const id of v.upgrades){
    if(x.team.bans.includes(id)||x.deck.includes(id)||C[id].requires!==k)continue
    const lift=Math.max(0,direct(id)-direct(k))
    upgrade=Math.max(upgrade,sat(lift/dps/2)*sat(low/Math.max(1,C[id].cost)))
  }
  const early=soon*lowCost*(x.guns ? .4 : 1)
  const pressure=1+x.threat*.4
  const slots=x.free<=1&&d.mushroom&&!x.deck.includes('coffee')?0:1
  const repeatable=sat(cycle*1.5/v.period)
  const multiplier=bit(k==='torch')*sat(x.battery/(GOAL*dps))
  return [
    early*gun*slots,gate*usable*soon*timed,upgrade*usable*timed,bit(host>0)*eff*Number(!x.last),
    eff*repeatable*gun*(1-defended)*slots,
    bit(v.wall||v.trap)*lowCost*pressure/Math.max(1,1+x.answers),
    sat((q?.control||0)+bit(v.burst))*usable*timed,
    bit(v.farm&&!d.quick)*bit(ready)*sat((bodies-v.first)/bodies),
    bit(k==='coffee'&&x.needs||d.mushroom&&!v.farm&&gun&&slots)*(x.sun?1.25:1),
    bit(v.farm&&d.quick&&ready),
    bit(x.sun)*sat((rebate*GOAL*2-d.cost)/(rebate*GOAL*2))*repeatable,
    sat(((q?.pack||0)-power)/(dps*2))*usable*timed,
    Math.max(multiplier,sat((power-dps)/(dps*3))*eff*bit(x.last))*timed
  ]
}
export function respond(g,s,moves,model){
  if(s!=='p'||!model||g.spar?.bot===s&&g.spar.style!=='auto')return
  const x=state(g),ban=g.draftAction==='ban'
  const W=model,shift=ban?0:offset
  if(!W||W.length!==draftAxes.length)return
  for(const m of moves){
    if(m.score < -120)continue
    const a=ban?deny(x,scout[m.id],C[m.id]):invest(x,scout[m.id],C[m.id])
    let add=0
    for(let j=0;j<a.length;j++)add+=a[j]*W[j+shift]
    m.score+=Math.min(235,Math.max(-200,add))
  }
  moves.sort((a,b)=>b.score-a.score)
}
