// clock_tower/workforce/machine.gd + crew.gd::_crush，平移到 80×100 的前院。
// 梭刀在两路各压一次同一株植物。保留原塔横向托盘间距 2.588m 下的接触范围。
import {coversLane} from './lanes.js'
import {CARDS,TICK_RATE as HZ} from './cards.js'
import {emit,pose,wound} from './field.js'
export const LOOM_ASH=800
export function loomBrake(g,u){
  return 1-.8*Math.min(1,Math.max(0,(u.recoilUntil-g.tick)||0)/HZ)
}
export function loomHit(g,u,ash=false){
  u.recoilUntil=g.tick+HZ
  const max=u.bodyMax||CARDS.loom.body
  const lost=Math.floor(100*(max-u.hp)/max)
  const threshold=u.nextStall||30
  if(lost<threshold&&!ash)return
  if(lost>=threshold)u.nextStall=lost-lost%30+30
  // 一次跨越多个档只写一个计时器，灰烬命中与该次的扣血档位不相加。
  u.stun=Math.max(u.stun||0,g.tick+HZ*2)
  pose(g,u,'stall',u.stun-g.tick)
  emit(g,'brake',u.x,u.y,{key:u.key,uid:u.uid})
}
export function loomTurn(g,u,rate){
  const l=u.contacts??=[]
  const step=CARDS.loom.speed*loomBrake(g,u)*rate/HZ
  u.x-=step
  u.loomPx=(u.loomPx||0)+step*80
  if(u.disarmUntil>g.tick)return
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(v.type!=='p'||v.hp<=0||v.born>g.tick||!coversLane(u,v.y)||v.travel>g.tick)continue
    const dx=(v.x-u.x)*2.588
    if(dx< -1.29||dx>.96||l.includes(v.uid))continue
    l.push(v.uid)
    wound(g,v,v.key==='rock'?50:100000,'z','crush',u)
    pose(g,u,'crush',8)
    emit(g,'crush',v.x,v.y,{key:u.key,uid:u.uid})
    if(u.hp<=0||u.stun>g.tick)break
  }
}
