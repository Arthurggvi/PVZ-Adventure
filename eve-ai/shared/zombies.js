import { CARDS, COLS, ROWS, TICK_RATE as Hz } from './cards.js'
import { attackable, cap, defeat, emit, byId, popBalloon, pose, summoned, vanish, wound } from './field.js'
import { swallowBean,settleBean } from './sun-bean.js'
import { drop } from './drops.js'
import { STRIDE } from './zombie-cards.js'
import { roll } from './zombie-placement.js'
import { direction, giant, movable, prey, push, skill, wind } from './zombie-skills.js'
import { hazeTurn } from './haze.js'
import { loomTurn } from './loom.js'
import { bounce } from './vault.js'
import { hasSpring } from './spring.js'
import { actionRate, CITY_RAISE, endBite } from './zombie-clock.js'
import { biteProtected, stepOnMine } from './plant-effects.js'
import { endurianRetort } from './path-plants.js'
import { bitePace, burnCell, finishThrust, splitOff, thrustStep, trailMist } from './path-assault.js'
import { feedIce, pushTrain } from './path-assault-ice.js'
import { refreshBalloon, startSpears } from './path-city.js'
export { trick } from './zombie-skills.js'
export { zombieFieldTick } from './zombie-clock.js'

import { ruleOf, bodyMax, deathHP } from './promotions.js'
import { tierSpeed, tierBlast, biteAmount } from './promotion-zombie.js'
function speed(u){
  const k=u.key,d=CARDS[k]
  if(k==='neonpole'&&u.level>=2&&!u.silenceEnd&&!u.echo)return d.speed
  if(k==='pole'||k==='neonpole')return u.spent?STRIDE.poleSpent:d.speed
  if((k==='pogo'||k==='coaster')&&u.spent||k==='ladder'&&u.lost)return STRIDE.basic
  if(k==='allstar'&&!u.charge)return .16
  if(k==='paper'&&u.lost)return d.speed*2
  if(k==='neonpaper'&&u.lost)return d.speed*2*2.6
  if(k==='mushroom')return .25*(.5+Math.min(1,u.hp/bodyMax(u))*1.5)
  if(k==='icecar')return d.speed*(.4+.6*cap((u.x-(COLS-1)/2)/(COLS/2),0,1))
  if(k==='fusion')return u.level&&!u.silenceEnd&&!u.echo?d.speed:u.crushes>=3?0:d.speed/2**(u.crushes||0)
  if(k==='digger'&&!u.burrow)return STRIDE.miner
  if(d.air&&!u.air)return STRIDE.grounded
  if(k==='mainspring'&&u.sprint>0&&!u.level)return STRIDE.ladder
  return d.speed
}
function stride(g,u,rate,pace=speed(u)){
  const start=u.x
  u.x+=direction(u)*pace*rate*tierSpeed(g,u)/Hz
  if(u.key==='mushroom'&&u.level>=3)trailMist(g,u,start)
  if((u.side==='p'||u.reverse||u.retreat)&&u.x>COLS+.3){
    if(u.hypnoBlast)tierBlast(g,u,1000,COLS-1)
    vanish(g,u)
  }
}
function fly(g,u,rate){
  if(u.gliderKick){
    delete u.gliderKick
    u.x+=direction(u)
    return
  }
  if(u.key==='balloon'){
    const v=prey(g,u,.46,.32)
    if(v?.key==='tall'){popBalloon(g,u);return}
    if(v){
      if(u.altitude<50){
        u.altitude=Math.min(50,u.altitude+5)
        return
      }
      u.coast=g.tick+10
    }else if(!(u.coast>g.tick))u.altitude=Math.max(0,u.altitude-5)
  }
  stride(g,u,rate)
}
function jump(g,u,tx,duration,extra={}){
  u.jump={start:g.tick,end:g.tick+duration,ax:u.x,tx,...extra}
  pose(g,u,'jump',duration)
  emit(g,'jump',u.x,u.y,{key:u.key,uid:u.uid,tx,duration})
}
function leap(g,u,v){
  const stop=v.key==='tall'&&!v.ladder
  const distance=ruleOf(u)?.jump_distance_cells
  const dest=distance?u.x+direction(u)*distance:v.x-.55
  if(distance)for(const p of g.units)if(p.side!==u.side&&p.key==='tall'&&p.hp>0&&p.y===u.y&&!p.ladder&&p.x>dest&&p.x<=u.x){
    jump(g,u,p.x+.38,58,{aim:p.uid,stop:true});return
  }
  const urban=u.key==='neonpole'&&u.level&&!u.silenceEnd&&!u.echo
  jump(g,u,stop?u.x-.09:dest,urban&&u.level>=2?24:58,{aim:v.uid,stop})
  if(urban&&!stop)startSpears(g,u,dest)
}
function landing(g,u,rate){
  const j=u.jump
  const dur=j.end-j.start
  j.elapsed=j.launch?g.tick-j.start:(j.elapsed||0)+(j.glide?1:rate)
  const f=cap(j.elapsed/dur,0,1)
  if(j.stop&&j.aim&&!byId(g,j.aim)&&f<.57){j.stop=false;j.tx=j.ax-1.28}
  u.x=j.ax+(j.tx-j.ax)*f
  if(f<1)return
  delete u.jump
  if(j.glide){refreshBalloon(g,u);return}
  if(j.rebound)return
  if(j.launch||j.ski){
    if(j.ski&&u.level>=2&&!u.silenceEnd&&!u.echo){
      if(u.level===4)u.skiDash=1
      pose(g,u,'idle',0)
      return
    }
    if(j.launch)emit(g,'spill',u.x,u.y,{key:u.key,uid:u.uid,landed:true})
    const n=j.ski?6:18
    u.hold=g.tick+n
    pose(g,u,j.ski?'sway':'dizzy',n)
    return
  }
  if(u.key==='neonpole'&&!u.echo&&!j.stop&&u.side==='z')summoned(g,'barrier',u.x+.85,u.y)
  if(u.key==='pole')u.vaults=(u.vaults||0)+1
  if(u.key==='neonpole'&&u.level&&!u.silenceEnd&&!u.echo)u.vaults=(u.vaults||0)+1
  if(j.stop||u.key==='pole'&&u.vaults>=(ruleOf(u)?.jumps||1)||u.key==='neonpole'&&
     !(u.level>=3&&!u.silenceEnd&&!u.echo&&u.vaults<2))u.spent=true
  if(j.stop){pose(g,u,'bonk',6);u.hold=g.tick+6}
}
function sideStep(g,u,fromCity=false){
  const y=u.y
  const d=y===0?1:y===ROWS-1?-1:roll(g,2)?1:-1
  u.y+=d
  if(fromCity){
    // 1.3 try_shift_to_lane 立即重挂到目标行，0.42 秒内保留脚步，关闭啃食。
    u.laneShift={from:y,at:g.tick,until:g.tick+Math.ceil(.42*Hz)}
    endBite(g,u)
  }
  emit(g,'switch',u.x,u.y,{ay:y,key:u.key,uid:u.uid})
}
// Original garlic profiles: clip frames, rate and first jaw closure.
// 5 source steps of .01 s fit exactly in a server tick.
const garlicCue={1:16,2:16,3:16,4:54,5:16,6:28,7:16,8:14,9:14,10:13,14:39,16:40,
  17:18,18:24,19:16,20:21,22:28,25:45,1001:39}
const faceTypes=new Set([1,2,3,4,5,6,7,9])
function garlic(g,u,v,rate){
  const id=CARDS[u.key].zid,classic=!!garlicCue[id],face=faceTypes.has(id)
  const before=u.garlic||0,after=before+5*rate
  const count=Math.ceil(after/4)-Math.ceil(before/4)
  u.garlic=after
  if(count>0)wound(g,v,biteAmount(g,u,v,4*count*((u.key==='paper'||u.key==='neonpaper')&&u.lost?2:1)),u.side,'direct',u)
  if(v.hp<=0||after<(garlicCue[id]||1)+1)return
  u.garlic=0
  u.shiftAt=g.tick+(face?34:classic?4:10)
  u.yuckEnd=g.tick+(face?54:classic?24:30)
  pose(g,u,'yuck',u.shiftAt-g.tick)
}
function chew(g,u,v,rate){
  const t=g.tick,k=u.key
  if(giant(k)){
    if(k==='atlas')emit(g,'lift',u.x,u.y,{key:k,uid:u.uid})
    const speed=ruleOf(u)?.smash_anim_speed||1
    wind(g,u,'smash',Math.ceil(53/speed),'smash',Math.ceil(35/speed),{aim:v.uid,x:Math.round(v.x)})
    return
  }
  if(k==='explorer'&&u.charge&&v.type==='p'&&u.side==='z'){
    if(u.level&&!u.echo&&!u.silenceEnd){
      const second=u.level===4&&prey(g,u,2,.28,q=>q===v||q.type!=='p'||q.ladder||q.x>=v.x||v.x-q.x>1)
      burnCell(g,u,v)
      if(second&&second.hp>0)burnCell(g,u,second)
      if(u.level>=3&&u.hp>0)stride(g,u,rate)
      return
    }
    wound(g,v,100000,u.side,'blast',u)
    emit(g,'burn',v.x,v.y,{key:k})
    return
  }
  if(k==='allstar'&&u.charge){
    u.charge=0
    wind(g,u,'tackle',26,'tackle',4,{aim:v.uid})
    return
  }
  const pace=bitePace(g,u)
  if(u.biting!==v.uid||u.action!=='atk'){
    u.biting=v.uid;u.bite=0;u.garlic=0
    if(u.bitePause!==undefined)delete u.bitePause
    pose(g,u,'atk',12)
  }else{
    u.end=t+12
    // shiftTimers 已扣除个人时间差。只累加啃咬额外推进的原片帧，光环退去时不倒播。
    if(pace!==1)u.bitePause=(u.bitePause||0)-rate*(pace-1)
  }
  rate*=pace
  if(v.key==='garlic'&&!v.shell&&!CARDS[k].heavy&&!v.iceShell){
    garlic(g,u,v,rate)
    if(v.hp<=0||u.action!=='atk')endBite(g,u)
    return
  }
  // component_attack_zombie_norm.gd measures a bite every 8 physics frames
  // at 60 Hz. A fractional remainder is carried through speed changes.
  // UrbanRush 在原工程提高每口伤害，不改变八帧的基础间隔。
  u.bite+=3*rate
  while(u.bite>=8&&v.hp>0){
    u.bite-=8
    if(biteProtected(g,v))continue
    if(v.key==='sunbean'&&!v.shell&&!v.iceShell&&!(v.inv>t||v.chariotUntil>t)){
      swallowBean(u,g,v)
      vanish(g,v)
      emit(g,'gulp',u.x,u.y,{key:v.key,uid:u.uid})
      endBite(g,u)
      return
    }
    if(v.key==='hypno'&&!v.shell&&!v.asleep&&!v.iceShell){
      if(v.level)defeat(g,v,u.side,'direct',u)
      else vanish(g,v)
      if(!CARDS[k].heavy&&u.side!=='p'){
        if(v.level===4)u.hypnoBlast=true
        if(u.beanLeft)settleBean(g,u)
        u.side='p';u.turned=t;u.charge=0;u.reverse=false;u.retreat=false
        emit(g,'charm',u.x,u.y,{key:k,uid:u.uid})
      }
      endBite(g,u)
      return
    }
    const dps=CARDS[k].haze?149:k==='allstar'?150:k==='paper'&&u.lost?200:k==='neonpaper'&&u.lost?(u.rushAt<=t?520:200):100
    const before=v.hp
    wound(g,v,biteAmount(g,u,v,Math.trunc(dps*8/60)),u.side,'direct',u)
    if(v.key==='endurian'&&v.level&&v.hp<before){
      endurianRetort(g,v,u)
      if(u.hp<=0)return
    }
    if(!(u.munch>t)){
      emit(g,'munch',v.x,v.y,{key:u.key,uid:u.uid})
      u.munch=t+10
    }
  }
  if(v.hp<=0)endBite(g,u)
}
function miner(g,u,rate){
  const t=g.tick
  if(u.rising){
    if(!u.risingFront){
      u.risingFront=true
      u.visibleAt=u.hold=t+Hz
      pose(g,u,'rise',Hz)
      return true
    }
    u.rising=false;delete u.risingFront
    // The front-facing clip begins only after the body has surfaced.
    // .8125 s / .8 = 1.016 s, rounded up to a full simulation tick.
    if(ruleOf(u)?.instant_walk)return false
    u.landingUntil=u.hold=t+21
    pose(g,u,'land',21)
    return true
  }
  if(!u.burrow)return false
  stride(g,u,rate)
  if(u.x>-.40)return true
  u.x=-.40;u.burrow=false;u.reverse=true;if(!ruleOf(u)?.instant_walk)u.dizzyAt=t+20
  u.visibleAt=u.hold=t+20;pose(g,u,'rise',20)
  emit(g,'rise',u.x,u.y,{key:u.key})
  return true
}
function iceTrain(g,u){
  if(u.level>=2&&!u.echo&&!u.silenceEnd&&u.side==='z'){
    if(u.level>=3)feedIce(g,u)
    if(u.level===4)return true
    return pushTrain(g,u)
  }
  if(u.hp<=445*bodyMax(u)/CARDS.caveman.body||u.side!=='z')return false
  let x=u.x
  const train=[]
  for(let i=0;i<3;i++){
    let best=null
    for(const v of g.units){
      if(!v.stone||v.y!==u.y||v.slide||v.x>=x||x-v.x>1.06||v.hp<=0||v.born>g.tick)continue
      if(!best||v.x>best.x)best=v
    }
    if(!best)break
    x=best.x;train.push(best)
  }
  if(!train.length||u.nextPush>g.tick)return false
  u.push=train[0].uid
  u.nextPush=g.tick+28
  u.hold=g.tick+28;pose(g,u,'push',28)
  for(const v of train)v.slide={start:g.tick+14,end:g.tick+28,ax:v.x,owner:u.uid}
  return true
}
function block(g,u){
  const s=u.slide
  if(!s||g.tick<s.start)return
  if(g.tick===s.start&&!s.free){
    const owner=byId(g,s.owner)
    if(!owner||!s.cells&&owner.hp<=445*bodyMax(owner)/CARDS.caveman.body||owner.disarmUntil>g.tick||owner.side!=='z'||owner.warpUntil>g.tick||owner.stun>g.tick){
      delete u.slide;return
    }
  }
  const f=cap((g.tick-s.start)/(s.end-s.start),0,1)
  u.x=s.ax-f*(s.cells||1)
  for(const v of g.units){
    if(v.type!=='p'||v.hp<=0||v.y!==u.y||Math.abs(v.x-u.x)>.49||v.iceShell>0)continue
    wound(g,v,100000,'z','crush',u)
    emit(g,'crush',v.x,v.y,{key:u.key})
  }
  if(f>=1){
    if(s.auto){s.start=g.tick;s.end=g.tick+14;s.ax=u.x}
    else delete u.slide
  }
}
function ski(g,u,rate){
  let obstacle
  for(const v of g.units){
    if(v.y!==u.y||!(v.stone||v.type==='p'&&v.iceShell>0)||!attackable(g,v)||v.x>u.x||u.x-v.x>1)continue
    if(!obstacle||obstacle.x<v.x)obstacle=v
  }
  const level=!u.silenceEnd&&!u.echo?u.level:0
  if(!obstacle&&level&&!(u.skiDash>0)&&(u.skiUsed||0)<(level>=3?2:1)){
    obstacle=prey(g,u,.46,.28,v=>v.type!=='p'||v.ladder||v.key==='iceberg'&&!v.shell&&!v.iceShell)
    if(obstacle)u.skiUsed=(u.skiUsed||0)+1
  }
  if(!obstacle)return false
  if(u.x-obstacle.x>.72){stride(g,u,rate,1/1.5);return true}
  jump(g,u,u.x-2,level>=2?18:44,{ski:true})
  return true
}
function sled(g,u,rate){
  const t=g.tick
  for(const a of g.zones)if(a.kind==='ice'&&a.y===u.y&&a.end>t)a.end=Math.max(a.end,t+100)
  if(u.armor>0&&!g.zones.some(a=>a.kind==='ice'&&a.y===u.y&&a.end>t&&u.x-.425>=a.x-.5)){
    const factor=ruleOf(u)?.degrade_time_scale??1
    const n=factor?Math.min(30/factor,u.armor):0
    u.armor-=n;u.hp-=n
  }
  if(u.armor>0){
    if(ruleOf(u)?.crush&&!(u.disarmUntil>t)){
      const v=prey(g,u,.46,.28,null,true)
      if(v)wound(g,v,100000,u.side,'crush',u)
    }
    if(t>=u.born+100&&u.action!=='board')pose(g,u,'board',23)
    stride(g,u,rate)
    return
  }
  const hp=u.hp
  vanish(g,u)
  if(u.echo)return
  for(let i=0;i<4;i++){
    const mate=summoned(g,'sledmate',u.x+i*.5,u.y,0,u.level)
    if(!mate)break
    if(u.reinforced)mate.reinforced=true
    if(u.level&&!u.silenceEnd)mate.sledBoost=ruleOf(u)?.speed
    if(i===0){
      mate.hp=Math.min(hp,bodyMax(mate))
      if(mate.hp<=deathHP(mate)){defeat(g,mate);continue}
    }
    mate.hold=t+30;mate.visibleAt=t+30
    pose(g,mate,'crash',30)
  }
  emit(g,'crash',u.x,u.y,{key:u.key})
}
function fuse(g,u,v,rate){
  const level=!u.echo&&!u.silenceEnd?u.level:0
  if(!level&&u.crushes>=3)return
  if(!v){stride(g,u,rate);return}
  if(level>=2&&u.crushReady>g.tick)return
  u.crushes=(u.crushes||0)+1
  wound(g,v,1000,u.side,'crush',u)
  emit(g,'crush',v.x,v.y,{key:u.key,uid:u.uid})
  if(level===4)for(let i=0,n=g.units.length;i<n;i++){
    const other=g.units[i]
    if(other.side===u.side||Math.abs(other.y-u.y)!==1||Math.round(other.x)!==Math.round(v.x)||!attackable(g,other))continue
    wound(g,other,1000,u.side,'crush',u)
    emit(g,'crush',other.x,other.y,{key:u.key,uid:u.uid})
  }
  if(level>=3&&u.side==='z')splitOff(g,u)
  if(v.hp>0){
    if(level>=2)u.crushReady=g.tick+16
    else jump(g,u,Math.min(COLS-.06,u.x+2),13,{rebound:true})
  }
}
function rush(g,u){
  if(!u.rushAt||u.rushAt>g.tick||u.biting)return
  for(const v of g.units){
    if(v===u||v.hp<=0||v.side!==u.side||v.y!==u.y||v.born>g.tick)continue
    const dir=direction(u),gap=(v.x-u.x)*dir
    const shoved=u.shoved??={}
    if(gap<0||gap>.55){delete shoved[v.uid];continue}
    if(!shoved[v.uid]&&push(g,v,dir,4))shoved[v.uid]=true
  }
}
function enterStage(g,u,rate){
  if(!u.entrance||u.echo||u.side!=='z'||u.call<=g.tick)return false
  if(u.call-g.tick>12&&prey(g,u,.46))u.call=g.tick+12
  if(u.call-g.tick>12)stride(g,u,rate,STRIDE.moonwalk)
  else if(u.action!=='point')pose(g,u,'point',12)
  return true
}
function cityStep(g,u,rate){
  const clock=u.cityBeat
  if(clock==null||u.echo)return true
  if(clock<CITY_RAISE){
    const end=Math.min(CITY_RAISE,(Math.floor(clock/.84)+1)*.84)
    if(u.action!=='armraise'||u.end<=g.tick)
      pose(g,u,'armraise',Math.max(1,Math.ceil((end-clock)*Hz/(1.3*Math.max(.01,rate))-1e-6)))
    return false
  }
  if(u.action==='armraise')u.end=g.tick
  return true
}
function canDanceStep(g,u){
  if(u.echo)return true
  const group=u.boss||u.uid
  const leader=u.key==='dancer'?u:byId(g,u.boss)
  const present=leader&&leader.side===u.side
  // JacksonManager uses four arm raises, then two walk clips. A bite or stun
  // anywhere in the classic cross stops the formation, but not its attacks.
  // After a leader dies, the surviving dancers retain their shared beat.
  if(present&&leader.hold>g.tick)return false
  if(present)u.call=leader.call
  const phase=(((u.call??u.born)-g.tick)%103+103)%103
  if(phase>51){
    if(u.action!=='armraise'||u.end<=g.tick)pose(g,u,'armraise',13)
    return false
  }
  for(const v of g.units){
    if((v.boss||v.uid)!==group||v.side!==u.side||v.hp<=0||v.born>g.tick)continue
    if(v.stun>g.tick||v.travel>g.tick||v.hold>g.tick||prey(g,v,.46))return false
  }
  return true
}
function control(g,u){
  const t=g.tick
  if(u.downUntil){
    if(t<u.downUntil)return true
    u.hp=bodyMax(u);delete u.downUntil
    emit(g,'rise',u.x,u.y,{key:u.key,uid:u.uid})
  }
  if(u.shift){
    endBite(g,u)
    const s=u.shift,f=cap((t-s.start)/(s.end-s.start),0,1)
    u.x=s.ax+(s.tx-s.ax)*f
    if(f>=1){
      delete u.shift
      if(s.windExit&&(u.air||CARDS[u.key].hover)){if(s.solar)for(const v of g.units)if(v.key==='sun'&&v.hp>0&&!v.echo)drop(g,'p',25,v.x,v.y,v.uid);vanish(g,u)}
    }
    return true
  }
  if(u.laneShift&&t>=u.laneShift.until)delete u.laneShift
  if(u.danceAt<=t){
    u.danceAt=t+40
    if(movable(u)&&!u.reverse&&!u.retreat&&!u.shiftAt&&!(u.yuckEnd>t)&&!u.laneShift)sideStep(g,u,true)
  }
  if(u.shiftAt){
    if(u.shiftAt>t)return true
    delete u.shiftAt
    sideStep(g,u)
  }
  return false
}
export function zombieTurn(g,u){
  const k=u.key,t=g.tick,d=CARDS[k],rate=actionRate(g,u)
  if(u.jump?.imp||control(g,u))return
  const silenced=u.disarmUntil>t
  if(u.fearUntil>t&&!u.jump&&!u.stone&&!u.dropping&&!d.fixed&&!u.burrow&&k!=='loom'){
    endBite(g,u);u.x=Math.min(COLS-.06,u.x+speed(u)*rate/Hz);return
  }
  if(d.haze&&!silenced&&hazeTurn(g,u,rate*tierSpeed(g,u)))return
  if(k==='loom'){loomTurn(g,u,rate*tierSpeed(g,u));return}
  if(hasSpring(u)){bounce(g,u,direction(u),rate*tierSpeed(g,u));return}
  if(u.jump){landing(g,u,rate);return}
  if(u.stone){block(g,u);return}
  if(k==='digger'){
    if(miner(g,u,rate))return
    if(u.dizzyAt){
      delete u.dizzyAt
      pose(g,u,'dizzy',100);u.hold=t+100
      return
    }
  }
  if(u.air){fly(g,u,rate);return}
  if(k==='yeti'&&!u.retreat&&u.runAt<=t){
    u.runAt=t+Math.round(1.65/.7*Hz)
    // 保持原走路周期。进入中央 E 列前不判逃跑，也不消耗对局随机数。
    if(Math.round(u.x)<=Math.floor(COLS/2)&&roll(g,10)===0){
      // 020 judge_is_run 翻转根朝向时丢失前方目标，不能带着旧的啃咬循环退场。
      endBite(g,u)
      u.retreat=true
    }
  }
  // 逃跑只改变 direction。和出土的矿工一样，朝右索敌、啃食、再继续走。
  if(u.yuckEnd>t){stride(g,u,rate);return}
  if(k==='neonpaper'&&u.rushAt>t)return
  if(k==='neonpaper'&&!silenced)rush(g,u)
  if(k==='caveman'&&silenced&&u.level===4&&!u.echo&&!u.silenceEnd&&u.side==='z')return
  if(k==='caveman'&&!silenced&&iceTrain(g,u))return
  if(k==='bobsled'){sled(g,u,rate);return}
  if(k==='ski'&&ski(g,u,rate))return
  if(enterStage(g,u,rate))return
  if(silenced){
    endBite(g,u)
    if(u.dropping||d.fixed||u.embedded||u.bomb)return
  }else if(skill(g,u))return
  const canJump=d.leap&&!u.spent&&!u.lost
  const dismounted=k==='pogo'||k==='coaster'
  // 悬停者和不能被生菜冻住的冰原步兵绕过裸生菜。只过滤普通啃咬，保留猎人投冰和临时免冻者的动作。
  const passLettuce=u.hover||k==='hunter'||k==='ski'||k==='caveman'
  const torch=k==='explorer'&&u.charge&&u.level>=2&&!u.silenceEnd&&!u.echo&&u.side==='z'
  const reach=torch?(u.level===4?2:1):canJump?.74:giant(k)?.7:dismounted?58/80:.46
  // 三倍钟声可让一次推进跨过整格。复用啃咬的过滤器，在扫过的线段上截住第一个合法目标。
  const thrust=u.thrust?thrustStep(u)*Math.min(u.thrust,rate):0
  const v=prey(g,u,Math.max(reach,thrust),dismounted?32/80:.28,
    v=>v.ladder&&!d.heavy||passLettuce&&v.key==='iceberg'&&!v.asleep&&!v.shell&&!v.iceShell||
      u.hover&&v.key==='mine'&&(v.armed||v.rising||t>=v.cd)||
      dismounted&&(v.iceShell>0||v.key==='mine'&&u.x-v.x>38/80),giant(k))
  if(v&&thrust>reach&&(v.x-u.x)*direction(u)>reach)u.x=v.x-direction(u)*reach
  if(silenced&&v){if(v.key==='mine')stepOnMine(g,v,u);return}
  if(k==='parcel'&&u.level&&!u.echo&&!u.silenceEnd&&u.side==='z'&&u.center!=null&&!u.lost&&Math.round(u.x)>u.center){
    if(v?.key==='mine'&&stepOnMine(g,v,u))return
    endBite(g,u);stride(g,u,rate);return
  }
  if(u.thrust){
    if(v||u.thrust<=0)finishThrust(g,u)
    else{
      const step=Math.min(u.thrust,rate)
      u.x+=direction(u)*thrust
      u.thrust-=step
      if(u.thrust<=1e-8)finishThrust(g,u)
      return
    }
  }
  if(k==='fusion'){fuse(g,u,v,rate);return}
  if(!v||u.laneShift?.until>t){
    endBite(g,u)
    if((k==='neondancer'||k==='neonbackup')&&!cityStep(g,u,rate))return
    if((k==='dancer'||k==='backup')&&!canDanceStep(g,u))return
    if(u.skiDash>0){
      const step=Math.min(u.skiDash,rate/9)
      u.x+=direction(u)*step;u.skiDash-=step
      if(u.skiDash<1e-8)delete u.skiDash
      return
    }
    stride(g,u,rate)
    return
  }
  if(v.key==='mine'&&stepOnMine(g,v,u))return
  if(k==='icecar'||k==='catapult'){
    wound(g,v,100000,u.side,'crush',u)
    stride(g,u,rate)
  }else if(canJump&&v.type==='p')leap(g,u,v)
  else if(k==='ladder'&&!u.lost&&(ruleOf(u)?.all_plants||v.key==='nut'||v.key==='guardnut'||v.key==='endurian'||v.key==='tall'||v.key==='pumpkin'||v.shell>0)){
    wind(g,u,'placeladder',14,'ladder',13,{aim:v.uid})
  }else chew(g,u,v,rate)
}
