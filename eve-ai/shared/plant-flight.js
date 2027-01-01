import {coversLane,nearestLane,laneGap,centerLane,stopsPiercing} from './lanes.js'
import {CARDS, COLS, ROWS, TICK_RATE as HZ} from './cards.js'
import {attackable, byId, cap, crackIce, emit, iceShell, job, slow, target, wound} from './field.js'
import {cancelBounce} from './spring.js'
import {cannon} from './chess.js'
import {roll} from './plant-placement.js'
import {hostile, ignite, umbrellaBlock} from './plant-effects.js'
import {alignment,focusFor,locked,stars,troop} from './aim.js'
import {origin} from './promotion-damage.js'
import {arcJump,deflect,landing,markHit,matrix,onHit,pierce,powerFor,prepareShot,starExtras,starVolley,steerMeteors,thunder} from './promotion-flight.js'
import {reflect,resin} from './promotion-status.js'
import {cornRain} from './promotion-corn.js'
import {seedHulls} from './promotion-hulls.js'
import {startFume,fumeHit} from './promotion-fume.js'
import {mist,winterHit} from './path-plants-ice.js'

// 1.3 的格心间距。横纵速度必须分别换算；用扫过的整段检测 20 Hz 下高速弹体。
const W=80,H=100
// TV Touch 六槽版的尖刺。已打穿的人数决定下一段伤害，不用受击者的血量推断。
const spikes=[30,15,10]
const stopsSpike=v=>v.key==='icecar'||v.armor>0&&['door','ladder','clockdoor'].includes(v.key)
const pitch=(dx,dy)=>(dx*W)**2+(dy*H)**2
const shell=v=>v.type==='p'&&v.iceShell>0
export const foe=(g,v,mode='ground')=>shell(v)?attackable(g,v):hostile(g,v,mode)
const structure=v=>v.key==='grave'||CARDS[v.key].fixed
const seeds=[
  [49.351183,-59.705619,.996241,-.086630],[45.889326,-62.070400,.946687,-.322156],
  [47.256662,-56.328584,.999406,-.034462],[45.732734,-62.276929,.914132,.405417],
  [42.751746,-65.490851,.979586,.201026],[43.091263,-62.149067,.976187,-.216930]
]
// 1.3 的五个星角会先分配射界，近敌优先。空角保留原方向，避免把同一目标
// 复制成五个锁定。这里的锁定记录只有初始位置和 uid，可以安全存档、回放。
function assign(locks,lock,seen){
  for(const i of lock.order)if(!seen[i]&&!locks[i]){locks[i]=lock;return true}
  for(const i of lock.order)if(!seen[i]){
    seen[i]=true
    if(assign(locks,locks[i],seen)){locks[i]=lock;return true}
  }
  return false
}
export function starAim(g,u,onlyUnits=focusFor(g,u)===true){
  const pool=[],locks=Array(5).fill(null)
  for(const v of g.units){
    if(!foe(g,v)||onlyUnits&&v.key==='grave')continue
    const dx=(v.x-u.x)*W,dy=(nearestLane(v,u.y)-u.y)*H
    const order=[],scores=[]
    for(let i=0;i<5;i++){
      const score=alignment(i,dx,dy)
      if(!Number.isFinite(score))continue
      scores[i]=score
      let p=order.length
      while(p&&scores[order[p-1]]<score)p--
      order.splice(p,0,i)
    }
    if(order.length)pool.push({uid:v.uid,x:v.x,y:nearestLane(v,u.y),distance:dx*dx+dy*dy,order})
  }
  pool.sort((a,b)=>a.distance-b.distance||a.uid-b.uid)
  let count=0
  for(const lock of pool)if(assign(locks,lock,[])&&++count===5)break
  if(!count&&!g.targets.some(h=>h>0))return null
  return {locks:locks.map(v=>v&&{uid:v.uid,x:v.x,y:v.y,t:g.tick})}
}
function starDirection(g,u,i,lock){
  const [mx,my,angle]=stars[i],v=lock&&byId(g,lock.uid)
  if(!v||!foe(g,v))return angle
  const x=(v.x-u.x)*W,y=(nearestLane(v,u.y)-u.y)*H
  const dt=Math.max(1,g.tick-lock.t)/HZ
  const vx=(v.x-lock.x)*W/dt,vy=(nearestLane(v,u.y)-lock.y)*H/dt
  const lead=Math.min(1.2,Math.hypot(x-mx,y-my)/300)
  if(Math.hypot(vx,vy)<=180&&Number.isFinite(alignment(i,x+vx*lead,y+vy*lead)))
    return Math.atan2(y+vy*lead-my,x+vx*lead-mx)
  return Number.isFinite(alignment(i,x,y))?Math.atan2(y-my,x-mx):angle
}
function velocity(a,angle,speed){
  a.dx=Math.cos(angle)*speed/(W*HZ)
  a.dy=Math.sin(angle)*speed/(H*HZ)
}
function shot(g,u,key,y,speed=300,dir=1,offset=.2,pending=false) {
  if(y<0||y>=ROWS)return
  const a={key,side:'p',x:u.x+offset*dir,y,dx:dir*speed/(W*HZ),dy:0,damage:CARDS[u.key].damage,
    source:u.uid,owner:origin(u),t:g.tick,fresh:true}
  if(!pending)g.shots.push(a)
  return a
}

export function fire(g,u,index=0,row=u.y,dir=1,locks=null,focus=focusFor(g,u),options={}){
  const k=u.key,first=g.shots.length
  if(row<0||row>=ROWS)return
  switch(k){
    case 'puff':case 'scaredy':case 'fume':{
      const a=shot(g,u,k,row,k==='fume'?450:300)
      if(k==='fume'){
        a.through=[];a.origin=u.x
        if(u.level>=2)startFume(g,u,a)
        else{a.stop=a.x+350/W;emit(g,'fume',u.x,row,{key:k})}
      }
      if(k==='puff')a.stop=a.x+250/W
      break
    }
    case 'star':{
      const rays=u.level>=2?stars.map((_,i)=>starDirection(g,u,i,locks?.[i])):null
      for(let i=0;i<stars.length;i++){
        const [x,y]=stars[i],angle=rays?rays[i]:starDirection(g,u,i,locks?.[i])
        const a=shot(g,u,k,row,300,1,x/W)
        a.y+=y/H
        velocity(a,angle,300)
        if(rays){
          a.volley=3*i
          const j=(i+1)%stars.length
          starExtras(g,u,a,angle,rays[j],stars[j][0]-x,stars[j][1]-y)
        }
      }
      if(u.level)starVolley(g,u)
      break
    }
    case 'cactus':{
      const a=shot(g,u,k,row)
      a.high=!!u.high;a.through=[]
      break
    }
    case 'citron':
      shot(g,u,k,row,220)
      break
    case 'magic':
      if(u.level>=3){
        const n=1+roll(g,u,3)
        for(let i=0;i<n;i++){
          const a=shot(g,u,k,row,400,dir,.35)
          a.damage=Math.round(a.damage*[1,.85,.75][n-1])
          velocity(a,(dir===1?0:Math.PI)+(n>1?(2*i/(n-1)-1)*Math.PI/12:0),400)
        }
      }else shot(g,u,k,row,400,dir,.35)
      break
    case 'pokra':{
      const a=shot(g,u,k,row,650,1,81.8/W)
      a.through=[];a.damage=100
      break
    }
    case 'boom':{
      const a=shot(g,u,k,row,400+roll(g,u,51),dir)
      a.origin=u.x;a.through=[];a.speed=Math.abs(a.dx);a.turn=dir<0?-.5:COLS
      if(dir<0)a.backward=true
      if(options.spiral)a.spiral=true
      // 对战里每次出手只锁最近的一块墓碑。已经锁到墓碑时不再分配旗靶。
      let grave
      if(focus!==true)for(const v of g.units)if(v.y===row&&v.key==='grave'&&v.hp>0&&v.x>=u.x-.25&&
        (!grave||v.x<grave.x))grave=v
      a.grave=dir>0&&grave?.uid||0
      a.flag=dir>0&&focus!==true&&!grave&&g.targets[row]>0
      if(u.level>=2&&dir===1&&!options.spiral)fire(g,u,index,row,-1,null,focus,{back:true})
      break
    }
    case 'electric':{
      const a=shot(g,u,k,row,180,1,36/W)
      a.through=[];a.sparkAt=g.tick+roll(g,u,10);a.pulseSeed=u.pulseSeed
      break
    }
    case 'pomegranate':{
      // 原生六个发射挂点、扇角和距离上限。沿射线计算真实接触，邻行不会固定吃到溅射。
      const [mx,my,x,y]=seeds[index]
      const pod=options.pod||0,a=shot(g,u,k,row,760,1,mx/W,!!pod)
      a.y+=(my+60)/H
      const turn=pod?(((pod-1)%3-1)*6+3)*Math.PI/180:0
      velocity(a,Math.atan2(y*H/W,x)+turn,760)
      a.stop=u.x+2.5
      if(pod){
        if(focus)a.focus=focus
        prepareShot(g,u,a,index,options)
      }
      break
    }
    case 'dandelion':{
      const a=shot(g,u,k,u.y,100,1,u.level ? .2 : 20/W)
      a.lane=row
      break
    }
    case 'seeker':{
      const count=options.count||9
      const angle=(index/(count-1)-.5)*200*Math.PI/180,speed=650+roll(g,u,101)
      const a=shot(g,u,k,row,speed,1,Math.cos(angle)*40/W)
      a.y+=Math.sin(angle)*40/H
      a.through=[];a.angle=angle;a.speed=speed;a.damage=100
      velocity(a,angle,speed)
      break
    }
    default:
      shot(g,u,k==='snow'?'snow':'pea',row,300,dir)
  }
  if(focus||u.level||u.baseLevel)for(let i=first;i<g.shots.length;i++){
    const a=g.shots[i]
    if(focus)a.focus=focus
    if(options.barrel)a.barrel=options.barrel
    if(u.level||u.baseLevel)prepareShot(g,u,a,index,options)
  }
  // Plant057Magicshroom rolls repeat eligibility only after an actual throw.
  // Wait for the native attack to finish before starting a double-rate cycle.
  if(k==='magic'&&u.level===4&&roll(g,u,2)){
    u.magicChain=true
    u.cd=Math.max(g.tick+1,u.end||0)
  }
}

// 公共抛物入口还供僵尸的篮球和雪球使用。偏离锁定线的走棋不能把旧弹带入新格。
export function lob(g,side,key,x,y,to,damage,time,originY=y,focus,source,delay=0){
  const tx=to?.x??COLS
  // 原生 BulletMovementParabola 的后半程三次加速，原时长的 21/26 即落地。
  // 外部传入的显式 time 已是实际落点帧数，不能重复换算。
  const raw=key==='apple'||key==='pepperpult'||key==='sap'?1.2*HZ:Math.hypot((tx-x)*W,600)*HZ/600
  const length=time??Math.ceil(raw*21/26)
  // 1.3 的首控制点在离手时固定。保留当时瞄准的列、行和受击体，
  // 后续只更新末两点；同帧三枚苹果也不会因其中一发提前消失而换弹口。
  const a={key,side,x,y,ax:x,ay:originY,tx,ix:tx,iy:y,aim:to?.uid||0,arc:length,t:g.tick,damage}
  if(source){
    a.source=source.uid||source
    const u=source.uid?source:byId(g,source)
    if(u)a.owner=origin(u)
  }
  if(to?.key){
    a.victim=to.key
    if(to.air)a.lift=a.firstLift=to.altitude||0
    if(to.key==='loom')a.floor=centerLane(to)
  }
  if(side==='p'){
    focus??=focusFor(g,{key,x,y:originY})
    if(focus)a.focus=focus
  }
  if(time===undefined)a.nativeArc=raw
  if(delay)job(g,'promotionFlight',delay,{type:'toss',shot:a})
  else g.shots.push(a)
  return a
}
export function arcProgress(t,total){
  let q=Math.max(0,t/total)
  if(q>.5)q=.5+(q-.5)*1.2
  if(q>.6)q=.6+(q-.6)*1.3
  if(q>.9)q=.9+(q-.9)*2
  return q>1-1e-9?1:q
}
// 篮球和雪球给的是实际落地帧；还原缓动前的时长，不能再次缩短命中时间。
export const arcClock=a=>a.nativeArc??a.arc*26/21
function thrown(g,a){
  if(a.raid)return cornRain(g,a)
  const t=g.tick-a.t
  let v=byId(g,a.aim)
  if(v){
    const eligible=a.side==='p'?foe(g,v,a.key==='sap'?'ground':'air'):v.side==='p'&&attackable(g,v)
    // 目标在发射后传送、被魅惑或脱离受击层，继续走到上一个有效落点。
    const moved=v.blink&&v.blink-8>a.t
    const dx=Math.abs(v.x-a.tx)
    const escaped=a.cornFlight?Math.abs(v.x-a.ix)>2.5:moved||(a.tracked||0)+dx>=2.5
    if(!eligible||escaped){
      a.missed=true
      if(a.cornFlight){a.tx=a.ix;a.y=a.iy}
    }else if(!a.missed){
      a.tracked=(a.tracked||0)+dx
      a.tx=v.x
      a.y=nearestLane(v,a.y)
      if(a.lift||v.air)a.lift=v.air?v.altitude||0:0
      if(v.key==='loom')a.floor=centerLane(v)
    }
    if(a.missed)v=null
  }
  if(a.cornFlight){
    if(!v){a.tx=a.ix;a.y=a.iy}
    a.x=a.ax+(a.tx-a.ax)*cap((t/HZ-a.delay)/a.cornFlight,0,1)
  }else{
    const q=arcProgress(t,arcClock(a)),r=1-q
    a.x=t>=a.arc?a.tx:r*r*r*a.ax+1.5*r*r*q*(a.ax+(a.ix??a.tx))+q*q*(3-2*q)*a.tx
  }
  if(t<a.arc)return true
  if(a.side==='z'&&a.key==='ball'&&umbrellaBlock(g,a.tx,a.y))return false
  if(a.side==='p'&&a.key!=='sap'){
    const onlyUnits=locked(g,a,v&&troop(v))
    if(onlyUnits&&v?.key==='grave')v=null
    // 落点碰撞只看附近受击体，中途换路、补兵或新立的远处墓碑不能吸走旧抛弹。
    if(!v){
      if(a.cornFlight){
        // 常规转职粒弹、黄油只在原落点格补找最近的受击者。
        let best=Infinity
        for(const z of g.units){
          if(!coversLane(z,a.y)||Math.round(z.x)!==Math.round(a.tx)||!foe(g,z,'air')||onlyUnits&&z.key==='grave')continue
          const d=Math.abs(z.x-a.tx)
          if(d<best){v=z;best=d}
        }
      }else v=g.units.find(z=>coversLane(z,a.y)&&Math.abs(z.x-a.tx)<.48&&foe(g,z,'air')&&!(onlyUnits&&z.key==='grave'))
      if(v){
        a.x=v.x
        if(troop(v))locked(g,a,true)
      }else if(!onlyUnits&&!a.aim&&a.tx===COLS)target(g,a.y,a.damage,a.owner??a.source)
    }
  }
  impact(g,a,v)
  return false
}

const resistsFire=v=>v.key==='icecar'||v.key==='catapult'||v.armor>0&&(v.key==='door'||v.key==='ladder')
// 蒲公英普通种子的碰撞矩形 27×40、中心偏移 (1.5,30)，发射点在脚线以上 79。
// 受击胶囊数据按 圆心偏移 x/y，半径，横/纵轴半长 排列，单位为像素。
function seedLift(t){
  const age=Math.min(2,t/HZ)
  return 10*age*(1-age/4)
}
// 轴向胶囊与矩形的连续接触等价于点进入圆角矩形。先算外矩形，再取角圆的前交点。
function seedContact(g,a,v,hull,x,y,dx,dy){
  const t=g.tick-a.t,lift=seedLift(t)
  const [ox,oy,r,hx,hy]=hull,w=13.5+hx,h=20+hy
  const px=(x-v.x)*W+1.5-ox,py=(y-v.y)*H-49-oy-lift
  const vx=dx*W,vy=dy*H+lift-seedLift(t+1)
  const at=entry(px,py,vx,vy,0,0,w+r,h+r)
  if(!Number.isFinite(at))return Infinity
  const cx=px+vx*at,cy=py+vy*at
  if(Math.abs(cx)<=w||Math.abs(cy)<=h)return at
  const a1=cx-Math.sign(cx)*w,b1=cy-Math.sign(cy)*h
  const gap=a1*a1+b1*b1-r*r
  if(gap<=0)return at
  const speed=vx*vx+vy*vy,proj=a1*vx+b1*vy
  const disc=proj*proj-gap*speed
  if(proj>=0||disc<0)return Infinity
  const hit=at+(-proj-Math.sqrt(disc))/speed
  return hit<=1?hit:Infinity
}
const plainSeed=a=>a.key==='dandelion'&&!a.owner?.level&&!a.aim
function seedInCell(v,x){
  if(x<0||x>=COLS)return false
  if(Math.round(v.x)===x)return true
  const hull=!v.stone&&seedHulls[v.key]
  if(!hull)return false
  const [offset,,radius,wide]=hull
  return Math.abs((v.x-x)*W+offset)<=W/2+radius+wide
}
function splash(g,a,direct,hits){
  const flat=plainSeed(a)
  const k=a.key,fire=k==='fire',pepper=k==='pepperpult',seed=k==='dandelion'
  const group=[]
  for(const v of g.units){
    if((a.focus===true||fire&&direct&&troop(direct))&&v.key==='grave')continue
    if(v===direct||!foe(g,v,fire?'ground':seed?'jump':'air')||fire&&resistsFire(v))continue
    if(flat){
      // 普通种子按发射选行与实际接触脚线定格，额外计入跨格受击体。
      if(!coversLane(v,a.lane)||!seedInCell(v,Math.round(a.x)))continue
    }else{
      const dx=Math.abs(Math.round(v.x)-Math.round(a.x)),dy=laneGap(v,Math.round(a.y))
      if(fire?(dy||Math.abs(v.x-a.x)>.55):seed&&!(a.owner?.level>=3)?(dy||dx):pepper||seed?(dx>1||dy>1):dy>1||Math.abs(v.x-a.x)>1.1)continue
    }
    group.push(v)
  }
  if(!group.length)return 26
  const damage=fire?Math.min(Math.floor(a.damage/6),Math.floor(a.damage/(3*group.length)))
    :pepper?20:seed?a.damage:k==='melon'&&a.owner?.level>=2?Math.round(a.damage*.55):cap(Math.floor(574/group.length),1,26)
  for(const v of group){
    if((fire||pepper)&&shell(v)){crackIce(g,v,3000);continue}
    const receipt=hits||fire?{target:v.uid,hits,fireSplash:fire}:undefined
    const dealt=wound(g,v,damage,'p','pierce',a.owner??a.source,false,receipt)
    if(dealt)onHit(g,a,struck(g,v,receipt),damage,dealt,true,receipt)
    if(k==='winter'){
      if(dealt)winterHit(g,a,struck(g,v,receipt))
      else if(!a.owner?.level)slow(g,v,3*HZ)
    }
    if(fire||pepper)ignite(v)
  }
  return damage
}
function butter(g,v){
  // 原作独立 4 秒控制，不经过冰冻抗性，不熄火把，不缩短已有控制。
  if(structure(v)||v.key==='loom'||v.key==='fusion'||v.key==='icecar'||v.key==='bobsled'||v.aboard||
    v.burrow||v.rising||v.jump?.imp||v.landingUntil>g.tick)return
  cancelBounce(v)
  v.butterUntil=Math.max(v.butterUntil||0,g.tick+4*HZ)
  v.stun=Math.max(v.stun||0,v.butterUntil)
}
const struck=(g,v,receipt)=>receipt?.recipient&&receipt.recipient!==v.uid
  ?g.units.find(q=>q.uid===receipt.recipient)||v:v

function impact(g,a,v,receipt){
  const k=a.key
  let dealt=0
  const resistant=k==='fire'&&v&&resistsFire(v)
  if(k==='sap'){
    const x=Math.round(a.x)
    if(x>=0&&x<COLS)resin(g,x,a.y,a.owner,7*HZ)
  }else if(v&&!a.cob){
    const blocked=v.armor>0&&CARDS[v.key].screen
    const fire=k==='fire'&&!resistant||k==='pepperpult'
    if(k==='snowball'){
      if(iceShell(g,v)&&v.iceShell)v.hunterIce=a.hunterIce||0
    }
    else if(fire&&shell(v))crackIce(g,v,3000)
    else{
      const black=(a.cabbage&8)&&troop(v)
      const mode=black?'pierce':k==='electric'||k==='cabbage'||k==='kernel'||k==='butter'||a.dx<0&&k!=='seeker'?'under'
        :k==='fume'||k==='melon'||k==='winter'||k==='apple'||k==='pepperpult'?'pierce':'direct'
      // 触控版经典气球被高射尖刺直接扎破。都市气球保留冒险版的多次耐久。
      const power=black?600:k==='cactus'&&a.high&&v.air&&v.key==='balloon'?v.armor:powerFor(g,a,v,a.damage)
      const mark=a.owner?.level&&markHit(a,v)
      if(a.side==='p'&&(a.owner?.level||a.owner?.ammo)&&(g.tierAuras||a.gem||black||mark||a.variant==='shock')){
        receipt??={target:v.uid}
        receipt.hadShield=!!blocked
        if(mark)receipt.mark=mark
        if(g.tierAuras)receipt.hits=new Set(k==='fume'?a.received:undefined)
        if(black)receipt.bossCap=300
      }
      const damage=dealt=wound(g,v,power,a.side,mode,a.owner??a.source,false,receipt)
      if(k==='fume'&&a.owner?.key==='fume'&&a.owner.level>=2){
        if(damage)fumeHit(g,a,struck(g,v,receipt))
      }else if(a.owner?.level||a.owner?.ammo||a.torch)onHit(g,a,struck(g,v,receipt),power,damage,false,receipt)
      if(damage&&v.hp>0&&v.side==='z'){
        if(k==='snow'&&!blocked)slow(g,v,3*HZ)
        if(k==='winter')winterHit(g,a,struck(g,v,receipt))
        if(k==='butter')butter(g,v)
        if(k==='pokra'&&!a.thorn&&v.key!=='loom')v.stall=Math.max(v.stall||0,g.tick+3*HZ)
        if(fire)ignite(v)
      }
    }
  }
  if(a.arc&&(a.owner?.level||a.cob))landing(g,a,v,receipt)
  if(k==='ball'&&v&&a.side==='z'&&a.owner?.level>=3){
    const amount=a.owner.level===4?3600:1800
    for(let i=0,n=g.units.length;i<n;i++){
      const q=g.units[i]
      if(q.side==='p'&&q.hp>0&&q.born<=g.tick&&Math.abs(q.x-a.x)<=1.49&&laneGap(q,a.y)<=1)
        wound(g,q,amount,'z','blast',a.owner)
    }
    emit(g,'splat',a.x,a.y,{key:'cherry',side:'z'})
  }
  // 1.3 淬火沿用原火豆演员，但关闭火炬豆的普通溅射，四转才用 25% 专属溅射。
  if(k==='fire'&&!resistant&&!a.tempered||k==='pepperpult'||k==='dandelion'||k==='melon'||k==='winter'){
    const damage=splash(g,a,v,receipt?.hits)
    if(k==='winter'&&a.owner?.key==='winter'&&a.owner.level&&!a.loki)mist(g,a,damage)
  }
  const event={key:k,uid:v?.uid||0}
  if(a.owner?.level)event.level=a.owner.level
  if(a.radial)event.radial=a.radial
  if(k==='cactus'){event.high=!!a.high;event.extra=!!a.extra}
  if(k==='boom'){event.backward=!!a.backward;event.spiral=!!a.spiral}
  if(k==='melon'&&a.owner?.level===4)event.kratos=true
  if(a.cabbage)event.cabbage=a.cabbage
  if(a.gem)event.gem=a.gem
  if(a.variant)event.variant=a.variant
  if(a.hue!=null)event.hue=a.hue
  if(a.galaxySeed!=null)event.galaxySeed=a.galaxySeed
  if(a.suit)event.suit=a.suit
  if(a.mutation)event.mutation=a.mutation
  if(a.cornFlight){
    event.corn=true
    event.poison=k==='kernel'&&a.owner.level>=3
    event.volley=a.volley
  }
  if(k==='star'&&a.owner?.key==='star'&&a.owner.level&&!a.loki){
    event.star=true
    event.variant=a.variant||'gold'
  }
  if(a.arc){
    event.landing=v?.key||a.victim||(a.tx===COLS?'target':'cell')
    if(a.floor!=null)event.floor=a.floor
    if(a.lift)event.lift=a.lift
  }
  emit(g,'splat',a.x,a.y,event)
  return dealt
}

// 无转职时球体穿透，接触和周期放电有各自的命中名单。每轮从两格半径内的
// 本行和相邻行无放回抽取两名僵尸，整次攻击未锁敌时才可伤及碑靶。
function spark(g,a){
  const moving=[],other=[]
  for(const v of g.units){
    if(laneGap(v,a.y)>1||pitch(v.x-a.x,laneGap(v,a.y))>(2*W)**2||!foe(g,v,'air'))continue
    const list=troop(v)?moving:other
    list.push(v)
  }
  const onlyUnits=locked(g,a,moving.length>0)
  if(onlyUnits)for(let i=other.length-1;i>=0;i--)if(other[i].key==='grave')other.splice(i,1)
  const chain=a.owner?.level>=2?{visited:new Set(),hits:new Set(),starts:[]}:null
  let i=0
  for(;i<2;i++){
    const list=moving.length?moving:other
    if(!list.length)break
    const index=roll(g,a,list.length),v=list[index]
    list[index]=list.at(-1);list.pop()
    emit(g,'bolt',a.x,a.y,{ax:v.x,ay:v.y,key:'electric'})
    const amount=a.heated?28:20
    const receipt=chain?{target:v.uid,hits:chain.hits}:undefined
    const dealt=wound(g,v,amount,'p','under',a.owner??a.source,false,receipt)
    if(a.owner?.level){
      onHit(g,a,struck(g,v,receipt),amount,dealt)
      if(chain){
        chain.visited.add(v.uid)
        if(dealt){
          chain.visited.add(receipt.recipient)
          chain.starts.push({x:v.x,y:nearestLane(v,a.y)})
        }
      }
    }
  }
  if(chain)for(const point of chain.starts)arcJump(g,a,point,a.heated?28:20,chain)
  // 旗靶作为本行最末的设施候选。墓碑完整时、两名额已用尽时均不能越过。
  if(!onlyUnits&&i<2&&g.targets[a.y]>0&&COLS-a.x<=2&&!blockedFlag(g,a.y)){
    emit(g,'bolt',a.x,a.y,{ax:COLS,ay:a.y,key:'electric'})
    target(g,a.y,a.heated?28:20,a.owner??a.source)
  }
  a.sparkAt=g.tick+10
}

function nextDart(g,a){
  let best=Infinity,target
  const onlyUnits=locked(g,a)
  for(const v of g.units){
    if(!foe(g,v,'air')||a.through.includes(v.uid)||onlyUnits&&v.key==='grave')continue
    const score=pitch(v.x-a.x,laneGap(v,a.y))+(structure(v)||shell(v)?1e8:0)
    if(score<best){best=score;target=v}
  }
  a.aim=target?.uid||0
  a.search=g.tick+2
  return target
}
function guide(g,a){
  if(a.key==='seeker'){
    let q=byId(g,a.aim)
    if(q&&(!foe(g,q,'air')||q.key==='grave'&&locked(g,a)))q=null
    if(!q&&(!a.search||a.aim||g.tick>=a.search))q=nextDart(g,a)
    if(q){
      const delta=Math.atan2((nearestLane(q,a.y)-a.y)*H,(q.x-a.x)*W)-a.angle
      const max=2.75*Math.PI*2/HZ
      a.angle+=cap(Math.atan2(Math.sin(delta),Math.cos(delta)),-max,max)
      velocity(a,a.angle,a.speed)
    }
  }else if(a.key==='dandelion'){
    const speed=100-70*Math.min(1,(g.tick-a.t+1)/(HZ*10))
    if(a.seekSeed){
      let v=a.aim&&byId(g,a.aim)
      if(!v||!troop(v)||!foe(g,v,'jump')){
        if(a.aim||!(a.retry>g.tick)){
          let best=Infinity
          v=null
          for(const q of g.units){
            if(q.x<a.x||laneGap(q,a.sourceLane)>1||!troop(q)||!foe(g,q,'jump'))continue
            const distance=pitch(q.x-a.x,laneGap(q,a.y))
            if(distance<best){best=distance;v=q}
          }
          a.aim=v?.uid||0
          a.retry=g.tick+Math.ceil(.15*HZ)
        }
      }
      if(v){
        a.lane=nearestLane(v,a.y)
        const dx=v.x-a.x,dy=a.lane-a.y
        const fraction=Math.min(1,speed/(HZ*Math.sqrt(pitch(dx,dy))||1))
        a.dx=dx*fraction;a.dy=dy*fraction
        return
      }
      a.lane=cap(Math.round(a.y),0,ROWS-1)
    }
    const gap=a.lane-a.y
    a.dx=speed/(W*HZ)
    a.dy=Math.sign(gap)*Math.min(Math.abs(gap),Math.sqrt(140*Math.abs(gap)*H)/(H*HZ),1/HZ)
  }else if(a.key==='boom'){
    const rate=.1+.9*Math.min(1,Math.abs(a.turn-a.x)*W/75)
    a.dx=(a.dx<0?-1:1)*rate*a.speed
  }
}

// 原动作按实际碰撞点排序。直射弹只取第一处命中，穿透弹与火炬逐次交结。
function entry(x,y,dx,dy,cx,cy,w,h){
  const tx=cx-x,ty=cy-y
  let start=0,end=1
  if(!dy){if(Math.abs(ty)>h)return Infinity}
  else{
    const a=(ty-h)/dy,b=(ty+h)/dy
    start=Math.max(start,Math.min(a,b));end=Math.min(end,Math.max(a,b))
    if(start>end)return Infinity
  }
  if(!dx){if(Math.abs(tx)>w)return Infinity}
  else{
    const a=(tx-w)/dx,b=(tx+w)/dx
    start=Math.max(start,Math.min(a,b));end=Math.min(end,Math.max(a,b))
  }
  return start<=end?start:Infinity
}
function heat(g,a,v){
  if(a.key==='snow'){a.key='pea';a.thaw=v.uid;return}
  a.heated=true
  const mult=1.4*(1+([0,.03,.06,.09,.19][v.level||0]))
  if(v.level){
    a.torch=origin(v)
  }
  a.damage=Math.round(a.damage*mult)
  if(a.key==='pea')a.key='fire'
}

// torchwood_loki_payload.gd samples native projectile kinds 1–12, 14–16, 101.
// Replace at the contact position and retain the original attacker's credit.
const payloads=['pea','snow','puff','fume','scaredy','fire','cactus','star',
  'cabbage','kernel','butter','melon','cattail','winter','cannon','morningStar']
function convert(g,a,torch,x,y){
  const kind=payloads[roll(g,torch,payloads.length)]
  const dir=Math.sign(a.dx)||1,row=cap(Math.round(y),0,ROWS-1)
  const owner=a.owner||byId(g,a.source)
  const scale=1.19*a.damage/(CARDS[owner?.key]?.damage||a.damage||1)
  const base=kind==='cannon'?1800:kind==='fire'||kind==='butter'?40:CARDS[kind]?.damage||20
  const n=Math.max(1,Math.round(base*scale))
  let b
  if(['cabbage','kernel','butter','melon','winter','cannon'].includes(kind)){
    let pick
    for(const v of g.units){
      if(!foe(g,v,'air')||!coversLane(v,row)||(v.x-x)*dir<0||v.key==='grave'&&locked(g,a))continue
      if(!pick||Math.abs(v.x-x)<Math.abs(pick.x-x))pick=v
    }
    b=lob(g,'p',kind==='cannon'?'kernel':kind,x,row,pick||{x:cap(x+2*dir,0,COLS-1)},n,undefined,row,a.focus,owner)
    if(kind==='cannon')b.cob=true
  }else{
    const key=kind==='morningStar'?'star':kind==='cattail'?'pea':kind
    b={key,side:'p',x,y:row,damage:n,source:a.source,owner:a.owner,t:g.tick,focus:a.focus}
    velocity(b,Math.atan2(a.dy*H,a.dx*W),kind==='fume'?450:300)
    if(kind==='fume'||kind==='puff'){
      b.stop=x+dir*(kind==='puff'?250:350)/W
      if(kind==='fume'){b.through=[];b.origin=x}
    }
    if(kind==='cactus')b.through=[]
    if(kind==='cattail')b.guided=true
    if(kind==='morningStar')b.variant='morningStar'
    g.shots.push(b)
  }
  b.loki=true;b.heated=true;b.torch=origin(torch)
  if(a.through?.length)b.ignore=[...a.through]
}

// 直线弹的命中取决于飞行途中的第一处碰撞。只有能继续穿行的弹体
// 可以越过墓碑。弹种转换、转职附伤与同轮其他路的锁定均不授予穿透。
const passesStone=(g,a)=>!!a.through&&locked(g,a)
function sweep(g,a,x,y,toX,toY,torches){
  const seed=plainSeed(a)
  const k=a.key,dx=toX-x,dy=toY-y
  const mode=k==='electric'||k==='citron'||k==='seeker'||a.high||a.guided||a.sky?'air'
    :k==='boom'||k==='dandelion'||a.radial==='quills'?'jump':'ground'
  let min=0
  for(;;){
    let nearest=Infinity,hit,torch
    if(torches&&!a.heated&&a.side==='p'&&a.key!=='fume'){
      for(const u of torches){
        if(a.thaw===u.uid||u.hp<=0)continue
        const t=entry(x,y,dx,dy,u.x,u.y,.20,.33)
        if(t>=min&&t<nearest){nearest=t;torch=u}
      }
    }
    if(k!=='boom'||a.through.length<3)for(const v of g.units){
      // 普通种子只向右飘。既有轮廓向前最多延伸 79 像素，向后最多 152 像素。
      if(seed&&(v.x>toX+1||v.x<x-2||!coversLane(v,a.lane)))continue
      const hull=seed&&!v.stone&&seedHulls[v.key]
      if((!hull&&laneGap(v,y)>Math.abs(dy)+.45)||!foe(g,v,mode)||a.through?.includes(v.uid))continue
      if(k==='boom'&&v.key==='grave'&&v.uid!==a.grave)continue
      if(k==='fume'&&v.key==='grave'&&(a.stone||!(a.owner?.level>=2)&&v.x-a.origin>3))continue
      if(a.skip===v.uid||a.ignore?.includes(v.uid))continue
      if((a.variant==='red'||a.radial)&&v.key==='grave')continue
      if(a.high&&!v.air||k==='dandelion'&&!a.seekSeed&&!coversLane(v,a.lane))continue
      const t=hull?seedContact(g,a,v,hull,x,y,dx,dy)
        :v.key==='loom'?entry(x,y,dx,dy,v.x-8/W,centerLane(v),71/W,.71):entry(x,y,dx,dy,v.x,v.y,k==='electric'?35/W:.29,.44)
      if(t>=min&&t<nearest){
        if(v.key==='grave'&&passesStone(g,a))continue
        nearest=t;hit=v;torch=null
      }
    }
    if(!hit&&!torch)return true
    min=nearest
    if(torch){
      if(torch.level===4){convert(g,a,torch,x+nearest*dx,y+nearest*dy);return false}
      heat(g,a,torch);continue
    }
    a.x=x+nearest*dx;a.y=y+nearest*dy
    if(hit.key==='clockdoor'&&hit.level&&!hit.echo&&hit.armor>0&&hit.side==='z'&&
      a.side==='p'&&a.dx>0&&!a.dy&&!a.through&&!a.arc&&!a.radial&&!a.reflected&&!a.aim&&a.damage>0){
      // The contact frame is consumed. Change allegiance once and trace the
      // returning segment next tick without running the shooter's procs again.
      a.reflected=a.doorShot=true
      a.source=hit.uid;a.owner=origin(hit);a.side='z';a.dx=-a.dx
      emit(g,'block',a.x,a.y,{key:hit.key,uid:hit.uid})
      return false
    }
    if(troop(hit))locked(g,a,true)
    if(k==='seeker'){
      a.through.push(hit.uid)
      const next=a.through.length<3&&nextDart(g,a)
      a.damage=Math.round((next?100:250)*(a.heated?1.4:1))
      impact(g,a,hit)
      if(!next||stopsPiercing(hit))return false
    }else if(a.radial==='quills'){
      impact(g,a,hit)
      return false
    }else if(k==='cactus'){
      const slot=a.through.length,stop=stopsSpike(hit)
      const raw=stop?spikes.slice(slot).reduce((n,d)=>n+d,0):spikes[slot]
      a.damage=Math.round(raw*(a.heated?1.4:1))
      impact(g,a,hit)
      a.through.push(hit.uid)
      if(stop||stopsPiercing(hit)||a.through.length===spikes.length)return false
      a.damage=Math.round(spikes[slot+1]*(a.heated?1.4:1))
    }else{
      if(k==='fume'&&hit.key==='grave')a.stone=true
      const pool=k==='citron'&&a.owner?.level?{capacity:true,target:hit.uid}:undefined
      const dealt=impact(g,a,hit,pool)
      if(!a.through||stopsPiercing(hit))return false
      a.through.push(hit.uid)
      if(a.mirrorPea){
        if(a.through.length>=3)return false
        a.damage=Math.round(a.mirrorPea*(1-a.through.length*.25))
      }else if(a.owner?.level&&!pierce(g,a,hit,dealt,pool))return false
    }
  }
}
// UrbanPoleThrow 固定行、发射时阵营。每段扫过 34 像素，命中第一个活体。
// 跨出棋盘不会打中基地靶。飞行阶段即使投枪者阵亡也继续计算。
function carbon(g,a){
  if(a.t===g.tick)return true
  const dir=Math.sign(a.dx),length=Math.abs(a.dx),extra=12/W
  let first,nearest=Infinity
  for(const v of g.units){
    if(v.side===a.side||!coversLane(v,a.y)||!attackable(g,v,'all'))continue
    if(a.side==='z'?v.type!=='p':v.type!=='z'||v.key==='grave')continue
    const d=(v.x-a.x)*dir
    if(d< -extra||d>length+extra||Math.abs(d)>=nearest)continue
    first=v;nearest=Math.abs(d)
  }
  if(first?.key==='umbrella'&&reflect(g,a))return true
  if(first){
    wound(g,first,600,a.side,'direct',a.owner??a.source)
    emit(g,'splat',first.x,first.y,{key:a.key,side:a.side})
    return false
  }
  a.x+=a.dx;a.travel+=length
  return a.travel*W<1300&&a.x> -1&&a.x<COLS+1
}
function returningSeed(g,a){
  let near=Infinity,hit
  for(const v of g.units){
    if(v.side!=='p'||v.type!=='p'||!attackable(g,v))continue
    const contact=entry(a.x,a.y,a.dx,0,v.x,v.y,.24,.33)
    if(contact<near){hit=v;near=contact}
  }
  if(hit){
    a.x+=a.dx*near
    wound(g,hit,a.damage,'z','direct',a.owner)
    emit(g,'splat',a.x,a.y,{key:a.key,uid:hit.uid})
    return false
  }
  a.x+=a.dx
  return a.x>=-.5
}
function fly(g,a,torches){
  if(a.doorShot)return returningSeed(g,a)
  if(g.tierGuards||a.mirrorStar)reflect(g,a)
  if(a.key==='carbon')return carbon(g,a)
  if(a.key==='royal')return cannon(g,a)
  if(a.arc)return thrown(g,a)
  const k=a.key
  if(k==='seeker'&&g.tick-a.t>=5*HZ)return false
  if((a.owner?.level||a.loki)&&!deflect(g,a))return false
  guide(g,a)
  let x=a.x,y=a.y
  let nx=x+a.dx,ny=y+a.dy
  if(a.range!=null){
    const d=Math.hypot(a.dx*W,a.dy*H)
    if(a.range<d){
      nx=x+a.dx*a.range/d
      ny=y+a.dy*a.range/d
    }
    a.range-=d
  }
  // 第一段包含枪口到真实出生点，不能越过已经在咬射手的敌人。
  // 1.3 电球自 x + 36 的 30 px 探针开始，身后的植物中心不参与扫掠。
  if(a.fresh&&a.dx>0&&!a.dy&&k!=='seeker'&&k!=='electric'&&!plainSeed(a)){
    const owner=byId(g,a.source)
    if(owner)x=owner.x
  }
  a.fresh=false
  if(k==='boom'){
    if(!a.backward&&a.dx>0)nx=Math.min(nx,a.turn)
    if(a.backward&&a.dx<0)nx=Math.max(nx,a.turn)
  }
  if(a.stop)nx=a.dx<0?Math.max(nx,a.stop):Math.min(nx,a.stop)
  let bounceX=false,bounceY=false
  if(k==='magic'&&a.returns){
    const tx=nx>=COLS-.14&&a.dx>0?(COLS-.14-x)/a.dx:nx<=-.5&&a.dx<0?(-.5-x)/a.dx:Infinity
    const ty=ny>=ROWS-.54&&a.dy>0?(ROWS-.54-y)/a.dy:ny<=-.46&&a.dy<0?(-.46-y)/a.dy:Infinity
    const f=Math.max(0,Math.min(tx,ty))
    if(f<=1){
      nx=x+a.dx*f;ny=y+a.dy*f
      bounceX=tx<=ty;bounceY=ty<=tx
    }
  }
  if(!sweep(g,a,x,y,nx,ny,torches))return !!a.doorShot
  if(a.range<=0)return false
  a.x=nx;a.y=ny
  if(a.orbit)return true
  if(bounceX||bounceY){
    a.returns=false;a.divided=false;a.through=[]
    if(bounceX)a.dx=-a.dx
    if(bounceY)a.dy=-a.dy
    return true
  }
  if(k==='citron'&&a.owner?.level>=2)thunder(g,a)
  if(k==='electric'&&g.tick>=a.sparkAt)spark(g,a)
  if(a.stop&&(a.dx<0?a.x<=a.stop:a.x>=a.stop))return false
  if(k==='seeker')return a.y>=-1&&a.y<=ROWS&&a.x>=-1&&a.x<=COLS+1
  if(a.y<-.46||a.y>ROWS-.54||a.x<-.9)return false
  if(k==='boom'){
    if(a.backward?a.dx>0:a.dx<0){
      // 返程重新计算三个命中名额。0 只作靶位标识，单位 uid 起始于 1。
      if(a.retFlag){
        if(g.targets[a.y]>0&&!blockedFlag(g,a.y)&&!locked(g,a)){target(g,a.y,a.damage,a.owner??a.source);a.through.push(0)}
        delete a.retFlag
      }
      const owner=byId(g,a.source)
      if(owner&&owner.y===a.y&&(a.backward?a.x>=owner.x-.2:a.x<=owner.x+.2)){
        if(owner.level===4&&!a.spiral&&!owner.ladderMute&&!(owner.disarmUntil>g.tick))
          fire(g,owner,0,owner.y,a.backward?-1:1,null,focusFor(g,owner),{spiral:true})
        return false
      }
      return a.x<COLS+.5
    }
    if(a.backward){
      if(a.through.length&&a.turn===-.5&&(a.through.length>=3||!g.units.some(v=>
        coversLane(v,a.y)&&v.x<a.x&&v.key!=='grave'&&!a.through.includes(v.uid)&&foe(g,v,'jump'))))
        a.turn=Math.max(-.5,a.x-75/W)
      if(a.x<=a.turn+.001){a.dx=-a.dx;a.through=[]}
      return true
    }
    const flag=a.flag&&a.focus!==true&&g.targets[a.y]>0&&!blockedFlag(g,a.y)&&a.through.length<3
    if(a.through.length&&a.turn===COLS&&!flag&&
       (a.through.length>=3||!g.units.some(v=>coversLane(v,a.y)&&v.x>a.x&&
         (v.key!=='grave'||a.focus!==true&&v.uid===a.grave)&&!a.through.includes(v.uid)&&foe(g,v,'jump'))))
      a.turn=Math.min(COLS,a.x+75/W)
    if(a.x>=a.turn-.001){
      if(a.turn===COLS&&flag&&!locked(g,a)){target(g,a.y,a.damage,a.owner??a.source,Math.min(1,Math.max(0,(COLS-x)/a.dx)));a.retFlag=true}
      a.dx=-a.dx;a.through=[]
    }
    return true
  }
  if(a.x>=COLS-.14&&a.dx>0){
    if(a.variant==='red'||a.radial)return false
    if(passesStone(g,a))return false
    // 限距弹和高射针不打靶。电球对每个受击体单独结算一次穿透接触。
    const row=Math.round(a.y)
    const fraction=Math.max(0,Math.min(1,(COLS-.14-x)/a.dx))
    if(k==='fume'&&(COLS-1-a.origin<=3||a.owner?.level>=2)&&!a.stone&&!blockedFlag(g,row))target(g,row,a.damage,a.owner??a.source,fraction)
    else if(!a.stop&&!a.high&&(!a.through?.length||k==='electric'||k==='cactus')&&(!a.through||!blockedFlag(g,row)))
      target(g,row,a.damage,a.owner??a.source,fraction)
    return false
  }
  return true
}
const blockedFlag=(g,row)=>g.units.some(v=>v.key==='grave'&&v.y===row&&v.hp>0)
export function projectileTurn(g){
  if(g.meteorUntil>g.tick)steerMeteors(g)
  if(!g.shots.length)return
  let keep=0,torches
  for(const u of g.units)if(u.key==='torch'&&u.hp>0&&!(u.stun>g.tick||u.travel>g.tick||u.iceShell>0||u.disarmUntil>g.tick||u.ladderMute))
    (torches??=[]).push(u)
  let electric=0
  for(const a of g.shots)if(fly(g,a,torches)){
    g.shots[keep++]=a
    if(a.key==='electric'&&a.owner?.level===4)electric++
  }
  g.shots.length=keep
  if(electric>1)matrix(g)
}
