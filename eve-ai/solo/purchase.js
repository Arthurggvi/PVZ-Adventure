// Paired horizon for a real savings decision. The opponent takes turns in
// both branches. No hypothetical funds are credited, no cooldown is waived.
import {BASE,CARDS as C,START_FUNDS,TICK_RATE as H,others} from '../shared/cards.js'
import {act,advance} from '../shared/match.js'
import {price,SUN_DISCOUNT} from '../shared/tarot.js'
import {priceError} from '../shared/battle.js'
import {inspect} from './board.js'
import {perception,samplePosition} from './perception.js'
import {funds} from './finance.js'
import {options} from './options.js'
import {scout} from './scouting.js'
import {affordableAt} from './investment.js'
import {evaluate,continuation} from './rollout.js'
import {deckValue} from './value.js'

const span=C[BASE.p].cd
const entry=C[BASE.p].cost
const free=(g,s,k)=>price(g,s,k)<=(g[s].tarot==='sun'?SUN_DISCOUNT:0)
const candidate=k=>{
  const v=scout[k]
  return !!(v&&(v.mobile||v.line||v.wave)&&!v.farm&&!C[k].mushroom&&!C[k].requires)
}
function critical(g,s,o,b){
  const plan=b.intent
  return g.sudden||g[s].cast||g[s].strike||g[s].return||g[s].repair||
    !plan||plan.style==='rush'||plan.alert>.63||plan.lethal>.25||
    o.rows.some(r=>r.open&&r.lead&&r.eta<span*1.45||r.flag&&r.fire>0&&r.finish<span*.66)
}
function current(g,s,o,cmd){
  if(!cmd||cmd.kind!=='play'||free(g,s,cmd.id))return true
  const row=o.rows[cmd.y],d=C[cmd.id]
  if(d.quick||d.enemy||d.requires||d.economy||d.producer)return true
  if(s==='p')return row.lead&&row.eta<1.4*span||d.wall&&row.lead
  return row.open&&d.speed||row.flag&&row.finish<1.25*span
}
export function purchaseTarget(g,s,o,b,cmd){
  const team=g[s],paid=price(g,s,cmd.id)
  const horizon=Math.min(1.5*span,b.intent.riskTime-span*.5,b.intent.winTime-span*.5)
  if(horizon<=0)return
  const cache=new Map()
  const at=dt=>{
    if(!cache.has(dt))cache.set(dt,funds(g,s,dt))
    return cache.get(dt)
  }
  let best
  for(const k of team.deck){
    if(k===cmd.id||!candidate(k))continue
    const cost=price(g,s,k)
    if(cost<=START_FUNDS||cost<=team.money||cost<=paid)continue
    const lower=Math.max(0,((team.cd[k]||0)-g.tick)/H,((team.nextPlay||0)-g.tick)/H)
    if(lower>horizon)continue
    const due=affordableAt(at,team.money,cost,lower,horizon)
    if(!Number.isFinite(due))continue
    const rebate=team.tarot==='sun'?SUN_DISCOUNT:0
    const later=affordableAt(at,team.money,cost+paid-rebate,lower,horizon)
    if(later<=due+1)continue
    const v=scout[k]
    const priority=(v.impact+v.siege+v.capacity+v.tempo)/(1+due/span)
    if(!best||priority>best.priority)best={k,cost,due,priority,limit:g.tick+Math.ceil(horizon*H)}
  }
  return best
}
function step(g,b,k){
  const s=b.side,team=g[s]
  if(!team.deck.some(id=>(team.cd[id]||0)<=g.tick&&price(g,s,id)<=team.money))return
  // Both policies are cheap rollout policies on the sampled public board.
  const o=inspect(g),moves=options(g,s,o,b,true)
  if(!k)return moves[0]?.cmd
  const attempt=moves.find(a=>a.cmd.id===k&&a.cmd.kind==='play')
  if(attempt)return attempt.cmd
  return moves.find(a=>a.cmd.kind==='play'&&free(g,s,a.cmd.id))?.cmd
}
function forecast(root,s,cmd,target,bank,press,deck,opponent){
  const view=JSON.parse(root),began=view.tick,foe=others(s)
  const us={side:s,level:3,habit:{}}
  const end=began+Math.ceil((target.due+span)*H)
  const cadence=Math.round(.85*H)
  let funded=false
  if(!bank&&act(view,s,cmd))return null
  while(view.phase==='battle'&&view.tick<end){
    const response=continuation(perception(view,foe),foe,opponent,true,press)
    if(response)act(view,foe,response)
    if(view.phase!=='battle')break
    advance(view,Math.min(cadence,end-view.tick))
    if(view.phase!=='battle'||view.tick>=end)break
    const pending=bank&&!funded&&view.tick<=target.limit
    const a=step(perception(view,s),us,pending?target.k:null)
    if(a&&!act(view,s,a)&&a.id===target.k)funded=true
    if(view.events.length>48)view.events.length=0
  }
  return {funded,winner:view.winner,value:evaluate(perception(view,s),s,deck,began)}
}
export function comparePurchase(g,s,cmd,goal,opponent={}){
  const deck=deckValue(g.p,g.z)
  let trials=0,success=0,total=0,worst=Infinity
  for(let j=0;j<2;j++){
    const root=samplePosition(g,s,(g.tick*389+g.uid*17+j*709+11)>>>0)
    const spend=forecast(root,s,cmd,goal,false,!!j,deck,opponent)
    const wait=forecast(root,s,cmd,goal,true,!!j,deck,opponent)
    if(!spend||!wait||wait.winner===others(s)||spend.winner===s)return
    const diff=wait.value-spend.value
    if(wait.funded)success++
    total+=diff;worst=Math.min(worst,diff)
    trials++
  }
  return {success,trials,gain:(total/trials)*.7+worst*.3}
}
export function fundTurn(g,b,o,actions,cmd){
  const s=b.side,team=g[s]
  if(!cmd||cmd.kind!=='play'||!team.deck.some(k=>C[k].cost>START_FUNDS&&candidate(k)))return cmd
  if(critical(g,s,o,b)){
    b.purchase=null
    return cmd
  }
  const goal=b.purchase
  if(goal){
    if(goal.limit<=g.tick||!team.deck.includes(goal.k)||cmd.id===goal.k){
      b.purchase=null
      return cmd
    }
    if(current(g,s,o,cmd))return cmd
    if(!priceError(g,s,goal.k)){
      b.purchase=null
      const lead=actions.find(a=>a.cmd.kind==='play'&&a.cmd.id===goal.k)
      return lead?.cmd||cmd
    }
    // Reconsider if a new threat or cooldown would break the original line.
    const t=(goal.limit-g.tick)/H
    if(funds(g,s,t).mean>=price(g,s,goal.k)&&(team.cd[goal.k]||0)<=goal.limit)return null
    b.purchase=null
    return cmd
  }
  if(g.tick<(b.nextFund||0)||o.age<span||team.money<entry||g.units.length>24||
    current(g,s,o,cmd))return cmd
  const target=purchaseTarget(g,s,o,b,cmd)
  if(!target)return cmd
  const review=comparePurchase(g,s,cmd,target,b)
  b.nextFund=g.tick+Math.round(span*H*.5)
  b.visits+=4
  if(!review||review.success<review.trials||review.gain<entry*.32)return cmd
  b.purchase=target
  return null
}
