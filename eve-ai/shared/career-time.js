// Time belongs to the promoted card. It advances in battle ticks even if
// the card is in the Tower pool or has no representative on the battlefield.
import {CARDS,TICK_RATE as HZ} from './cards.js'
import {seconds} from './promotion-book.js'

export const CLOCK_FAMILY=Object.freeze(['clockbucket','clockdoor','mainspring','pocketwatch','restorer','regulator'])
export const LOOM_GAP=[0,60,45,30,15]
export const LOOM_CAP=[0,20,35,50,65]
const cycle=180*HZ
export const clockPrice=(fee,rank,age)=>rank>0?
  Math.ceil(fee*(5-Math.min(rank+1,1+Math.floor(Math.max(0,age)/60)))/5):fee
export const loomMinCost=rank=>Math.ceil(CARDS.loom.cost*(100-LOOM_CAP[rank])/100)
export const loomMinDelay=rank=>CARDS.loom.cd*(rank?90-LOOM_CAP[rank]:100)/100

// Count whole intervals without per-frame mutations. Fractional progress
// is exact because every period divides 180 seconds. Capped ticks do not
// accumulate extra discounts to cash in after the next promotion.
const progress=(entry,at)=>entry.fraction+Math.max(0,at-entry.at)*(180/LOOM_GAP[entry.rank])
export function loomValue(entry,at){
  const raw=progress(entry,at),n=Math.floor(raw/cycle),lv=entry.rank
  return {cost:Math.max(loomMinCost(lv),entry.cost-25*n),
    delay:Math.max(loomMinDelay(lv),entry.delay-5*n),fraction:raw%cycle}
}
function makeLoom(lv,at){
  return {rank:lv,at,cost:CARDS.loom.cost,delay:CARDS.loom.cd,fraction:0}
}
export function careerPrice(g,key,lv,fee,at){
  if(key==='loom'){
    const entry=g.z.loomCycle??makeLoom(lv,g.start)
    return Math.max(loomMinCost(lv),entry.cost-25*Math.floor(progress(entry,at)/cycle))
  }
  if(!CLOCK_FAMILY.includes(key))return fee
  return clockPrice(fee,lv,(at-(g.z.clockSince?.[key]??g.start))/HZ)
}
export function careerDelay(g,key,lv,cd,at=g.tick){
  if(key==='basic')return lv>=3?2.5:5
  if(key==='frostimp'&&lv>=2)return 25
  if(key==='loom')return loomValue(g.z.loomCycle??makeLoom(lv,g.start),at).delay
  return cd
}
export function careerPromoted(g,key,lv){
  const m=g.z,t=g.tick
  if(CLOCK_FAMILY.includes(key)){
    ;(m.clockSince??={})[key]??=t
    if(key==='mainspring'&&lv===4)m.springAt=t+120*HZ
  }else if(key==='loom'){
    const old=m.loomCycle
    m.loomCycle=old?{...loomValue(old,t),at:t,rank:lv}:makeLoom(lv,t)
  }else if(key==='basic'&&lv===4){
    m.resupply={count:3,next:0}
    if(m.deck.includes(key))m.cd.basic=t
  }
}
// Evaluate both branches on the completion frame. The new clock must not
// earn a discount for time spent in battle before the first promotion.
export function promotionPreview(g,side,key){
  const current=g[side],lv=current.levels?.[key]||0
  if(lv>=seconds.length)return null
  const tick=g.tick+HZ*seconds[lv],before={...g,tick}
  const seat={...current,levels:{...current.levels,[key]:lv+1}}
  const after={...before,[side]:seat}
  if(side==='z'){
    if(key==='basic'&&lv===3)seat.cd={...current.cd}
    if(CLOCK_FAMILY.includes(key))seat.clockSince={...current.clockSince}
    careerPromoted(after,key,lv+1)
  }
  return {before,after}
}
// The unit has one sequential recharge timer. Existing readiness consumers
// only see a lock if the card has run out. Each charge still pays full cost.
export function stockReady(g){
  const m=g.z,q=m.resupply
  if(!q||q.count>=3)return
  if(!q.count&&m.cd.basic!=null&&m.tarot!=='tower')q.next=Math.min(q.next,m.cd.basic)
  if(g.tick<q.next)return
  if(++q.count<3)q.next=g.tick+q.interval
  else q.next=0
  if(m.deck.includes('basic')&&m.tarot!=='tower')m.cd.basic=g.tick
}
export function stockPaid(g,ticks){
  const m=g.z,q=m.resupply??={count:3,next:0}
  if(q.count===3)q.next=g.tick+ticks
  q.interval=ticks
  q.count=Math.max(0,q.count-1)
  if(m.tarot!=='tower')m.cd.basic=q.count?g.tick:q.next
}
export function stockCut(g,team,ticks){
  const q=team.resupply
  if(!q||q.count===3||!team.deck.includes('basic'))return
  q.next=Math.max(g.tick,q.next-ticks)
  stockReady(g)
}
