// 1.3 infantry.gd / orders.gd。姿态计时走关卡时钟，脚步与普通啃咬走角色倍率。
// 自己刚触发的军令与炮击不会因双方单位在 units 里的排列先后多走一帧。
import {CARDS, TICK_RATE as Hz} from './cards.js'
import {attackable, cap, crackIce, emit, pose, wound} from './field.js'
import {prey} from './zombie-skills.js'
import {hazeRank} from './path-haze.js'

export const LINE=0,RIFLE=1,MG=2,PACK=3,OFFICER=4,RADIO=5,ARMOR=6,FLAME=7
export const frames=seconds=>Math.ceil(seconds*Hz-1e-8)
export const micros=()=>1000000/Hz
export const active=(g,u)=>!!u.haze&&u.hp>0&&u.born<=g.tick&&!(u.warpUntil>g.tick)
export const sweeping=u=>u.haze?.job===MG&&u.haze.mode==='burst'&&!!hazeRank(u)
export const locked=(g,u)=>u.stun>g.tick||u.disarmUntil>g.tick||u.travel>g.tick||u.hold>g.tick||!!u.shift
export const distance=(u,x,y)=>Math.hypot((u.x-x)*80,(u.y-y)*100)
export function smooth(lo,hi,x){
  const a=cap((x-lo)/(hi-lo),0,1)
  return a*a*(3-2*a)
}
export function cue(g,u,name){
  emit(g,'hSignal',u.x,u.y,{uid:u.uid,key:u.key,cue:name})
}
export function command(g,u,mode,n){
  const h=u.haze
  h.mode=mode
  h.left=h.duration=n
  h.at=g.tick
  if(mode==='rush'){
    h.spent=false
    h.armed=h.job===PACK&&(!h.explosions||h.explosions===1&&hazeRank(u)>=3)
  }
  if(mode==='burst')h.burst=0
  if(mode==='down'||mode==='drop'||mode==='burn'){
    u.biting=0;u.bite=0
  }
  pose(g,u,mode,n)
}
export function release(g,u,seconds){
  const h=u.haze,feed=h.mode==='burst'
  h.mode='walk';h.left=0;h.wait=frames(seconds)
  h.armed=false;h.reach=0
  h.corrections=0
  if(u.air){u.air=false;u.altitude=0;delete u.dropping}
  delete h.targets;delete h.preset
  if(feed&&hazeRank(u)<4)pose(g,u,'reload',frames(1.52))
  else if(u.action!=='atk'||!u.biting)pose(g,u,'walk',1)
}
export function cover(g,u,n){
  if(sweeping(u))return
  const h=u.haze
  delete h.targets;delete h.preset
  h.armed=false;h.reach=0;h.corrections=0
  command(g,u,'down',h.mode==='down'?Math.max(h.left,n):n)
}
export const contact=(g,u)=>prey(g,u,.46,.28,v=>v.ladder&&!CARDS[u.key].heavy)
// orders.front 仅容许占格植物。地雷、地刺、花盆低于枪口，不挡枪或火。
// 射线在出手帧重查，不缓存靠近时的目标或行。普通啃咬、爆炸另走各自检测。
export function front(g,y,right,left=0){
  let aim=null
  for(const v of g.units){
    if(v.type!=='p'||v.y!==y||v.x>right||v.x<left||!attackable(g,v)||v.travel>g.tick)continue
    const src=CARDS[v.key].src
    if(src===5||src===22||src===34)continue
    if(!aim||v.x>aim.x)aim=v
  }
  return aim
}
export const target=(g,u)=>front(g,u.y,u.x+15/80)
export const line=(g,y)=>front(g,y,Infinity,2)?.x??-1
// orders._hit 使用普通射击，冰封中的植物不会被这种攻击击伤。
// 原生火焰接触冰壳会销毁冰壳，这一击不再传给本体。
export function hit(g,v,n,owner){
  if(v&&!v.iceShell)wound(g,v,n,'z','direct',owner)
}
export function burn(g,v,n,owner){
  if(v.iceShell>0)crackIce(g,v,v.iceShell)
  else wound(g,v,n,'z','fire',owner)
}
