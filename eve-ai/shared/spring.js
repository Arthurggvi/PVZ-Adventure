// 1.3 Zombie019Pogo + carnival/coaster。动作钟按 20 Hz 储存，允许半步以免减速丢帧。
export const hasSpring=u=>(u.key==='pogo'||u.key==='coaster')&&!u.lost&&!u.spent
export const inFlight=u=>!!u.jump&&(!u.jump.vault||u.key==='coaster'&&u.jump.elapsed>1.44)
export const tempo=u=>u.key==='coaster'?1+.25*(u.chain||0):1
export function cancelBounce(u){
  if(!u.bounce&&!u.jump?.vault)return
  delete u.bounce
  if(u.jump?.vault)delete u.jump
  if(u.key!=='coaster'||!u.level||u.level<3||u.echo||u.silenceEnd)u.chain=0
  u.grace=0
  u.end=0
}
export function springHeight(u){
  const b=u.bounce
  if(!b)return 8
  const coaster=u.key==='coaster',flight=b.kind==='jump'
  if(coaster&&!flight)return 8
  const f=Math.min(1,b.elapsed/16)
  return 8+(coaster?107:flight?72:b.kind==='windup'?40:32)*4*f*(1-f)
}
export function loseSpring(g,u){
  const height=springHeight(u)
  cancelBounce(u)
  u.spent=true
  u.lost=true
  // 道具飞离后本体每秒下降 200 像素，步行树也须完成 0.2 秒切换。
  u.fall={height,at:g.tick}
  u.hold=Math.max(u.hold||0,g.tick+Math.max(4,Math.ceil(height/10)))
  u.action='idle';u.at=g.tick;u.end=u.hold
}
export function guardedMine(u){
  return hasSpring(u)||(u.key==='pole'||u.key==='neonpole')&&!u.spent&&!u.lost
}
