// Small additive policy head. Parameters are fitted against paired deals with
// tools/solo-evolve.mjs. Zero is the original, hand-written tactical prior.
import {CARDS as C} from '../shared/cards.js'
import {PAWN,KING,BISHOP,ROOK} from '../shared/chess.js'
import {clamp} from './random.js'
import {preferences} from './preferences.js'
import {purchasing,reach} from './afford.js'
// Only role adjustments are shared across actions. Learned card interactions
// are applied once in opening.js. Old experimental policy tables are accepted
// only through an explicit offline override, never selected from a tarot list.
export function lesson(g,side){
  if(g.phase==='tarot'||g.spar?.bot===side&&g.spar.style!=='auto')return
  const other=side==='p'?'z':'p',us=g[side],foe=g[other]
  const cash=purchasing(g,side)
  const target=Math.max(100,...us.deck.map(id=>C[id].cost))
  const access=reach(cash,{cost:Math.max(175,target),initial:20},true)
  const pressure=Number(foe.tarot==='sun')+Number(foe.tarot==='death')*.5
  const pace=Number(us.tarot==='sun')+Number(us.tarot==='death')*.4
  const shortage=1-access
  // Capacity is already quantized to whole probability points. A second
  // rounding here hid the effect of an observed production ban.
  return {farm:15*shortage+8*pressure-9*pace,
    grow:9*shortage,bank:6*shortage,early:6*(pace-pressure),
    heavy:14*access+7*pace,stack:-8*shortage,cover:11*pressure,
    double:7*access,open:8*pace}
}
export function guidance(g,b,card,r,cost,foe,o,weights){
  const p=b.side==='p',w=weights||b.plan?.policy||preferences[b.side]
  const id=card.id,d=C[id],value=name=>w[name]||0
  if(card.kind==='skill'){
    const k=card.sign
    if(card.follow)return 0
    return value(k===PAWN?'promote':k===KING?'ward':k===BISHOP||k===ROOK?'strike':'jump')
  }
  if(!d||!r)return 0
  const dawn=o.age<36
  let t=value('bank')*(cost>0&&g[b.side].money-cost<50?1:0)
  if(d.economy||d.producer&&id!=='bloom'&&id!=='sunbean'){
    t+=value(dawn?'farm':'grow')
    if(r.flag&&r.fire>0)t+=value('cover')
    if(!p&&r.graves.length)t+=value('stack')
    if(p&&r.farms)t+=value('stack')
  }else if(p){
    if(d.line){
      t+=value(cost<=75?'cheap':'heavy')
      if(dawn)t+=value('early')
      if(r.flag&&r.load<180)t+=value('target')
      if(r.fire>0)t+=value('double')
      if(r.danger>.8||r.first<4.9)t+=value('support')
    }
    if(d.wall||d.trap||d.quick&&id!=='bloom'){
      if(r.cart===1)t+=value('cart')
      if(r.guns.length)t+=value('protect')
      if(r.eta>16&&!r.fire)t+=value('stall')
      if(foe.breach>.6)t+=value('counter')
    }
    if(id==='bloom')t+=value('bloom')
    if(id==='coffee')t+=value('wake')
  }else{
    if(d.speed){
      t+=value(cost<=50?'cheap':'heavy')
      if(dawn)t+=value('early')
      if(r.cart===1&&r.p.length<=1)t+=value('rush')
      if(r.mobs.length)t+=value('double')
      if(foe.stand>1&&cost>=75)t+=value('counter')
      if(r.flag&&r.fire)t+=value('stall')
      if(r.open)t+=value('open')
      if(d.air||d.leap)t+=value('bypass')
    }
    if(d.enemy)t+=value('grab')
  }
  return clamp(t,-78,78)
}
export function draftShift(s,id,ban,plan){
  const w=plan?.policy||preferences[s]
  return w[(ban?'ban_':'pick_')+id]||0
}
