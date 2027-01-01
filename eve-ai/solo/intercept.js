// Visible approach windows for conventional ground attacks. Jump, flight,
// throws and special breaches retain their dedicated rescue logic.
import {CARDS as C,BASE,TICK_RATE as H,GOAL} from '../shared/cards.js'
import {CS} from '../shared/drops.js'
import {canFreeze} from '../shared/field.js'
import {front,price,strengthened,SUN_DISCOUNT} from '../shared/tarot.js'
import {deathHP} from '../shared/promotions.js'
import {hardTime} from '../shared/promotion-control.js'
import {iceEligible} from '../shared/touch-plants.js'
import {FLAME} from '../shared/haze-stance.js'
import {BASE as step} from '../shared/haze-cards.js'
import {doorway} from '../shared/mowers.js'
import {guardedMine} from '../shared/spring.js'
import {crush,intercept,leaps,life,pace} from './board.js'
import {profile} from './output.js'
import {spotError} from './placement.js'

const stake=C[BASE.p].cost
const economy=C[BASE.p].cd
const spray=u=>C[u.key].haze&&C[u.key].job===FLAME&&!u.haze?.injured
const gap=.46

// Account for the remaining part of a public charge, not a permanent
// speed buff. Control clocks already running are part of the wait.
export function approach(g,r){
  const v=r.lead
  if(!v||!Number.isFinite(v.x)||r.cart<0||r.toss||v.air||v.hover||v.jump||v.burrow||
     v.shift||v.laneShift?.until>g.tick||leaps(v)||v.retreat||v.reverse)return
  const flame=spray(v)
  if(!flame&&crush(v))return
  const current=pace(g,v)
  if(!current)return
  const {x,wait}=intercept(g,v),h=v.haze
  const buff=v.chariotUntil>g.tick?v.chariotUntil:v.slow>g.tick?v.slow:0
  const speed=buff?pace({...g,tick:buff},v):current
  if(!speed)return
  const charge=h?.mode==='rush'
  const rush=charge?h.left/H:Math.max(0,(buff-g.tick)/H-wait)
  const fast=charge?step*3.12*current/C[v.key].speed:current
  const arrival=(cell,reach=gap)=>{
    const distance=Math.max(0,x-cell-reach)
    return wait+Math.min(rush,distance/fast)+Math.max(0,distance-rush*fast)/speed
  }
  const at=t=>x-Math.min(rush,Math.max(0,t-wait))*fast-Math.max(0,t-wait-rush)*speed
  // A nozzle ignores ground traps. A wall does not shield the guns behind
  // it. During a burst the next pulse can already be in flight.
  const nozzle=flame?Math.max(wait,(h?.wait||0)/H):0
  const impact=cell=>flame?Math.max(nozzle,arrival(cell,318/80))+(h?.mode==='burn'?0:.55):arrival(cell)
  let asset=-1
  for(const a of r.p)if(a.x<=x+.18&&!a.echo&&(C[a.key].line||C[a.key].producer)&&a.x>asset)asset=a.x
  const end=r.cart?-.28:(doorway(v.key)-15)/80
  const open=Math.max(wait,r.eta+arrival(end,0)-wait-Math.max(0,x-end)/current)
  const deadline=asset<0?open:Math.min(open,impact(asset))
  const hp=Math.max(1,life(g,v)-deathHP(v))
  const safe=Math.max(0,Math.max(v.chariotUntil||0,v.inv||0,v.climbing||0,v.warpUntil||0)-g.tick)/H
  return {v,wait,flame,arrival,at,impact,asset,deadline,hp,safe,open}
}

// A level-two mine starts armed. Otherwise the first 15s are vulnerable
// and its 30-frame emergence is bite-proof, but cannot yet detonate.
export function mineLimit(g,r,m=approach(g,r),due=0){
  if(!m||guardedMine(m.v))return -1
  const armed=g.p.levels?.mine>=2
  const x=m.at(due+(armed?0:15))
  return Math.max(-1,Math.min(front(g,'p',r.y,'mine')-1,Math.floor(x+(armed ? .24 : -gap))))
}

function grade(g,r,m,id,x,due){
  const d=C[id],lv=g.p.levels?.[id]||0
  const {v,deadline,hp,flame,safe,open}=m
  const fire=r.guard
  const at=m.at(due),ahead=at-x
  if(due>open)return -1
  if(id==='iceberg'){
    if(!iceEligible(g,v)||v.stun>g.tick||ahead<-.35)return -1
    const catchAt=Math.max(due,m.arrival(x,.6))
    if(catchAt+.5>=open||flame&&catchAt>Math.max(due,m.impact(x)))return -1
    const frozen=hardTime({tick:g.tick+Math.ceil((catchAt+.5)*H)},{...v},10*H)/H
    if(!frozen)return -1
    return fire*(deadline+frozen-safe)>=hp?1:0
  }
  if(id==='freeze'){
    const wake=due+1
    if(wake>=open||wake<m.wait)return -1
    const cold=v.slow>g.tick||v.frozenUntil>g.tick
    const extra=lv>=2?2:0
    const lock=canFreeze(v)?hardTime({tick:g.tick+Math.ceil(wake*H)},{...v},((cold?3:4)+extra)*H)/H:0
    const drag=Math.min(Math.max(0,deadline-wake),(20+extra-lock)*.5)
    return fire*(deadline+lock+drag-safe)>=hp?1:0
  }
  if(d.line){
    if(ahead<.24)return -1
    const q=profile(id,lv)
    if(!q?.focus)return 0
    const time=Math.min(deadline,m.impact(x))
    const active=Math.max(0,time-Math.max(safe,due+q.delay))
    const damage=q.focus*active*(strengthened(g,'p',id)?2:1)
    return (fire*(time-safe)+damage)*(1+Math.min(1,q.control))>=hp?1:0
  }
  if(d.wall){
    if(ahead<-.18||flame)return -1
    if(id==='garlic')return 0
    const hold=d.hp/(C[v.key].haze?149:100)
    return fire*(open+hold-safe)>=hp?1:0
  }
  let strike=due+1
  if(id==='bite'||id==='squash'){
    const start=Math.max(due,m.arrival(x,1.48))
    const bite=id==='bite'
    strike=start+(bite ? .75 : 2.5)
    if(ahead<(bite ? -.27 : -1.48)||strike>=open)return -1
    if(flame&&start>Math.max(due,m.impact(x))+.5)return -1
    if(bite)return strike>=safe?1:-1
  }else if(id==='mine'){
    strike=Math.max(m.arrival(x,.5),due+(lv>=2?0:16.5))
    if(x>mineLimit(g,r,m,due)||strike>=open)return -1
  }else if(id==='pepper'||id==='cherry'||id==='doom'){
    if(due+1>=open||id!=='pepper'&&Math.abs(m.at(due+1)-x)>(id==='doom'?2.8:1.41))return -1
  }else return 0
  // Broken city-paper protection permits ash and blast only.
  if(strike<safe&&(v.key!=='neonpaper'||v.chariotUntil>g.tick+strike*H))return -1
  const blast=lv===4&&(id==='cherry'||id==='pepper')?3600:1800
  return hp<=blast*(strengthened(g,'p',id)?2:1)?1:0
}

// A zero-cost delay can help a shooter. It cannot pay for the answer
// needed when its timer ends. Keep the fee for a real clear or blocker.
export function fits(g,r,m,id,due,host){
  if(!m)return true
  const d=C[id]
  if(id==='hypno'||id==='seeker'||id==='thyme')return true
  if(!d.line&&!d.trap&&!d.wall&&!d.quick&&id!=='bite')return true
  if(host)return grade(g,r,m,id,host.x,due)>0
  const limit=front(g,'p',r.y,id)
  for(let x=0;x<limit;x++){
    if(grade(g,r,m,id,x,due)!==1)continue
    if(!spotError(g,'p',d.requires||id,x,r.y))return true
  }
  return false
}

// Preserve a nearly affordable clear for this file. A waiting action
// cannot spend expected income, block its own landing square or save a
// card whose cooldown finishes after contact.
function bridge(g,o,r,m,list){
  if(!r.open||m.deadline<=1.5||!list.length)return
  const end=g.tick+1.5*H
  let hold=0
  for(const id of g.p.deck){
    if(id!=='squash'&&id!=='mine'&&id!=='pepper'&&id!=='cherry'&&id!=='bite')continue
    const fee=price(g,'p',id)
    let tick=Math.max(g.tick,g.p.cd[id]||0,g.p.nextPlay||0)
    if(tick>end||tick===g.tick&&fee<=g.p.money)continue
    let cash=g.p.money
    for(const d of g.drops){
      if(cash>=fee)break
      if(d.side!=='p'||d.collecting||!(d.fly<=end*CS))continue
      tick=Math.max(tick,Math.ceil(d.fly/CS))
      cash+=d.amount
    }
    if(cash<fee||!fits(g,r,m,id,(tick-g.tick)/H))continue
    const need=g.p.money+fee-cash-(g.p.tarot==='sun'?SUN_DISCOUNT:0)
    if(need<=0)return
    if(!hold||need<hold)hold=need
  }
  if(!hold)return
  for(let i=list.length-1;i>=0;i--){
    const c=list[i].cmd
    if(c.kind!=='play'||g.p.money-price(g,'p',c.id)>=hold)continue
    const d=C[c.id]
    const line=o.rows[c.y]
    if(d.producer||d.line&&!d.requires&&(line===r||!line.lead&&line.finish>economy)||line===r&&d.wall)
      list.splice(i,1)
  }
}

// Give the search real answers before width pruning. Only re-rank eligible
// legal orders. A guardable empty file, a known kill or an airborne attack
// remains with its own planner.
export function rankStops(g,o,list){
  if(!list.length||!o.horde.length)return
  const closing=g.p.stat.broken>=GOAL-1&&o.finish<economy
  let changed=false
  for(const r of o.rows){
    if(!r.lead||r.cart<0||r.trap||r.toss)continue
    const m=approach(g,r)
    if(!m||!r.open&&m.asset<0||m.deadline>economy*2.5||closing&&o.finish+1<r.eta)continue
    if(r.guard*(r.wallAhead&&!m.flame?r.eta:m.deadline)>=m.hp||r.p.some(v=>v.bomb||v.key==='pepper'&&!v.asleep))continue
    const priority=r.open?1:m.flame?1:.48
    if(r.mobs.length>1){
      // Reward a confirmed sweep of several walkers. Do not let the
      // nearest unit certify the rest of a convoy or an airborne threat.
      for(const a of list){
        const c=a.cmd
        if(c.y!==r.y||c.kind!=='play'||c.id!=='pepper'&&c.id!=='cherry')continue
        if(r.mobs.every(v=>{
          const q=v===m.v?m:approach(g,{...r,lead:v})
          return q&&grade(g,r,q,c.id,c.x,0)===1
        })){
          a.score+=priority*stake*2
          changed=true
        }
      }
      continue
    }
    const options=[]
    let best=Infinity
    for(const a of list){
      const c=a.cmd
      if(c.kind!=='play'||c.y!==r.y)continue
      const d=C[c.id]
      if(d.mushroom||d.requires||!d.trap&&!d.wall&&!d.line&&c.id!=='bite'&&c.id!=='pepper'&&c.id!=='cherry')continue
      const strength=grade(g,r,m,c.id,c.x,0),cost=price(g,'p',c.id)
      options.push({a,strength,cost})
      if(strength===1)best=Math.min(best,cost)
    }
    if(!Number.isFinite(best)){
      bridge(g,o,r,m,list)
      continue
    }
    for(const {a,strength,cost} of options){
      // A short reply tree may assume a second purchase on a naked file.
      // Preserve the actual budget and deadline for a single-order proof.
      if(r.open&&!r.guard&&!r.wallAhead&&m.asset<0&&Number.isFinite(m.open))
        a.stop={uid:m.v.uid,cost,clear:strength===1,seconds:m.open}
      if(strength===1)a.score+=priority*(stake*1.9+Math.min(stake,Math.max(0,stake+best-cost)))
      else if(cost>=best||m.flame||!r.guard)a.score-=priority*stake*1.45
    }
    changed=true
  }
  if(changed)list.sort((a,b)=>b.score-a.score)
}
