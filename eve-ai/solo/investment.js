// Cash-aware buy windows. A large bid is real only when the unit can
// become affordable before the estimated loss of the lane. Tactical skills,
// lethal lines, farm investment and immediate saves always remain candidates.
import {BASE,CARDS as C,START_FUNDS,TICK_RATE as HZ} from '../shared/cards.js'
import {isHeavy} from '../shared/pace.js'
import {price,SUN_DISCOUNT} from '../shared/tarot.js'
import {funds} from './finance.js'
import {timedAnswer} from './economy.js'
import {clamp,sum} from './random.js'

import {scout,matchEdge} from './scouting.js'
import {output,impactAt} from './output.js'

const fixed=(g,s)=>g.spar?.bot===s?g.spar.style:'auto'
const shortHorizon=(o,s)=>s==='p'?o.threat:o.finish
const premium=k=>{
  const v=scout[k]
  return v&&!v.farm&&!v.direct&&!v.burst&&!C[k].requires&&
    (v.mobile||v.line||v.aim>0||C[k].fixed)&&C[k].cost>START_FUNDS
}
const synergy=(team,id)=>scout[id].upgrades.some(k=>team.deck.includes(k))
function opportunity(g,s,o,k,foe){
  const d=C[k],card=scout[k],p=s==='p',team=g[s]
  const opp=foe.rebut?.(k)||0
  const pressure=o.rows.reduce((best,r)=>{
    const q=p?r.lead:r.guns[0]
    return Math.max(best,q?matchEdge(k,q.key):0)
  },0)
  // Charge for a credible answer, not just its presence in the enemy deck.
  let v=39+24*card.siege+19*card.impact+15*card.capacity+26*pressure-53*opp
  if(p){
    const shelter=o.plants.some(u=>u.key==='umbrella')
    const risk=shelter?0:foe.max(g.z.deck.filter(id=>C[id].enemy))
    const alive=o.plants.filter(u=>u.key===k&&!u.echo).length
    const weapon=output[k]
    v-=risk*49+alive*18
    if(synergy(team,k))v+=24
    if(card.line&&o.rows.some(r=>r.load>card.aim*20))v+=8*card.impact
    if(!card.line&&o.danger<.5)v-=32
    if(card.line){
      let gain=0
      for(const row of o.rows)gain=Math.max(gain,impactAt(o,k,row.y))
      v+=clamp(21*(gain-1),-24,35)
      if(weapon.burst>Math.max(...o.rows.map(r=>r.load+r.flag)))v-=14
    }
    return v
  }
  const tank=o.horde.some(u=>u.key==='clockdoor'&&u.hp>400)
  const walls=o.rows.filter(r=>r.walls).length
  if(card.wave)v+=team.tarot==='death'?30:-foe.ash*35
  else if(d.air)v+=foe.single('blover')>.42?-120:o.rows.some(r=>r.open&&!r.air)?48:13
  else if(k==='clockdoor')v+=tank?-72:team.deck.some(id=>C[id].job)?30:0
  else if(d.haze&&d.job)v+=tank?51:walls*6-foe.ash*17
  else if(card.breach||d.boss)v+=Math.min(36,walls*15)-foe.ash*30
  else if(card.crossing<20)v+=o.holes?37:-walls*7
  else if(d.fixed)v+=o.pressure>1?14:-65
  if(k==='digger'&&!o.plants.some(u=>C[u.key].line&&u.x<3))v-=55
  if(k==='pocketwatch'&&!o.horde.some(u=>u.key!=='grave'&&scout[u.key]?.capacity>.5))v-=90
  return v
}
function protectedLane(o,lane,s){
  if(s==='p')return lane.open&&lane.lead&&lane.eta<14||lane.flag&&lane.load<150&&lane.finish<6&&o.finish<7
  return lane.open&&lane.lead&&lane.eta<10||lane.flag&&lane.finish<8
}
function force(g,s,o,cmd,h){
  const r=o.rows[cmd.y],k=cmd.id,d=C[k],team=g[s]
  let score=0
  if(s==='p'){
    if(output[k]?.independent||k==='melon'&&team.levels.melon){
      const files=o.rows.filter(q=>Math.abs(q.y-r.y)<=1)
      score+=sum(files,q=>(q.flag?13:0)+(q.fire<14?8:0)+(q.mobs.length?7:0))-(files.length===3?0:36)
    }
    if(scout[k].line)score+=clamp((impactAt(o,k,cmd.y)-1)*30,-32,39)
    if(r.flag&&r.fire<output.pea.focus)score+=19
    if(cmd.x>=r.first-.75&&r.lead)score-=77
    if(o.plants.some(u=>u.key==='umbrella'&&Math.abs(u.x-cmd.x)<=1&&Math.abs(u.y-r.y)<=1))score+=45
  }else{
    const tank=r.mobs.find(u=>u.key==='clockdoor'&&u.hp>400)
    if(tank&&['hazeRadio','hazeMG','hazeRifle','mainspring'].includes(k)&&tank.x<cmd.x+.2)score+=129
    if(r.open&&d.speed>.32)score+=69
    if(r.walls&&scout[k].breach)score+=39
    if(r.flag&&r.finish<14&&!d.air&&!d.edge)score+=22
    if(r.cart<0&&!d.boss&&!d.edge)score-=100
  }
  return score+h
}
// Invert the observed stepwise cash curve. Interpolation can promise a
// purchase before the first coin has dropped. Re-use identical windows.
export function affordableAt(at,cash,cost,cd,horizon){
  if(cd>horizon)return Infinity
  if(cost<=cash||at(cd).mean>=cost)return cd
  if(at(horizon).mean<cost)return Infinity
  let lo=cd,hi=horizon
  for(let i=0;i<6&&hi-lo>.4;i++){
    const mid=(lo+hi)/2
    if(at(mid).mean>=cost)hi=mid
    else lo=mid
  }
  return hi
}
// Price a shared heavy discount on its exact public boundaries. Spending
// on another heavy card starts a fresh clock. A predicted guard income is
// never added while an attack still has time to be intercepted.
export function reserveWindow(g,s,key,at,cd,limit,reserve=0){
  const now=g.tick
  const need=t=>price(g,s,key,now+Math.floor(t*HZ))+reserve
  if(!g.guard||!isHeavy(C[key])||need(limit)===need(cd)){
    return affordableAt(at,g[s].money,need(cd),cd,limit)
  }
  if(cd>limit)return Infinity
  if(at(cd).mean>=need(cd))return cd
  if(at(limit).mean<need(limit))return Infinity
  let lo=Math.ceil(cd*HZ),hi=Math.floor(limit*HZ)
  while(lo<hi){
    const mid=(lo+hi)>>1
    if(at(mid/HZ).mean>=price(g,s,key,now+mid)+reserve)hi=mid
    else lo=mid+1
  }
  return lo/HZ
}
// Compare two cash paths on exactly the same payout curve. A filler the AI
// can afford now may delay a real attack, but only up to the next safe
// receipt. For a Sun hand this play can also make the intended play cheaper.
export function postponement(g,s,plan,id,sheet){
  const a=g[s],cost=price(g,s,id),cut=a.tarot==='sun'?SUN_DISCOUNT:0
  const wait=g.spar?.bot===s?(g.spar.delay||0)/HZ:0
  const after=g.guard&&isHeavy(C[id])&&isHeavy(C[plan.k])?
     {...g,[s]:{...g[s],heavyAt:g.tick}}:g
  const target=plan.cost-Math.min(cut,price(g,s,plan.k))+cost
  const lower=Math.max(plan.dt,wait)
  if(after===g&&target<=a.money)return lower-plan.dt
  const at=sheet.at
  const next=g.guard&&isHeavy(C[plan.k])?
    reserveWindow(after,s,plan.k,at,lower,plan.limit,(plan.reserve||0)+cost-Math.min(cut,price(after,s,plan.k))):
    affordableAt(at,a.money,target,lower,plan.limit)
  return next-plan.dt
}

// Price the response that must still be affordable shortly after a purchase.
// Incoming money counts only if it arrives after the first play and before
// the threatened objective. A discounted answer never creates free cash.
export function insurance(g,s,window,sheet,dt,need){
  if(!need||!sheet)return need
  const gap=Math.min(window,dt+C[BASE[s]].cd*.5)
  const base=sheet.at(dt),after=sheet.at(gap)
  const guaranteed=Math.max(0,(after.guaranteed??g[s].money)-(base.guaranteed??g[s].money))
  const gain=Math.max(0,after.mean-base.mean)
  const rebate=g[s].tarot==='sun'?SUN_DISCOUNT:0
  const paid=Math.min(gain,guaranteed+Math.max(0,gain-guaranteed)*.45)
  return Math.max(0,need-rebate-paid)
}

export function investment(g,s,o,b,actions,foe,sheet,intent){
  if(b.level!==3||b.plan?.train||b.side!==s||!actions.length)return
  const team=g[s],plant=s==='p',style=fixed(g,s)
  const rate=sheet?.own.flow??(plant?o.farms:o.graves),clock=shortHorizon(o,s)
  const protectedCash=sheet&&((plant&&o.holes&&(foe.surge>1.2||foe.max(['balloon','neonballoon'])>.31))||
    (!plant&&g.p.stat.broken&&o.finish<18))?timedAnswer(g,s,foe,o):0
  const emergency=plant?o.threat<8||o.danger>=4.5:g.p.stat.broken>=2&&o.finish<11
  const opening=plant?o.rows.some(r=>r.guns.length):o.graves>=3
  const canBank=!emergency&&(style!=='rush'||o.age>=47)&&clock>8&&opening&&(rate>=3||g.sudden)
  const extra=canBank&&o.age>=60?Math.min(12,Math.max(0,(clock-12)*.45)):0
  const horizon=Math.max(0,Math.min(clock-3,sheet?.horizon??40,g.sudden?5:14+(intent?.bank||0)*10+(style==='guard'?6:0)+extra))
  const sun=team.tarot==='sun'
  const cards=team.deck.filter(k=>premium(k)&&(team.cd[k]||0)<=g.tick+horizon*HZ)
  let plan=null
  if(cards.length){
    const bank=canBank?(sheet?sheet.at(horizon):funds(g,s,horizon)):{mean:team.money}
    const growth=Math.max(0,bank.mean-team.money)
    for(const k of cards){
      const cost=price(g,s,k)
      const cd=Math.max(0,((team.cd[k]||0)-g.tick)/HZ,((team.nextPlay||0)-g.tick)/HZ)
      let reserve=plant&&scout[k].line&&foe.surge<=1.2?0:protectedCash
      if(reserve&&sheet&&canBank){
        const when=reserveWindow(g,s,k,sheet.at,cd,horizon)
        if(!Number.isFinite(when))continue
        reserve=insurance(g,s,clock,sheet,when,reserve)
      }
      const debt=Math.max(0,(sheet?price(g,s,k,g.tick+Math.floor(horizon*HZ)):cost)+reserve-team.money)
      if(debt>growth||!canBank&&cd>0)continue
      const dt=sheet?reserveWindow(g,s,k,sheet.at,cd,horizon,reserve):Math.max(cd,debt?horizon*debt/growth:0)
      if(!Number.isFinite(dt))continue
      if(!dt&&!actions.some(a=>a.cmd.id===k&&a.cmd.kind==='play'))continue
      let v=opportunity(g,s,o,k,foe)-dt*1.72*(20/(20+extra))
      if(style==='guard')v+=Math.min(20,10*cost/START_FUNDS)
      if(v>(plan?.v??34))plan={k,cost:price(g,s,k,g.tick+Math.floor(dt*HZ))+reserve,reserve,v,dt,limit:horizon}
    }
  }
  const cover=plant?o.threat<12:g.p.stat.broken>=2&&o.finish<14
  const ramp=!cover&&!g.sudden&&rate<(style==='guard'?6:4)&&o.age<64
  const save=plan&&plan.dt>0&&canBank
  const lost=Object.create(null)
  for(const a of actions){
    const cmd=a.cmd
    if(cmd.kind!=='play')continue
    const k=cmd.id,r=o.rows[cmd.y],d=C[k],cost=price(g,s,k)
    const live=protectedLane(o,r,s)
    if(plant&&d.requires&&d.line){
      const bonus=cost===0?212:88
      if(!emergency||live||!cost)a.score+=bonus
    }
    if(ramp&&d.economy&&o.age>=7&&style!=='rush'&&!emergency)a.score+=style==='guard'?71:32
    if(!plan||a.score>490)continue
    if(k===plan.k){
      if(emergency&&!live)continue
      if(plan.dt>0&&!live&&team.money<plan.cost){a.score*=.2;continue}
      a.score+=force(g,s,o,cmd,clamp(plan.v*1.27,25,135))
      continue
    }
    if(!save||!cost||live||emergency||a.score>300)continue
    if(d.economy&&(rate<4||style==='guard'&&rate<6))continue
    if(plant&&(k==='bloom'||k==='coffee'&&r.cells[cmd.x]?.asleep||r.lead&&r.eta<10))continue
    if(!plant&&(r.open&&d.speed>.32||r.finish<11||d.enemy&&r.lead))continue
    if(team.money-cost>=plan.cost||sun&&cost<=SUN_DISCOUNT)continue
    const slip=sheet?(lost[k]??=postponement(g,s,plan,k,sheet)):Infinity
    if(slip<=.7)continue
    if(o.age<24&&plant&&!r.fire&&r.flag&&d.line&&cost<=75)continue
    if(plant&&!o.rows.some(r=>r.fire>=5))continue
    // A discount trigger worth more than its own price can fund the plan.
    if(sun&&sum(team.deck,id=>id!==k&&team.cd[id]<g.tick+220?Math.min(price(g,s,id),SUN_DISCOUNT):0)>cost)continue
    if(!Number.isFinite(slip)){a.score=0;continue}
    const lostShare=clamp(slip/Math.max(1,plan.dt),0,1)
    a.score-=Math.min(Math.max(0,a.score),plan.v*lostShare*(1+(intent?.bank||0)))
  }
  return plan
}

// A Bloom pays in three instalments. A single "spend now" decision made
// after the first instalment can strand the 150–200 cost card for a minute.
// Reserve that short window only when a real, legal follow-up is imminent.
export function harvestWindow(g,o,actions,sheet,foe){
  const team=g.p
  if(g.sudden||sheet.style==='rush'||team.tarot==='sun'||team.stat.broken>=2&&o.finish<8||
    o.threat<10||o.danger>3||o.rows.some(r=>r.open&&r.lead?.air&&r.eta<15))return
  const bloom=team.deck.includes('bloom')
  const collecting=bloom&&o.plants.some(u=>u.key==='bloom'&&u.hp>0&&!u.echo)||
    g.drops?.some(d=>d.side==='p'&&!d.collecting&&d.amount>=50)
  if(!collecting&&(!bloom||o.farms<3||o.age>160||team.cd.bloom>g.tick+6*HZ))return
  const budget=sheet.at(collecting?2.3:6)
  let reserve=0,slot='',utility=0
  if(!collecting){
    const cost=price(g,'p','bloom')
    if(budget.mean<cost||!o.rows.some(r=>!r.lead&&r.p.length<4)||!o.rows.some(r=>r.fire>0))return
    reserve=cost;slot='bloom'
  }else{
    for(const key of team.deck){
      if(!premium(key)||team.cd[key]>g.tick+2.3*HZ)continue
      const cost=price(g,'p',key)
      if(cost<125||cost>budget.mean||team.money>=cost&&!actions.some(a=>a.cmd.id===key))continue
      const value=opportunity(g,'p',o,key,foe)+Number(synergy(team,key))*21
      if(value<45||value<=utility)continue
      utility=value;slot=key;reserve=cost
    }
  }
  if(!slot)return
  for(const a of actions){
    const c=a.cmd
    if(c.kind!=='play'||a.score>=420)continue
    const r=o.rows[c.y],k=c.id
    if(k===slot){
      if(r.first>c.x+1.3&&a.score>0)a.score+=slot==='bloom'?94:72
      continue
    }
    const cost=price(g,'p',k)
    if(!cost||k==='coffee'||k==='blover'||C[k].requires||k==='bloom'||budget.mean-cost>=reserve)continue
    if(protectedLane(o,r,'p')||r.lead&&r.eta<12||r.flag&&r.fire&&r.finish<10)continue
    if(k==='snap'&&o.rows.some(v=>Math.abs(v.y-r.y)<=1&&v.open&&v.lead&&v.eta<16))continue
    if(collecting||budget.guaranteed>=reserve)a.score*=.08
    else a.score*=.27
  }
}

// Keep the first high-cost purchase within reach when a small discretionary
// spend would miss the next public payout. Recompute for each visible turn.
// Never assume a harvest will survive, or use another player's future clock.
export function firstPurchase(g,s,o,actions,sheet,foe){
  if(!actions.length||g.sudden||sheet.style==='rush'||o.age<24)return
  const a=g[s],plant=s==='p',sun=a.tarot==='sun'
  if(o.threat<10||o.danger>=4||o.finish<7&&g.p.stat.broken>=2)return
  if(plant?o.farms<3||!o.rows.some(r=>r.fire>0):o.graves<3)return
  const horizon=sheet.style==='guard'?12:9
  let slot='',priceDue=0,gain=0,expected
  for(const k of a.deck){
    const d=C[k]
    if(!premium(k)||a.stat.byCard[k]||a.cd[k]>g.tick+horizon*HZ)continue
    const cost=price(g,s,k)
    if(cost<START_FUNDS+C[BASE[s]].cost)continue
    if(plant&&foe.max(['flyer','bungee'])>.55&&!o.plants.some(u=>u.key==='umbrella')&&!o.holes)continue
    if(!plant&&foe.ash>.65&&!scout[k].wave&&!d.screen)continue
    const due=Math.max(0,((a.cd[k]||0)-g.tick)/HZ,((a.nextPlay||0)-g.tick)/HZ)
    expected??=sheet.at(horizon)
    const reserve=plant&&o.holes&&foe.surge>1.25?timedAnswer(g,s,foe,o):0
    const want=cost+reserve
    if(want>expected.mean||!due&&cost<=a.money&&!actions.some(q=>q.cmd.kind==='play'&&q.cmd.id===k))continue
    const v=opportunity(g,s,o,k,foe)-due*1.8-Math.max(0,want-a.money)*.18
    if(v>Math.max(39,gain)){gain=v;slot=k;priceDue=want}
  }
  if(!slot)return
  const active=a.cd[slot]<=g.tick&&price(g,s,slot)<=a.money
  for(const action of actions){
    const c=action.cmd
    if(c.kind!=='play'||action.score<=0)continue
    const k=c.id,r=o.rows[c.y],d=C[k]
    if(k===slot){
      if(active&&(plant?r.first>c.x+.95:r.cart>=0))action.score+=Math.min(97,gain)
      continue
    }
    const fee=price(g,s,k)
    if(!fee||action.score>295||fee<=(sun?SUN_DISCOUNT:0)||d.requires||d.quick||d.producer||d.economy)continue
    if(plant&&(k==='coffee'||r.lead&&r.eta<16||r.flag&&r.fire&&r.finish<15||o.holes&&foe.cut))continue
    if(!plant&&(r.open||r.flag&&r.finish<15||d.enemy&&r.fire>0||o.threat<17))continue
    if(expected.mean-fee+(sun?SUN_DISCOUNT:0)>=priceDue)continue
    if(active&&a.money>=priceDue)action.score*=.5
    else if(!active&&expected.mean>=priceDue)action.score*=.18
  }
}
