import {CARDS,COLS,ROWS,TICK_RATE as Hz} from './cards.js'
import {attackable,byId,emit,job,pose,summoned} from './field.js'
import {bodyMax,maxHp,tierOf} from './promotions.js'
import {origin,immune} from './promotion-damage.js'

export function chargePaper(g,u){
  u.rushAt=g.tick
  // 不重开破报发呆片段。正啃咬时保留已经积累的咬合进度。
  if(u.level<3)return
  const wide=u.level===4,end=g.tick+(wide?6:4)*Hz
  for(const v of g.units){
    if(v===u||v.side!==u.side||v.type!=='z'||v.born>g.tick||v.hp<=0||v.stone||
      v.dropping||CARDS[v.key].fixed||v.key==='grave'||Math.abs(u.y-v.y)>(wide?1:0))continue
    v.rallyRun=Math.max(v.rallyRun||0,end)
    if(wide)v.rallyBite=Math.max(v.rallyBite||0,end)
  }
}
export function refreshBalloon(g,u){
  if(!u.level||u.echo||u.silenceEnd)return
  u.balloonPops=(u.balloonPops||0)+1
  if(u.balloonPops>=(u.level===4?3:2))return
  u.air=true;u.lost=false;u.altitude=50
  u.armor=tierOf(u).hits||CARDS.neonballoon.armor
  u.hp+=u.armor
  // 单独一个 20 Hz 位移步，不能和最后一帧滑翔相加后跨过小推车的碰撞框。
  if(u.level===4)u.gliderKick=true
  pose(g,u,'idle',0)
  emit(g,'jump',u.x,u.y,{key:u.key,uid:u.uid,tx:u.x,duration:1})
}
// 标枪一旦离手就由原本的 carbon 碰撞器逐段扫线，下一枪不会沿用前一枪的受击者。
export function vaultSpear(g,u,x,y){
  g.shots.push({key:'carbon',side:u.side,source:u.uid,owner:origin(u),t:g.tick,x,y,dx:-680/80/Hz,dy:0,travel:0})
  emit(g,'pole',x,y,{key:u.key,uid:u.uid,side:u.side})
}
export function startSpears(g,u,x){
  if(!u.level||u.echo||u.side!=='z'||u.silenceEnd)return
  vaultSpear(g,u,x,u.y)
  if(u.level===4)for(const delay of [6,12])job(g,'vaultSpear',delay,{zombie:true,uid:u.uid,x,y:u.y})
}
export function flyerStun(g,a){
  const plant=byId(g,a.aim)
  if(!plant||plant.x!==a.x||plant.y!==a.y)return
  for(const v of g.units){
    if(v.type!=='p'||v.hp<=0||v.born>g.tick||v.travel>g.tick||immune(g,v))continue
    if(v!==plant&&(a.level<3||Math.abs(v.y-a.y)>1||Math.abs(v.x-a.x)>1))continue
    v.stun=Math.max(v.stun||0,g.tick+(v===plant?8:4)*Hz)
  }
  if(a.level>=3)emit(g,'smash',a.x,a.y,{key:'flyer'})
}
// 靶甲按入场的最大耐久划分阈值。一次穿过数档时共用弹道和预警，命中仍逐把结算。
export function bladeResponse(g,u,before){
  if(!u.level||u.silenceEnd||u.echo||u.side!=='z')return
  const hp=maxHp(u)-bodyMax(u)
  const steps=u.level>=2?8:4
  const groups=before==null?1:Math.ceil(before*steps/hp)-Math.ceil(u.armor*steps/hp)
  if(groups<=0)return
  const radius=u.level===4?1:0
  const owner=origin(u)
  for(let y=Math.max(0,u.y-radius);y<=Math.min(ROWS-1,u.y+radius);y++){
    const targets=[]
    for(const v of g.units)if(v.type==='p'&&v.side!==u.side&&v.y===y&&v.x<=u.x+.26&&
      v.key!=='spike'&&v.key!=='rock'&&!(v.key==='star'&&v.level)&&attackable(g,v))targets.push(v)
    targets.sort((a,b)=>b.x-a.x||a.uid-b.uid)
    const count=Math.min(u.level>=3?3:1,targets.length)
    let x=0,delay=1
    for(let i=0;i<count;i++){
      const v=targets[i]
      x=v.x;delay=Math.max(1,Math.round(Math.abs(x-u.x)*80/600*Hz))
      job(g,'dartHit',delay,{aim:v.uid,x,y,owner,count:groups*2})
    }
    if(!count)delay=Math.max(1,Math.round(Math.abs(u.x)*80/600*Hz))
    emit(g,'knife',x,y,{ax:u.x,key:u.key,delay,count:groups*2})
  }
}
// 复生排队期间仍占用原编队和全局的兵位。实际死亡可清理控制，第二次死亡不再触发。
export function queueEncore(g,u){
  if(!u.encore||u.recovered||u.echo||u.side!=='z')return
  job(g,'encore',Hz,{uid:u.uid,boss:u.boss,offset:u.offset,x:u.x,y:u.y,level:u.level,
    reinforced:!!u.reinforced,cityBeat:u.cityBeat??0})
}
export function encore(g,a){
  const v=summoned(g,'neonbackup',a.x,a.y,0,a.level)
  if(!v)return
  v.recovered=true;v.boss=a.boss;v.offset=a.offset;v.cityBeat=a.cityBeat
  v.danceAt=g.tick+40
  if(a.reinforced)v.reinforced=true
  emit(g,'revive',v.x,v.y,{key:v.key,uid:v.uid,ax:v.x,ay:v.y})
}
export function flashRegion(g,u){
  const level=u.level,wide=level>=2,last=level===4,t=g.tick
  const contact=level>=3&&u.biting&&byId(g,u.biting)
  const x=Math.max(0,Math.min(COLS-1,Math.max(Math.ceil(u.x)-1,contact?.x??-1)))
  let fired=false
  for(const v of g.units){
    if(v.type!=='p'||v.x>x||!last&&v.x<x-2||Math.abs(v.y-u.y)>(wide?1:0)||
      v.asleep||v.travel>t||!attackable(g,v)||immune(g,v))continue
    const d=CARDS[v.key]
    if(d.quick||d.producer||d.wall||!(d.period||v.key==='bite'||v.key==='magnet'))continue
    v.dazzle=Math.max(v.dazzle||0,t+(last?4:3)*Hz)
    if(v.action==='atk')v.end=t
    for(let i=g.jobs.length-1;i>=0;i--){
      const a=g.jobs[i]
      if(a.uid===v.uid&&(a.kind==='plantShot'||a.kind==='bite'))g.jobs.splice(i,1)
    }
    fired=true
  }
  if(!fired)return false
  u.focus=t+(level>=3?5:12)*Hz
  const center=last?x/2:Math.max(0,x-1)
  emit(g,'flash',center,u.y,{key:u.key,uid:u.uid,level})
  return true
}
