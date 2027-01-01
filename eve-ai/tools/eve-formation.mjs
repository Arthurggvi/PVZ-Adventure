// Shared row encoder for the offline learner and the live search.
// g must be the actor's observation or its public forward simulation.
// No identity, RNG, future earnings, unobserved deal or episode id.
import {fields} from '../solo/features.js'
import {life,pace} from '../solo/board.js'
import {CARDS as C,ROWS,TARGET_HP,TICK_RATE as H,FRONT,START_FUNDS} from '../shared/cards.js'
import {TAROTS,price} from '../shared/tarot.js'

export const globalCount=70+2*TAROTS.length+2+2*5
export const rowNames=[
  'edge','flag','cart','moving','fire','air','guard','armor','load','frontHp',
  'pressure','danger','eta','finish','first','frontPlant','plants','walkers','obstacles','traps',
  'readyGuns','cashP','cashZ','blocked','flight','frozen','mobileHp','barrage','spread','fastest',
  'leftToKill','response'
]
const clip=(v,hi=2)=>Math.max(-hi,Math.min(hi,v))
const ready=(t,now)=>clip(1-Math.max(0,t-now)/(H*C.sun.cd),1)
function reserve(g,s,dst){
  const a=g[s]
  let cycle=0,paid=0,cheap=0,stops=0
  for(const k of a.deck){
    const d=C[k],cost=price(g,s,k)
    if(d.economy||d.producer||d.mushroom&&!a.deck.includes('coffee'))continue
    const t=Math.max(0,ready(a.cd[k]||0,g.tick))
    const spare=cost<=a.money
    cycle+=t
    paid+=t*Number(spare)
    cheap+=t*Number(cost<=C.grave.cost)
    if(spare&&(d.quick||d.wall||d.trap||d.air||d.leap||d.enemy))stops+=t
  }
  dst.push(clip(cycle/4),clip(paid/4),clip(cheap/3),clip(stops/2),ready(a.ability||0,g.tick))
}
export function formation(g,o,economy,prior){
  const x=prior?prior.slice(0,70):fields(g,o,economy)
  for(const side of ['p','z'])for(const k of TAROTS)x.push(+(g[side].tarot===k))
  x.push(+!!g.sudden,(g.overtime||0)/8)
  reserve(g,'p',x);reserve(g,'z',x)
  for(const r of o.rows){
    let readyGuns=0,fireSupport=0,flight=0,fast=0,frozen=0,mobile=0
    const front=r.lead
    for(const u of r.guns)if(!u.asleep&&!(u.stun>g.tick))readyGuns++
    for(const u of r.mobs){
      if(u.haze?.battery&&u.haze.mode==='call'){fireSupport++;continue}
      mobile+=life(g,u)
      if(u.air||u.hover)flight++
      if(u.stun>g.tick||u.stop>g.tick)frozen++
      fast=Math.max(fast,pace(g,u))
    }
    const d=front?life(g,front):0
    const goal=r.flag/TARGET_HP
    const eta=front?1/(1+Math.max(0,r.eta)/8):0
    const finish=goal&&r.fire?1/(1+Math.max(0,r.finish)/8):0
    x.push(
      Math.abs(r.y*2/(ROWS-1)-1),goal,+(r.cart===1),+(r.cart<0),
      clip(r.fire/50),clip(r.air/50),clip(r.guard/50),clip(r.shield/C.nut.hp),
      clip(r.load/1000),clip(d/800),clip(r.pressure),clip(r.danger/3),
      eta,finish,front?clip((FRONT-r.first)/FRONT):0,(r.reach+1)/FRONT,
      clip(r.p.length/4),clip(r.mobs.length/3),clip(r.walls/2),clip(r.trap/2),
      clip(readyGuns/3),clip(r.farms/2),clip(r.graves.length/2),+r.wallAhead,
      clip(flight/2),clip(frozen/2),clip(mobile/1000),clip(fireSupport/2),
      clip(r.flames.length/2),clip(fast*2),
      clip((r.flag+r.load-r.fire*C.grave.cd)/(START_FUNDS*6)),
      clip((mobile-r.guard*Math.min(20,r.eta))/(START_FUNDS*6)))
  }
  return x
}
