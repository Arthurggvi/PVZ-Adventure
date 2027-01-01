// Timings and target exclusions: Touch UpdateIcebergLettuce,
// IceAZombie, FindTargetZombie, UpdateEndurian and DoRowAreaDamage.
import {CARDS,TICK_RATE as HZ} from './cards.js'
import {attackable,byId,canFreeze,emit,freeze,job,pose,vanish,wound} from './field.js'
import {coversLane} from './lanes.js'
import {contactDepth,contactLeft} from './mowers.js'
import {inFlight} from './spring.js'
import {touchClips} from './touch-clips.js'
import {burstLettuce} from './path-plants-ice.js'

function grounded(g,v){
  return v.type==='z'&&v.side==='z'&&!v.air&&!v.hover&&!v.aboard&&!v.stone&&v.key!=='grave'&&v.key!=='barrier'&&
    (!CARDS[v.key].fixed||v.commander)&&!v.rising&&!(v.emerging>g.tick||v.travel>g.tick||v.climbing>g.tick)&&
    (!v.dropping||v.key==='bungee'&&g.tick>=v.born+36)&&!inFlight(v)&&attackable(g,v)
}
export function iceEligible(g,v){
  return grounded(g,v)&&canFreeze(v)&&!v.jump&&!v.bomb&&!(v.landingUntil>g.tick||v.downUntil>g.tick)&&
    !((v.key==='pole'||v.key==='neonpole')&&!v.spent&&!v.lost)
}
export function startIce(g,u){
  if(u.lockOn||u.iceShell>0||u.hp<=0)return
  if(u.level&&!u.echo)return burstLettuce(g,u,iceEligible)
  const left=40+u.x*80
  let victim,score=Infinity
  for(const v of g.units){
    if(!coversLane(v,u.y)||v.stun>g.tick||v.laneShift?.until>g.tick||v.dropping&&u.x!==v.x)continue
    if(v.key==='icecar'?!grounded(g,v):!iceEligible(g,v))continue
    if(contactDepth(v,left,left+80)<0)continue
    const n=contactLeft(v)-(v.key==='explorer'?10000:0)
    if(n<score){victim=v;score=n}
  }
  if(!victim)return
  const dt=HZ/2
  u.lockOn=victim.uid
  u.inv=Math.max(u.inv||0,g.tick+dt+1)
  pose(g,u,'explode',dt)
  emit(g,'iceberg',u.x,u.y,{key:u.key,uid:u.uid,aim:victim.uid})
  job(g,'iceberg',dt,{uid:u.uid,aim:victim.uid})
}
export function finishIce(g,a){
  const u=byId(g,a.uid)
  if(!u||u.lockOn!==a.aim)return
  // Keep the original UID even if another zombie is now closer.
  const v=byId(g,a.aim)
  if(v&&iceEligible(g,v))freeze(g,v,10*HZ)
  vanish(g,u)
}

const start=Math.ceil(touchClips.endurian.start*HZ),stop=Math.ceil(touchClips.endurian.stop*HZ)
export function retract(g,u){
  if(!u.spines)return
  delete u.spines
  u.cd=g.tick
  pose(g,u,'stop',stop)
}
// 反击只认接触带；三转向前延伸的一格只作用于定时刺击。
export function thornContact(g,u,v,reach=0){
  if(!coversLane(v,u.y)||!grounded(g,v))return -1
  const left=40+80*u.x+(u.shell>0?0:10)
  return contactDepth(v,left,left+60+reach*80)+(v.key==='ladder'?20:0)
}
export function endurian(g,u){
  if(u.ladder){retract(g,u);return}
  const level=u.echo?0:u.level||0
  let primary,best=Infinity,targets
  const strike=u.spines&&g.tick>=u.cd
  for(const v of g.units){
    const gap=thornContact(g,u,v,level>=3?1:0)
    if(gap<0)continue
    if(!strike){primary=v;break}
    const x=contactLeft(v)
    if(x<best){best=x;primary=v}
    if(gap>0||level)(targets??=[]).push(v)
  }
  if(!primary){retract(g,u);return}
  if(!u.spines){
    u.spines=true
    pose(g,u,'start',start)
    u.cd=g.tick+start
  }else if(strike){
    u.cd=g.tick+(level>=3?HZ/4:HZ)
    if(!level||u.action!=='atk'||g.tick>=u.end)pose(g,u,'atk',HZ)
    for(const v of targets||[])wound(g,v,level||v===primary?15:5,'p','direct',u)
    if(targets)emit(g,'thorn',u.x,u.y,{uid:u.uid,key:u.key})
  }
}
