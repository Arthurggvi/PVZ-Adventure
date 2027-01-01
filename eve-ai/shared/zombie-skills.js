import { CARDS, COLS, ROWS, FRONT, TICK_RATE as Hz, vehicle } from './cards.js'
import { attackable, byId, cap, disarm, emit, job, pose, summoned, vanish, wound } from './field.js'
import { lob, umbrellaBlock } from './plants.js'
import { dialImpact, endBite } from './zombie-clock.js'
import { retract } from './touch-plants.js'
import { cancelBounce } from './spring.js'
import { frontThrow,circusThrow } from './imp-flight.js'
import { CANNON_FIRST_LOAD, roll, tossSpot } from './zombie-placement.js'

import { bodyMax,ruleOf,around } from './promotions.js'
import { pushAllowance } from './promotion-control.js'
import { tierBlast } from './promotion-zombie.js'
import { immune,origin } from './promotion-damage.js'
import { snowTargets } from './path-assault.js'
import { encore, flashRegion, flyerStun, vaultSpear } from './path-city.js'
import { armParcel, cannonRow, cannonVolley, parcelBurst, tossPack, weightImpact } from './path-city-throws.js'
export const giant=k=>k==='giant'||k==='neongiant'||k==='atlas'
export const direction=u=>u.side==='p'||u.reverse||u.retreat?1:-1
export const movable=v=>v.type==='z'&&v.key!=='grave'&&!CARDS[v.key].fixed&&!v.dropping&&
  !v.stone&&!v.burrow&&!v.jump&&!v.embedded&&v.key!=='fusion'&&v.key!=='loom'
export function prey(g,u,reach,back=.26,skip=null,low=false){
  let v=null,best=Infinity
  const dir=direction(u)
  for(const q of g.units){
    if(q.side===u.side||q.y!==u.y||!attackable(g,q))continue
    if(!low&&(q.key==='spike'||q.key==='rock'))continue
    if(q.key==='iceberg'&&!q.shell&&(vehicle(u)||u.key==='explorer'&&u.charge))continue
    // 1.3 蛰伏保留碾压接触，巨人的主动索敌同样看不见该株。
    if(q.key==='star'&&q.level&&!vehicle(u)&&u.key!=='fusion')continue
    if(skip&&skip(q))continue
    const delta=(q.x-u.x)*dir
    if(delta>reach||delta< -back)continue
    if(delta<best){best=delta;v=q}
  }
  return v
}
export function wind(g,u,poseId,duration,kind,release,data={}){
  if(u.biting)endBite(g,u)
  pose(g,u,poseId,duration)
  u.hold=g.tick+duration
  job(g,kind,release,{uid:u.uid,zombie:true,...data})
}
export function push(g,u,dx,ticks,arc=false){
  if(!movable(u)||u.travel>g.tick||u.stun>g.tick||u.shift)return false
  dx=pushAllowance(u,dx)
  if(!dx)return false
  if(u.biting)endBite(g,u)
  cancelBounce(u)
  u.shift={start:g.tick,end:g.tick+ticks,ax:u.x,tx:cap(u.x+dx,-.51,COLS-.06),arc}
  return true
}
function nearestRear(g,u){
  let rear=null
  for(const v of g.units)if(v.side!==u.side&&v.y===u.y&&attackable(g,v)&&v.x<u.x&&
    (!rear||v.x<rear.x))rear=v
  return rear
}
function inFrame(g,v,x,y){
  if(v.type!=='p'||v.y!==y||v.x>x||v.x<x-2||v.asleep||v.travel>g.tick||!attackable(g,v))return false
  const d=CARDS[v.key]
  return !d.quick&&!d.producer&&!d.wall&&(d.period||v.key==='bite'||v.key==='magnet')
}
function flash(g,x,y){
  // The shutter silences attacks. Economy, mushrooms asleep in daylight and
  // effects which already left their owner are independent of that gate.
  for(const v of g.units)if(inFrame(g,v,x,y)&&!immune(g,v))v.dazzle=g.tick+40
  emit(g,'flash',x-1,y,{key:'paparazzo'})
}
function inBoxRange(u,v){
  const dx=Math.max(0,Math.abs(v.x-u.x)*80-30),dy=Math.max(0,Math.abs(v.y-u.y)*100-40)
  return dx*dx+dy*dy<=(v.type==='p'?90:115)**2
}
function fireworks(g,a){
  const {x,y,beat,struck}=a
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(v.side==='z'||!attackable(g,v,'all')||struck.includes(v.uid))continue
    const dx=Math.abs(Math.round(v.x)-x),dy=Math.abs(v.y-y)
    if(dx>1||dy>1||dx+dy!==beat)continue
    struck.push(v.uid)
    wound(g,v,beat?1800:9000,'z','blast',a.owner)
  }
  if(beat<2)job(g,'firework',beat?6:16,{x,y,beat:beat+1,struck,owner:a.owner})
  if(beat)emit(g,'firework',x,y,{beat})
}
function blast(g,u){
  const x=u.x,y=u.y,key=u.key
  const tier=ruleOf(u)
  if(tier?.survive_first&&!u.opened){u.opened=true;u.lost=true}
  else vanish(g,u)
  if(key==='parcel'){
    const tile=Math.round(x)
    if(tile<0||tile>=COLS)return
    fireworks(g,{x:tile,y,beat:0,struck:[],owner:origin(u)})
    emit(g,'blast',tile,y,{key})
    return
  }else{
    for(let i=0,n=g.units.length;i<n;i++){
      const v=g.units[i]
      if(v.side===u.side||!attackable(g,v,'all')||Math.abs(y-v.y)>1||!inBoxRange(u,v)||v.key==='grave')continue
      wound(g,v,tier?.blast||(v.type==='p'?100000:1800),u.side,'blast',u)
    }
  }
  emit(g,'blast',x,y,{key})
}
function fungus(g,u){
  if(u.cd>g.tick)return
  const level=!u.echo&&!u.silenceEnd&&(u.mist||u.key==='mushroom'&&u.level)
  // 边界放卡后第一轮结算在下一逻辑帧。后续周期仍从入场时刻起算。
  const start=level&&u.cd===u.born&&g.tick===u.born+1?u.born:g.tick
  u.cd=start+(level>=2?30:60)
  const width=level===4?2:1
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(v===u||!attackable(g,v,'all')||Math.abs(Math.round(v.x)-Math.round(u.x))>width||Math.abs(v.y-u.y)>1)continue
    if(v.side==='p'){wound(g,v,100,'z','under',u);continue}
    const d=CARDS[v.key]
    if(d.fixed||v.key==='grave'||v.stone||v.dropping||v.downUntil>g.tick)continue
    v.hp=Math.min(bodyMax(v)+(v.armor||0),v.hp+Math.ceil(bodyMax(level?u:v)*.05))
    if(!level&&!u.echo&&!u.weak&&!v.echo&&v.key!=='mushroom')v.spored=true
  }
  emit(g,'spores',u.x,u.y)
}
function landing(g,u){
  // 玩家指定落点不占格。对方在合手前补种时，重新抽取合法位置，优先换行拆阵。
  if(tossSpot(g,u.tx,u.ty))return {x:u.tx,y:u.ty}
  const cross=[],same=[]
  for(let y=0;y<ROWS;y++)for(let x=0;x<FRONT;x++){
    if(tossSpot(g,x,y))(y===u.y?same:cross).push({x,y})
  }
  const cells=cross.length?cross:same
  return cells.length?cells[roll(g,cells.length)]:null
}
// Bungee and flyer lock to the original plant, not a replacement on the same square.
function snatch(g,u){
  if(g.tick<u.cd)return
  const v=byId(g,u.eat)
  const flyer=u.key==='flyer'?u.uid:0
  const missed=!v||v.x!==u.x||v.y!==u.y||v.travel>g.tick
  const tier=ruleOf(u)
  if(tier?.landing_blast){
    if(!umbrellaBlock(g,u.x,u.y))tierBlast(g,u,tier.landing_blast)
    vanish(g,u);return
  }
  if(missed||umbrellaBlock(g,u.x,u.y)){
    if(flyer)emit(g,'missFlyer',u.x,u.y,{flyer,bonk:!missed})
    vanish(g,u);return
  }
  const dst=flyer&&landing(g,u)
  if(dst){
    emit(g,'fling',dst.x,dst.y,{ax:v.x,ay:v.y,key:v.key,uid:v.uid,flyer})
    v.fling={at:g.tick,ax:v.x,ay:v.y}
    v.x=dst.x;v.y=dst.y;v.travel=g.tick+16
    if(u.level&&!u.echo&&!u.silenceEnd)
      job(g,'flyerStun',16,{aim:v.uid,x:v.x,y:v.y,level:u.level})
  }else{
    wound(g,v,100000,'z','devour',u)
    if(tier?.steal_blast&&v.hp<=0)tierBlast(g,u,tier.steal_blast)
    emit(g,'snatch',u.x,u.y,{key:v.key,uid:v.uid,flyer})
  }
  vanish(g,u)
}
function dance(g,u){
  const urban=u.key==='neondancer',t=g.tick
  // 怀表与白爵士会更换实例编号，原有成员和待复生名额仍属于同一支舞团。
  const leader=urban&&u.level&&u.line||u.uid
  const group=g.units.filter(v=>v.boss===leader&&v.hp>0&&v.side===u.side)
  // 都市舞王的管理器从首个响指开始走时。出土的伴舞各自启动新管理器。
  if(urban&&u.cityBeat==null)u.cityBeat=-.09
  const tier=ruleOf(u),replace=tier?.replacement_type&&!u.called
  const level=urban&&!u.echo&&!u.silenceEnd?u.level:0
  const max=level>=3?8:4
  const interval=level>=2?(level===4?3:5)*Hz:205*(tier?.repeat_summon_interval_multiplier||1)
  u.call=t+interval
  if(level===4)for(const a of g.jobs)if(a.kind==='encore'&&a.boss===leader)group.push(a)
  if(group.length>=max&&!tier?.repeat_summon)return false
  let spawned=0
  const rows=[u.y,u.y-1,u.y+1].filter(y=>y>=0&&y<ROWS)
  if(level===4)for(let y=0;y<ROWS;y++)if(!rows.includes(y))rows.push(y)
  for(let i=urban?group.length:0;i<max;i++){
    const [dx,dy]=urban?[0,0]:[[0,-1],[0,1],[-1.25,0],[1.25,0]][i]
    if(!urban&&!tier?.repeat_summon&&group.some(v=>v.offset===i))continue
    const index=level===4&&u.called?spawned:i
    const px=urban?u.x+direction(u)*(.55+.65*Math.floor(i/rows.length)):u.x+dx
    const x=level?cap(px,0,COLS-.06):px
    const y=urban?rows[index%rows.length]:u.y+dy
    if(x<0||x>=COLS)continue
    const delay=level===4&&u.called?30+Math.floor(spawned/ROWS)*5:30
    const v=summoned(g,urban?'neonbackup':replace?'dancer':'backup',x,y,delay,replace?3:u.level)
    if(v&&u.reinforced)v.reinforced=true
    if(v&&replace){spawned++;continue}
    if(!v)continue
    pose(g,v,'rise',delay)
    if(level===4)v.encore=true
    if(!urban)v.call=t+40+interval
    else v.cityBeat=-.84
    v.boss=leader;v.offset=i;v.side=u.side;spawned++
  }
  if(!spawned)return false
  if(urban)for(const v of g.units){
    if(v.hp>0&&v.type==='z'&&movable(v)&&!v.danceAt)v.danceAt=Math.max(t,v.born)+40
  }
  u.called=true
  u.call=t+interval+(level>=2?0:40)
  pose(g,u,'armraise',40);u.hold=t+40
  emit(g,'dance',u.x,u.y,{key:u.key,uid:u.uid})
  return true
}
function throwImp(g,u){
  const plan=frontThrow(u.x,()=>roll(g,65536)/65536)
  if(plan&&launch(g,u,plan))u.thrown=(Number(u.thrown)||0)+1
}
function launch(g,u,plan,y=u.y){
  if(u.echo)return false
  const {ax,tx:x,delay}=plan
  // 抛出时即占位并继承寒冷。飞行、受击和落地使用同一个实例。
  const imp=summoned(g,'imp',ax,y,0,u.level)
  if(!imp)return false
  if(u.reinforced)imp.reinforced=true
  if(u.key==='atlas'||u.key==='punch')imp.penny=u.key
  imp.jump={...plan,start:g.tick,end:g.tick+delay,imp:true}
  if(y!==u.y)imp.jump.ay=u.y
  if(u.slow>g.tick)imp.slow=u.slow
  pose(g,imp,'thrown',delay)
  job(g,'impLand',delay,{uid:imp.uid,x,y,source:u.key,owner:origin(u)})
  emit(g,'toss',x,y,{uid:imp.uid,ax,key:u.key,delay})
  return true
}
function landImp(g,a){
  const {x,y,source}=a
  // 普通伞不拦小鬼。空中已阵亡或被送返的投手不能在落点重生。
  const imp=a.uid?byId(g,a.uid):summoned(g,'imp',x,y)
  if(!imp||a.uid&&!imp.jump?.imp)return
  delete imp.jump
  imp.x=x
  if(imp.penny)emit(g,'penny',x,y,{key:source,uid:imp.uid})
  // Zombie_imp_land is .416667 seconds at a 1.5x action clock. Once
  // grounded the imp takes hits normally but can't move or bite yet.
  if(source==='neongiant'&&a.owner?.level===4)pose(g,imp,'idle',0)
  else{
    imp.landingUntil=imp.hold=g.tick+6
    pose(g,imp,'land',6)
  }
  if(a.chill>g.tick)imp.slow=a.chill
  if(source!=='atlas')return
  if(a.owner?.level){weightImpact(g,a);return}
  for(const v of g.units){
    if(v.side!=='p'||!attackable(g,v))continue
    const dx=Math.abs(Math.round(x)-Math.round(v.x)),dy=Math.abs(v.y-y)
    if(dx<=1&&dy<=1)wound(g,v,dx||dy?420:1200,'z','blast',a.owner)
  }
  emit(g,'smash',x,y,{key:'atlas'})
}
function cannon(g,u){
  const t=g.tick,level=u.silenceEnd?0:u.level||0
  if(u.x>COLS-1){
    const f=cap(1-(u.fireAt-t-(u.level?30:CANNON_FIRST_LOAD))/27,0,1)
    u.x=(COLS-1)+((u.entryFrom??u.x)-COLS+1)*(1-f)**1.6
    if(!level||u.x>COLS-1)return
  }
  if(u.lock===undefined&&u.fireAt<=t+30){
    const occupied=[...new Set(g.units.filter(v=>v.type==='p'&&v.y===u.y&&v.hp>0&&v.x>=1&&v.x<=5).map(v=>v.x))]
    u.lock=level>=3?cannonRow(g,u.y)[0]:occupied.length&&(level||roll(g,100)<56)?occupied[roll(g,occupied.length)]:1+roll(g,5)
    pose(g,u,'aim',30)
    emit(g,'focus',u.lock,u.y,{key:u.key})
  }
  if(t<u.fireAt||u.lock===undefined)return
  const x=u.lock,plan=circusThrow(u.x,x)
  // _salvo 在尝试生成小鬼前取消瞄准并重置倒计时。满场时跳过一发。
  delete u.lock;u.fireAt=t+(level===4?3*Hz:level>=2?5*Hz:300)
  if(level>=3?!cannonVolley(g,u,launch,circusThrow):!launch(g,u,plan))return
  u.shots++
  if(level<2&&u.misfire&&u.shots>=u.misfire){
    const flight=circusThrow(u.x,x,true)
    u.jump={...flight,start:t,end:t+flight.delay,launch:true}
    disarm(g,u)
    pose(g,u,'jump',flight.delay)
  }else pose(g,u,'throw',12)
}

function hitHammer(g,a,u){
  const k=u.key,urban=k==='neongiant',hit=byId(g,a.aim)
  const valid=hit&&hit.side!==u.side&&hit.y===u.y&&Math.abs(hit.x-u.x)<1.03
  // urban_gargantuar.gd::_smash_center。铲走目标时往前砸一格，落空不吸附到边缘。
  const x=valid?Math.round(hit.x):urban?Math.round(u.x+direction(u)):a.x
  if(valid)wound(g,hit,hit.key==='rock'?50:hit.type==='p'?100000:1800,u.side,hit.type==='p'?'crush':'pierce',u)
  if(urban&&(x<0||x>=COLS))return
  const tier=ruleOf(u)
  if(tier?.smash_blast)tierBlast(g,u,tier.smash_blast,x)
  if(k==='atlas'&&u.level>=3&&!u.silenceEnd&&u.side==='z'&&!u.echo)tossPack(g,u,launch)
  if(tier?.imp_each_smash&&u.x>=3&&u.side==='z'&&!u.echo){
    const plan=frontThrow(u.x,()=>roll(g,65536)/65536)||
      {ax:u.x-.5,tx:Math.max(.5,u.x-2),height:88,arc:120,delay:15}
    launch(g,u,plan)
  }
  if(k!=='giant'){
    for(let i=0,n=g.units.length;i<n;i++){
      const v=g.units[i]
      if(v===u||!attackable(g,v))continue
      const col=Math.round(v.x),dx=Math.abs(col-x),dy=Math.abs(v.y-u.y)
      if(urban?dx>1||dy>1||col<0||col>=COLS:dx!==0||dy!==1)continue
      // AdventureZombieLaneImpact.hit_plants(flatten=true) 对植物碾压，
      // 魅惑后对僵尸穿透 1800。大力士邻行用 flatten=false，保留数值伤害。
      if(v.side!==u.side&&!(valid&&v===hit)&&(!urban||u.side==='p'||v.type==='p')){
        wound(g,v,urban&&v.type==='p'?100000:1800,u.side,v.type==='p'?'crush':'pierce',u)
      }
      // 同一目标只结算一次伤害。抛飞另计，方向以被抛者为准。
      if(urban&&v.type==='z'&&v.hp>0&&!v.air&&!vehicle(v))push(g,v,direction(v)*.5,7,true)
    }
  }
  emit(g,'smash',x,u.y,{key:k,uid:u.uid})
}
export function skill(g,u){
  const k=u.key,t=g.tick
  const level=u.echo||u.silenceEnd?0:u.level||0
  if(k==='fungus'){fungus(g,u);return true}
  if(k==='mushroom'&&level&&u.side==='z')fungus(g,u)
  if(u.dropping){snatch(g,u);return true}
  if(CARDS[k].fixed)return true
  // 1.3 AdventureZombieJackboxTier: elite / on_plant_contact.
  // A parcel marker is a fuse position, never a spawn position or a remote detonation.
  if((k==='jack'||k==='parcel'&&u.side==='z')&&!u.lost&&!u.bomb&&!u.laneShift){
    const blocker=prey(g,u,.46,.28,v=>v.ladder||v.travel>t)
    const tile=Math.round(u.x)
    let reached=false
    if(k==='parcel'&&u.center!=null&&level){
      if(tile>u.center)return false
      reached=true
    }else if(k==='parcel'&&u.center!=null&&tile<=u.center){
      reached=tile===u.center&&g.units.some(v=>v.side==='p'&&attackable(g,v,'all')&&
        Math.abs(Math.round(v.x)-tile)<=1&&Math.abs(v.y-u.y)<=1&&!(v.travel>t))
      if(!reached)delete u.center
    }
    if((blocker||reached)&&(k!=='parcel'||tile>=0&&tile<COLS)){
      const duration=k==='jack'?22:level>=2?5:20
      u.bomb=true
      if(k==='parcel'&&level>=3){endBite(g,u);armParcel(g,u,duration)}
      else wind(g,u,'pop',duration,'box',duration)
      emit(g,'fuse',u.x,u.y,{key:k,uid:u.uid})
      return true
    }
  }
  if(u.side!=='z')return false
  if(k==='punch'&&u.embedded&&!u.echo){cannon(g,u);return true}
  if(k==='catapult'&&u.ammo>0&&u.x<=7.6){
    const tier=ruleOf(u)
    const rear=nearestRear(g,u)||(tier?.volley&&(nearestRear(g,{...u,y:u.y-1})||nearestRear(g,{...u,y:u.y+1})))
    if(!rear){u.targeting=false;return false}
    if(!u.targeting){
      // The native pult timer starts with a uniform 0..CD/3 warmup.
      u.targeting=true
      u.cd=t+1+roll(g,27)
    }
    if(t>=u.cd){
      u.cd=t+80
      // Only the OneShot branch is at 2x. Lock the plant when aiming.
      if(tier?.shoot_moving){
        pose(g,u,'atk',26)
        job(g,'basket',14,{zombie:true,uid:u.uid,aim:rear.uid})
      }else wind(g,u,'atk',26,'basket',14,{aim:rear.uid})
    }
    return !tier?.shoot_moving
  }
  if(k==='hunter'&&u.volley<=t){
    if(level){
      if(!snowTargets(g,u).length)return false
      wind(g,u,'throw',38,'snowball',15)
      return true
    }
    const tr=prey(g,u,4)
    // HunterThrowTarget.nearest: don't throw past a frozen front. Keep unused throws.
    if(!tr||u.x-tr.x<=1.2||tr.iceShell>0)return false
    wind(g,u,'throw',38,'snowball',15)
    return true
  }
  if(k==='bull'&&u.knives>0){
    if(!prey(g,u,COLS))return false
    u.knives--
    wind(g,u,'throw',19,'knife',11)
    return true
  }
  if(k==='paparazzo'&&level){
    if(u.focus>t||!flashRegion(g,u))return false
    endBite(g,u)
    pose(g,u,'flash',11);u.at=t-24;u.hold=t+11
    return true
  }
  if(k==='paparazzo'&&u.focus<=t+24){
    const x=cap(Math.ceil(u.x)-1,0,COLS-1)
    // 镜头内只有生产或墙时继续走，避免在空格上交掉完整 12 秒冷却。
    if(!g.units.some(v=>inFrame(g,v,x,u.y))){u.focus=t+28;return false}
    u.focus=t+24+240
    wind(g,u,'flash',35,'flash',24,{x,y:u.y})
    emit(g,'focus',x-1,u.y,{key:k})
    return true
  }
  if((k==='dancer'||k==='neondancer')&&t>=u.call&&!u.echo){
    if(!u.entrance&&!(k==='neondancer'&&level>=2)&&prey(g,u,.46)){u.call=t+1;return false}
    u.entrance=false
    return dance(g,u)
  }
  if(level&&(k==='neongiant'||k==='atlas')){
    if(!u.firstToss&&!u.line){
      // 进场直接从 1.3 的离手帧开始，保留投掷动作后 7 帧。入场投掷不消费血量阈值。
      u.firstToss=true
      if(tossPack(g,u,launch)){
        pose(g,u,'throw',7);u.at=t-21;u.hold=t+7
        return true
      }
    }
    if(u.x<=0)return false
    const urban=k==='neongiant'
    if(u.x<=4&&!(urban&&level>=3))return false
    const threshold=urban?u.hp<=bodyMax(u)*[.7,.4,.1][u.thrown||0]:!u.thrown&&u.hp*2<bodyMax(u)
    const periodic=urban&&level>=3&&u.nextToss<=t+21
    if(threshold||periodic){
      wind(g,u,'throw',28,'throwimp',21,{extra:!threshold})
      return true
    }
    return false
  }
  if(giant(k)&&!u.echo&&u.x>4){
    const ready=k==='neongiant'?u.hp<=bodyMax(u)*[.7,.4,.1][u.thrown||0]:!u.thrown&&u.hp*2<bodyMax(u)
    // 024 的 AnimationTree 将 2.75 秒原片压为 1.375 秒，2.035 秒的事件
    // 在首次越过 1.0175 秒的逻辑帧离手。大力士和都市巨人继承此时间轴。
    if(ready){wind(g,u,'throw',28,'throwimp',21);return true}
  }
  return false
}

function dart(g,u){
  const v=prey(g,u,COLS)
  if(!v)return
  const delay=Math.max(1,Math.round(Math.abs(v.x-u.x)*80/600*20))
  job(g,'dartHit',delay,{aim:v.uid,x:v.x,y:v.y,owner:origin(u)})
  emit(g,'knife',v.x,v.y,{ax:u.x,key:u.key,delay})
}
// Released projectiles are independent; winding actions still check their owner.
import { arrive } from './waves.js'
export function trick(g,a){
  switch(a.kind){
    case 'flyerStun':flyerStun(g,a);return
    case 'encore':encore(g,a);return
    case 'weightBounce':weightImpact(g,a);return
    case 'parcelBurst':parcelBurst(g,a);return
    case 'march': arrive(g,a);return
    case 'firework':fireworks(g,a);return
    case 'dial':dialImpact(g,a);return
    case 'impLand':landImp(g,a);return
    case 'lastflash':emit(g,'flash',a.x,a.y,{key:'paparazzo',last:true});return
    case 'dartHit':{
      const v=byId(g,a.aim)
      if(v&&v.y===a.y&&Math.abs(v.x-a.x)<.6)
        for(let i=0;i<(a.count||1)&&v.hp>0;i++)wound(g,v,600,'z','direct',a.owner)
      return
    }
  }
  const u=byId(g,a.uid)
  if(a.kind==='tackle'&&u?.level&&!u.echo&&!u.silenceEnd)u.tackleReady=g.tick+(6-u.level)*Hz
  if(!u||u.side!=='z'&&a.kind!=='smash'&&!(a.kind==='box'&&u.key==='jack')||u.born>g.tick||u.warpUntil>g.tick||u.stun>g.tick||u.disarmUntil>g.tick||u.travel>g.tick){
    if(u&&a.kind==='box')u.bomb=false
    return
  }
  switch(a.kind){
    case 'vaultSpear':vaultSpear(g,u,a.x,a.y);break
    case 'knife':dart(g,u);break
    case 'box':u.bomb=false;if(!u.lost)blast(g,u);break
    case 'throwimp':
      if(u.level&&!u.echo&&!u.silenceEnd&&(u.key==='neongiant'||u.key==='atlas')){
        const launched=tossPack(g,u,launch)
        if(a.extra)u.nextToss+=5*Hz
        else if(launched)u.thrown=(Number(u.thrown)||0)+1
      }else for(let i=0;i<(ruleOf(u)?.imp_per_throw||1);i++)throwImp(g,u)
      break
    case 'basket':{
      const v=byId(g,a.aim)
      const tier=ruleOf(u),spread=tier?.volley?1:0
      if(u.ammo<=0||!spread&&(!v||v.side===u.side||v.y!==u.y))return
      u.ammo--
      for(let y=u.y-spread;y<=u.y+spread;y++){
        const target=v?.y===y?v:nearestRear(g,{...u,y})
        if(target&&target.side!==u.side)lob(g,'z','ball',u.x,y,target,75*(tier?.basket_multiplier||1),27,u.y,undefined,u.uid)
      }
      emit(g,'shot',u.x,u.y,{key:u.key})
      break
    }
    case 'snowball':{
      if(u.level&&!u.echo&&!u.silenceEnd){
        const targets=snowTargets(g,u)
        for(const v of targets){
          const a=lob(g,'z','snowball',u.x,u.y,v,0,14,u.y,undefined,u.uid)
          a.hunterIce=u.level===4?6:u.level+1
        }
        if(targets.length){
          u.firstSnow=true
          if(u.level<4&&(u.burst=(u.burst||0)+1)>=3){u.volley=u.hold+120;u.burst=0}
        }
        break
      }
      const v=prey(g,u,4)
      if(v&&u.x-v.x>1.2&&!(v.iceShell>0)){
        lob(g,'z','snowball',u.x,u.y,v,0,14,u.y,undefined,u.uid)
        if((u.burst=(u.burst||0)+1)>=3){u.volley=u.hold+120;u.burst=0}
      }
      break
    }
    case 'flash':flash(g,a.x,a.y);break
    case 'smash':hitHammer(g,a,u);break
    case 'tackle':{
      const v=byId(g,a.aim)
      if(v&&v.y===u.y&&Math.abs(v.x-u.x)<1){
        wound(g,v,1500,u.side,'direct',u)
        emit(g,'smash',v.x,v.y,{key:u.key,uid:u.uid})
      }
      break
    }
    case 'ladder':{
      const v=byId(g,a.aim)
      if(!v||u.lost||v.y!==u.y||Math.abs(u.x-v.x)>.9)return
      disarm(g,u);v.ladder=true
      if(v.key==='endurian')retract(g,v)
      const tier=ruleOf(u)
      if(tier){
        v.ladderHp=tier.ladder_hp
        if(tier.nullify&&!immune(g,v))v.ladderMute=tier.nullify_persistent?2:1
        if(tier.aura_speed)around(g,u,q=>{
          if(q.side!==u.side||q.type!=='z')return
          q.rankBoost=tier.aura_speed;q.rankBoostEnd=g.tick+20*tier.aura_seconds
        })
      }
      emit(g,'ladder',v.x,v.y)
      break
    }
  }
}
