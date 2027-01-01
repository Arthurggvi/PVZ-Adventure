// 非飞行技能。把目标锁定、原动作命中标记与脱手后的独立效果分开。
import {coversLane,laneGap,nearestLane} from './lanes.js'
import {CARDS, COLS, ROWS, TICK_RATE as HZ, vehicle} from './cards.js'
import {attackable, summoned, byId, crackIce, disarm, emit, canFreeze, freeze, job, pose, slow, target, vanish, wound, zone} from './field.js'
import {cancelBounce,guardedMine,hasSpring} from './spring.js'
import {hasTroops,hostile,nearHeat} from './aim.js'
import {roll,sprout} from './plant-placement.js'
import {around,bodyMax,stat} from './promotions.js'
import {units} from './promotion-book.js'
import {origin} from './promotion-damage.js'
import {drop} from './drops.js'
import {hardTime,pushAllowance} from './promotion-control.js'
import {restorePlants} from './promotion-tick.js'
import {attackRate,burn,knock,statusJob,stun} from './promotion-status.js'

export {hostile}
export function ignite(v){
  if(v.deepCold)return
  v.slow=0
  if(v.key==='explorer')v.charge=1
}
const squareDist=(dx,dy)=>(dx*80)**2+(dy*100)**2
const fixed=v=>CARDS[v.key].fixed||v.key==='grave'
const live=u=>u.hp>0&&!u.asleep&&!(u.iceShell>0)

export function umbrellaBlock(g,x,y) {
  // 覆盖重叠时按种植顺序只撑一株，不连锁反弹。开伞延迟 0.05s。
  const u=g.units.find(v=>v.key==='umbrella'&&live(v)&&!(v.disarmUntil>g.tick||v.ladderMute)&&v.born<=g.tick&&
    !(v.stun>g.tick||v.travel>g.tick)&&Math.abs(v.y-y)<=1&&Math.abs(v.x-x)<=1)
  if(!u)return false
  if(!(u.end>g.tick&&u.action==='block'))pose(g,u,'block',11)
  emit(g,'block',u.x,u.y,{key:u.key,uid:u.uid,ax:x,ay:y})
  return true
}

// 1.3 machine.gd 的横向受击区 [-79,63]，土豆雷侦测区 [-35,20]，爆心 -20、半径 60。
// 普通目标沿用原接触边界，不能为大型单位扩大所有雷的射程。
function tripsMine(g,v,x,y){
  if(!grounded(v))return false
  if(v.dropping&&(v.x!==x||v.y!==y||v.born+36>g.tick))return false
  const dx=(v.x-x)*80
  if(v.key==='loom')return dx>=-98&&dx<=99
  return dx>=-55&&dx<=(v.biting?60:40)
}
function hitsMine(v,x){
  const dx=(v.x-x)*80
  return v.key==='loom'?dx>=-143&&dx<=119:dx>=-100&&dx<=60
}
function removeLadder(v,n=Infinity){
  if(v.ladderHp>n){v.ladderHp-=n;return}
  v.ladder=false;delete v.ladderHp
  if(v.ladderMute!==2)delete v.ladderMute
}
function blast(g,x,y,key,owner,secondary=false,combo=null){
  const line=key==='pepper',doom=key==='doom',mine=key==='mine',squash=key==='squash',level=owner?.level||0
  const rows=line&&level>=2||mine&&level>=3?1:doom?3:key==='cherry'?1:0
  const r=doom?250:mine?60:115
  const damage=squash&&secondary?900:level===4&&(line||key==='cherry')?3600:1800
  const bossCap=squash&&secondary?540:level===4&&(line||key==='cherry')?2700:null
  const hits=level?new Set():null
  let landed=false
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i],dx=Math.abs(v.x-x),dy=laneGap(v,y)
    if(v.hp<=0)continue
    if(v.side==='p'){
      if(v.ladder&&(doom&&Math.max(dx,dy)<=3||key==='cherry'&&Math.max(dx,dy)<=1||line&&dy<=rows))removeLadder(v,damage)
      if(line&&dy<=rows&&v.iceShell>0)crackIce(g,v,3000)
      continue
    }
    if(v.key==='grave'||!hostile(g,v,squash?'ground':mine?'underground':'all')||dy>rows)continue
    if(mine?(level>=3?Math.abs(Math.round(v.x)-Math.round(x))>1:!hitsMine(v,x)):
      squash?(secondary?Math.round(v.x)!==x:dx>.75):!line&&squareDist(Math.max(0,dx-.25),Math.max(0,dy-.4))>r*r)continue
    const receipt=level?{target:v.uid,hits,bossCap}:null
    if(wound(g,v,damage,'p',squash||mine?'blast':'ash',owner,false,receipt)>0)landed=true
    if(doom&&level>=2)doomAfterHit(g,v,owner,receipt)
  }
  if(line){
    g.zones=g.zones.filter(a=>a.kind!=='ice'||Math.abs(a.y-y)>rows)
    if(level>=3)for(let row=Math.max(0,y-1);row<=Math.min(ROWS-1,y+1);row++){
      const fire=g.zones.find(a=>a.kind==='fireLine'&&a.y===row)
      const data={kind:'fireLine',x,y:row,end:g.tick+5*HZ,next:g.tick+HZ/2,owner:origin(owner)}
      if(fire)Object.assign(fire,data)
      else g.zones.push(data)
    }
  }
  if(doom&&!level)zone(g,'crater',x,y,180*HZ)
  if(key==='cherry'&&level>=3&&!secondary)job(g,'promotion',Math.round(.55*HZ),{effect:'cherry',x,y,owner:origin(owner)})
  if(squash&&level>=2&&landed)quake(g,{x:Math.round(x),y},1,1.5,2,combo)
  emit(g,'blast',x,y,{key,level,uid:owner?.uid,...(secondary?{secondary:true}:{}),...(combo?{index:combo.index}:{})})
}
// AdventureDoomBlast._hit 与 _enqueue_death 共用于主爆、十字和邻格。
// 只在真实阵亡时排下一跳，护卫代死从护卫脚点点燃。分帧队列避免递归爆栈。
function doomAfterHit(g,v,owner,receipt){
  if(receipt?.casualty&&owner.level>=3){
    const victim=receipt.casualty===v.uid?v:g.units.find(q=>q.uid===receipt.casualty)
    if(victim)job(g,'promotion',1,{effect:'doom',x:Math.round(victim.x),y:victim.y,owner:origin(owner)})
  }
  if(v.hp<=0||v.side!=='z'||CARDS[v.key].boss||CARDS[v.key].fort)return
  v.fragile=100;v.degrade=Math.max(v.degrade||0,.3)
  v.fearUntil=g.tick+5*HZ
  burn(g,v,owner,5)
}
function doomWave(g,x,y,owner,cross){
  const hits=new Set()
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    const dx=Math.abs(Math.round(v.x)-x),dy=laneGap(v,y)
    if(cross?dx&&dy:dx>1||dy>1)continue
    if(v.side==='p'&&v.ladder){removeLadder(v);continue}
    if(!hostile(g,v,'all')||v.key==='grave')continue
    const receipt={target:v.uid,bossCap:90,hits}
    wound(g,v,900,'p','ash',owner,false,receipt)
    doomAfterHit(g,v,owner,receipt)
  }
}
// AdventureSquashAttack._run_king 每次起落独立取活体名单，六次小砸替代母株整砸。
function squashDrop(g,combo){
  const {x,y,owner,index,used}=combo
  const cells=[],occupied=[]
  for(let yy=Math.max(0,y-1);yy<=Math.min(ROWS-1,y+1);yy++)for(let xx=Math.max(0,x-1);xx<=Math.min(COLS-1,x+1);xx++){
    const id=yy*COLS+xx
    cells.push(id)
    if(g.units.some(v=>v.key!=='grave'&&Math.round(v.x)===xx&&coversLane(v,yy)&&hostile(g,v)))occupied.push(id)
  }
  if(!cells.length)return
  let pool=occupied.length?occupied:cells
  const fresh=pool.filter(id=>!used.includes(id))
  if(fresh.length)pool=fresh
  const id=pool[roll(g,owner,pool.length)],xx=id%COLS,yy=Math.floor(id/COLS)
  used.push(id)
  emit(g,'squashFall',xx,yy,{key:'squash',uid:owner.uid,level:owner.level,index,duration:4})
  job(g,'promotion',4,{effect:'squash',x:xx,y:yy,owner,combo})
}
function quake(g,point,radius,distance,seconds,combo,final=false){
  around(g,point,v=>{
    if(v.side!=='z'||v.key==='grave'||v.key==='loom'||Math.abs(Math.round(v.x)-point.x)>radius)return
    knock(g,v,distance,7,true)
    const dt=hardTime(g,v,seconds*HZ)
    if(!dt)return
    // 余震只继承本轮震撼的剩余时间，不能把外部冰冻或六次震撼相加。
    const carry=final&&combo?Math.max(0,Math.min(combo.shock[v.uid]||0,v.stun||0)-g.tick):0
    v.stun=Math.max(v.stun||0,g.tick+dt+carry)
    if(!final&&combo)combo.shock[v.uid]=g.tick+dt
  },radius+.5,radius)
  if(final)emit(g,'quake',point.x,point.y,{key:'squash',level:4,uid:combo?.owner.uid,radius})
}
// 触控 Plant::DoSquish。车辆/重锤压中已发动的灰烬时立刻兑现，不吃掉这张牌的效果。
export function crushedAsh(g,u){
  if(u.asleep||u.iceShell>0||u.type!=='p')return false
  switch(u.key){
    case 'mine':
      if(!u.armed&&!u.rising&&g.tick<u.cd)return false
      blast(g,u.x,u.y,u.key,u);break
    case 'cherry':case 'pepper':case 'doom':blast(g,u.x,u.y,u.key,u);break
    case 'freeze':blizzard(g,u);break
    default:return false
  }
  vanish(g,u)
  return true
}

// 1.3 adventure_zombie_wind_gust.gd。飞行目标四格，步行两格，0.35 秒线性位移。
function gust(g,u){
  if(u.blown)return
  u.blown=true
  if(u.level>=3)for(const key of g.p.deck)if(key!=='blover'&&g.p.cd[key]>g.tick)g.p.cd[key]=Math.max(g.tick,g.p.cd[key]-5*HZ)
  for(const v of g.units){
    const d=CARDS[v.key]
    if(!hostile(g,v,'all')||fixed(v)||v.burrow||v.jump||v.stone||v.dropping||v.aboard||
        v.embedded||v.travel>g.tick||v.climbing>g.tick||v.key==='loom'||v.key==='fusion'||v.x>=COLS)continue
    const flying=v.air||d.hover
    const tx=v.x+pushAllowance(v,(flying?4:2)+(u.level?1:0)+(u.level===4?3:0)),windExit=!!(flying&&tx>=COLS)
    cancelBounce(v)
    v.biting=0
    v.shift={start:g.tick,end:g.tick+7,ax:v.x,tx:windExit?COLS+.35:Math.min(COLS-.06,tx),windExit,solar:!u.echo&&u.level>=2}
  }
  emit(g,'gust',u.x,u.y,{key:u.key,uid:u.uid})
}

function blizzard(g,u){
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(!hostile(g,v,'all')||fixed(v))continue
    const cold=v.slow>g.tick||v.frozenUntil>g.tick
    const extra=u.level>=2?2*HZ:0
    const eligible=!v.jump&&!(v.landingUntil>g.tick)&&!v.bomb&&canFreeze(v)
    slow(g,v,20*HZ+extra*(eligible?2:1))
    if(extra&&v.slow>g.tick)v.deepCold=true
    if(eligible&&v.slow>g.tick){
      freeze(g,v,(cold?60+roll(g,u,21):80+roll(g,u,41))+extra)
      if(u.level>=3)g.suspendWave=Math.max(g.suspendWave||0,v.stun||0)
      if(v.stun>g.tick)wound(g,v,20,'p','under',u)
    }
    // 冻原在基础冻伤后独立命中，Real 只穿二类防具，脆弱不回溯加成本次冻伤。
    if(u.level===4&&v.hp>0){
      wound(g,v,Math.round(.3*bodyMax(v)),'p','under',u)
      if(v.hp>0)v.fragile=Math.min(100,(v.fragile||0)+50)
    }
  }
  emit(g,'freeze',u.x,u.y,{key:u.key,level:u.level,uid:u.uid})
}

function magnetCandidate(g,u){
  let candidate,best=Infinity
  for(const v of g.units){
    if(v.hp<=0||!u.level&&Math.abs(v.y-u.y)>2)continue
    if(!v.ladder){
      if(!CARDS[v.key].metal||v.lost||!hostile(g,v,hasSpring(v)?'all':'underground'))continue
      if((v.key==='pogo'||v.key==='coaster')&&!hasSpring(v))continue
      if(v.key==='rocket'&&v.helmet!==2||v.key==='jack'&&v.bomb)continue
    }
    const dx=Math.abs(v.x-u.x),dy=v.y-u.y
    const radius=v.action==='atk'&&v.end>g.tick?320:270
    if(!u.level&&squareDist(Math.max(0,dx-.26),Math.max(0,Math.abs(dy-.2)-.4))>radius**2)continue
    const score=Math.sqrt(squareDist(dx,dy))+80*Math.abs(dy)
    // 1.3 先取尚在敌人身上的铁器，再回收已经架设的梯子。
    if(!candidate||candidate.ladder&&!v.ladder||!!candidate.ladder===!!v.ladder&&score<best){candidate=v;best=score}
  }
  return candidate
}
function magnet(g,u){
  const total=u.level===4?13:u.level>=2?3:1
  let count=0,armor=0
  const iron=[]
  for(;count<total;count++){
    const v=magnetCandidate(g,u)
    if(!v)break
    const item=v.ladder?'ladder':v.key
    const durability=v.ladder?v.ladderHp||0:item==='digger'?0:v.armor||0
    const stages=(item==='rocket'?CARDS.bucket:CARDS[item]).armorStages
    const wear=durability&&stages?stages.reduce((n,h)=>n+(durability<=h),0):0
    if(v.ladder)removeLadder(v)
    else if(!disarm(g,v))break
    armor+=durability
    iron.push([item,wear,v.x,v.y])
    emit(g,'pull',u.x,u.y,{uid:u.uid,ax:v.x,ay:v.y,key:v.key})
  }
  if(!count){delete u.iron;delete u.ironAt;u.cd=g.tick+1;return}
  u.iron=iron;u.ironAt=g.tick
  pose(g,u,'atk',42)
  u.cd=g.tick+(15+(u.level===4?count-1:0))*HZ
  if(u.level>=3&&armor){u.metalGift=armor;u.digestEnd=u.cd}
}
function near(g,u,reach,back,mode='ground',test=null){
  let result,min=Infinity
  for(const v of g.units){
    if(!coversLane(v,u.y)||!hostile(g,v,mode)||v.x-u.x>reach||u.x-v.x>back||test&&!test(v))continue
    const gap=Math.abs(v.x-u.x)
    if(gap<min){min=gap;result=v}
  }
  return result
}

const rolling=v=>!fixed(v)&&!v.air&&!CARDS[v.key].hover
const grounded=v=>!v.air&&!fixed(v)&&!CARDS[v.key].hover&&!guardedMine(v)
const solid=v=>!fixed(v)
function spikeHit(g,u,v,rank,count,proc,points){
  if(v.steel||v.key==='punch'&&v.embedded){
    if(v.key==='punch')disarm(g,v)
    else wound(g,v,Math.max(v.hp,1800),'p','tire',u)
    if(u.key==='rock')wound(g,u,50,'z','crush',v)
    else vanish(g,u)
    emit(g,'tire',v.x,v.y,{key:v.key})
    return
  }
  const lost=proc&&rank>=3?Math.max(0,bodyMax(v)-v.hp+(v.armor||0)):0
  const multiplier=rank?stat(u.key==='rock'?{key:'spike',level:rank}:u,'damage'):1
  const damage=20*multiplier*(1+Math.min(5,count))+Math.floor(.05*lost)
  if(points?.length<4)points.push([v.x,v.y])
  const receipt=proc&&rank>=2?{target:v.uid}:null
  wound(g,v,Math.round(damage),'p','under',u,false,receipt)
  const recipient=receipt?.recipient&&byId(g,receipt.recipient)
  if(recipient)knock(g,recipient,12/80)
}
function caltrop(g,u){
  const rank=u.key==='rock'?u.baseLevel:u.level
  const points=rank?[]:null
  const count=rank===4?g.units.filter(v=>coversLane(v,u.y)&&Math.abs(v.x-u.x)<=57.5/80&&hostile(g,v)&&rolling(v)).length:0
  for(let i=0,n=g.units.length;i<n&&u.hp>0;i++){
    const v=g.units[i]
    if(!coversLane(v,u.y)||Math.abs(v.x-u.x)>57.5/80||!hostile(g,v)||!rolling(v))continue
    spikeHit(g,u,v,rank,count,true,points)
  }
  if(points?.length)emit(g,'spikePulse',u.x,u.y,{key:u.key,uid:u.uid,level:rank,targets:points,count:Math.min(5,count)})
}
// 在所有僵尸移动前读同一张接触面，避免植物与僵尸入场先后改变减速时长。
// 只借用移动专用的半速通道，啃咬、读条和技能动画保持原速。
export function rockBeds(g){
  const t=g.tick
  let live=false
  for(let i=0,n=g.units.length;i<n;i++){
    const u=g.units[i]
    if(u.key!=='rock'||!u.level||u.echo||u.hp<=0)continue
    live=true
    if(u.born>t||u.iceShell>0||u.stun>t||u.travel>t||u.hold>t||u.ladderMute||u.disarmUntil>t)continue
    const reach=57.5/80+(u.level>=3?1:0)
    let targets
    for(const v of g.units){
      if(!coversLane(v,u.y)||Math.abs(v.x-u.x)>reach||!hostile(g,v)||!rolling(v)||v.jump)continue
      ;(targets??=[]).push(v)
    }
    if(!targets){delete u.rockGuests;continue}
    const guests=u.rockGuests??={}
    const active=u.rockAt===t-1
    const before=active?u.rockPhase:0
    const rate=attackRate(g,u)*(u.chariotUntil>t?2:1)
    const after=before+(active?Math.round(rate*100):0)
    u.rockAt=t;u.rockPhase=after%(100*HZ)
    const frequency=u.level===4?8:4,unit=100*HZ/frequency
    // 一转保留 9、16 两个原动画标记。高转每秒四刺/八刺中只选两刺触发底座特效。
    const pulse=u.level===1?(before<900&&after>=900||before<1600&&after>=1600)
      :Math.floor(before/unit)<Math.floor(after/unit)
    const proc=pulse&&(u.level===1||Math.floor(after/unit)%(frequency/2)===1)
    if(!active||u.action!=='atk'||u.end<=t)pose(g,u,'atk',Math.ceil(HZ/rate))
    const rank=u.baseLevel||0,count=rank===4?targets.length:0
    let points
    for(const v of targets){
      if(u.hp<=0)break
      let guest=guests[v.uid]
      const entered=guest?.seen!==t-1
      if(entered)guest=guests[v.uid]={entered:t}
      guest.seen=t
      if(!vehicle(v)&&v.key!=='loom')v.graveSlow=Math.max(v.graveSlow||0,t+1)
      if(entered)spikeHit(g,u,v,rank,count,false,points??=[])
      if(pulse&&u.hp>0&&v.hp>0)spikeHit(g,u,v,rank,count,proc,points??=[])
      if(u.level===4&&t-guest.entered>=HZ&&!(v.rockBindUntil>t)&&stun(g,v,2*HZ))v.rockBindUntil=t+5*HZ
    }
    for(const id in guests)if(guests[id].seen!==t)delete guests[id]
    if(points?.length)emit(g,'spikePulse',u.x,u.y,{key:u.key,uid:u.uid,level:u.level,targets:points,count:Math.min(5,count)})
  }
  if(!live)delete g.rockBeds
}
// 触控 Zombie::EatPlant：允许进入啃咬动作，但不能把已经起身的地雷或已发动的灰烬吃掉。
export function biteProtected(g,v){
  if(v.type!=='p'||v.asleep||v.shell>0||v.iceShell>0)return false
  switch(v.key){
    case 'mine':return !!(v.rising||v.armed||g.tick>=v.cd)
    case 'blover':gust(g,v);return true
    case 'squash':return !!v.bomb
    case 'iceberg':case 'freeze':case 'doom':case 'cherry':case 'pepper':return true
    default:return false
  }
}
// 物理接触与植物的出手钟解耦。在僵尸先行动、双方同帧接触、已在啃咬等情况下仍然触雷。
export function stepOnMine(g,u,v){
  if(u.hp<=0||u.iceShell>0||u.asleep||u.travel>g.tick||u.disarmUntil>g.tick||u.ladderMute||!coversLane(v,u.y))return false
  if(!u.armed&&!(u.rising&&g.tick>=u.cd))return false
  if(!hostile(g,v,'underground')||!tripsMine(g,v,u.x,u.y))return false
  u.armed=true;u.rising=false
  blast(g,u.x,u.y,'mine',u)
  vanish(g,u)
  return true
}
function contact(g,u){
  const t=g.tick,k=u.key
  if(k==='mine'){
    if(!u.rising&&!u.armed){
      u.rising=true;u.cd=t+30
      pose(g,u,'rise',30)
      return
    }
    u.rising=false;u.armed=true
    for(const v of g.units)if(stepOnMine(g,u,v))break
    return
  }
  if(k==='spike'||k==='rock'){
    if(!near(g,u,57.5/80,57.5/80,'ground',rolling))return
    // 动作帧按场景 TimeScale 映射到同一秒内，王的两刺各自重新读取接触名单。
    const rate=attackRate(g,u)
    const duration=Math.max(1,Math.round(20/rate))
    pose(g,u,'atk',duration);u.cd=t+duration
    for(const step of k==='spike'?[12]:[9,16])job(g,'caltrop',Math.max(1,Math.ceil(step/rate)),{uid:u.uid,plant:true})
    return
  }
  if(k==='squash'){
    if(u.bomb)return
    const q=near(g,u,1.48,1.48,'ground',solid)
    if(!q)return
    u.bomb=true;u.face=q.x>u.x?1:-1
    u.inv=t+76;u.cd=t+76
    pose(g,u,'atk',76)
    // look 0.8333 + jumpup 第 0.5417 秒复核目标。进入 jumpdown 第 0.125 秒才伤害。
    job(g,'squashAim',37,{uid:u.uid,plant:true,x:q.x,y:u.y})
    return
  }
  if(!near(g,u,1.48,.27))return
  pose(g,u,'atk',21);u.cd=t+21
  job(g,'bite',15,{uid:u.uid,plant:true})
}

function bite(g,u) {
  const first=near(g,u,1.48,.27)
  if(!first||first.inv>g.tick)return
  let kills=0
  const targets=u.level?[]:null
  const eat=v=>{
    if(v.inv>g.tick||!hostile(g,v))return
    if(targets?.length<8)targets.push([v.x,v.y])
    if(fixed(v)||v.key==='fusion'||v.key==='loom'||u.level!==4&&['giant','neongiant','atlas'].includes(v.key)){
      wound(g,v,40,'p','pierce',u)
      return
    }
    wound(g,v,1000000,'p','devour',u)
    if(v.hp<=0)kills++
  }
  if(u.level>=2)around(g,{x:Math.round(first.x),y:first.y},eat,1.49,1)
  else eat(first)
  if(kills){
    const duration=Math.max(1,((u.level?20:40)-(u.level===4?kills:0))*HZ)
    u.chew=u.cd=g.tick+duration
    pose(g,u,'chew',duration)
  }
  if(u.level>=3)for(const v of g.units){
    const column=Math.round(v.x)-u.x
    if(column<1||column>3||Math.round(v.x)>=COLS||laneGap(v,u.y)>1||!hostile(g,v))continue
    if(knock(g,v,2,9,true))job(g,'promotion',9,{effect:'impact',uid:v.uid,owner:origin(u),tx:v.shift.tx})
  }
  emit(g,'munch',u.x,u.y,{key:u.key,uid:u.uid,level:u.level,targets})
}
// 逆时草在施法帧冻结名单。后出兵者、墓碑、设施、尚未入场者不加入。
// 5.5 秒切到回场点，8 秒释放。复原本体，不修护甲，不重置投掷次数或召唤名额。
function warp(g,u) {
  const list=[]
  for(const v of g.units){
    const d=CARDS[v.key]
    if(!hostile(g,v,'all')||fixed(v)||d.enemy||v.echo||v.key==='fusion'||v.key==='loom')continue
    list.push(v.uid)
    v.warpUntil=v.born=g.tick+160
    cancelBounce(v)
    v.jump=null;v.bomb=false;v.travel=0
    if(v.cd>g.tick)v.cd+=160
    if(v.fuse>g.tick)v.fuse+=160
  }
  if(u.level>=2)restorePlants(g,u)
  if(u.level>=3){
    for(const key of g.p.deck)if(key!=='thyme')g.p.cd[key]=g.tick
    g.p.usedSigns=0;g.p.chosen=-1;g.p.ability=g.tick
  }
  job(g,'warpReturn',110,{list,level:u.level})
  pose(g,u,'atk',142)
  u.expires=u.cd=g.tick+142
  emit(g,'warp',u.x,u.y,{uid:u.uid,key:u.key})
}
function returnWarp(g,list,level){
  const rows=new Set()
  for(const id of list){
    const v=byId(g,id)
    if(!v||v.warpUntil!==g.tick+50)continue
    v.x=COLS-.75-(v.stone?.75:0)
    v.stun=v.stall=v.slow=v.hold=v.butterUntil=0
    // AdventurePlantNegativeEffects.purge_for_time_warp 清临时负面，不移除永久蒜毒。
    for(const k of ['burn','fearUntil','frozenUntil','deepCold','icePoints','beanLeft','beanCarry','beanLevel','beanPaid','disarmUntil','shift'])delete v[k]
    v.hp=Math.max(v.hp,bodyMax(v)+(v.armor||0))
    let returning=v
    if(level===4){
      const imp=summoned(g,'imp',v.x,v.y,50)
      if(imp){vanish(g,v);imp.warpUntil=v.warpUntil;returning=imp}
    }
    if(level)returning.warpSlow=g.tick+50+8*HZ
    rows.add(v.y)
  }
  for(const y of rows)emit(g,'return',COLS-.75,y,{key:'thyme'})
}

export function special(g,u){
  switch(u.key){
    case 'cherry':case 'pepper':case 'doom':blast(g,u.x,u.y,u.key,u);vanish(g,u);return
    case 'freeze':blizzard(g,u);vanish(g,u);return
    case 'blover':gust(g,u);return
    case 'gravebuster':{
      const v=byId(g,u.eat)
      const x=u.x,y=u.y
      if(v&&v.x===x&&v.y===y){
        if(v.key==='grave')wound(g,v,10000,'p','devour',u)
        else if(u.level>=3&&v.type==='p'&&v!==u){
          vanish(g,v)
          drop(g,'p',2*stat(v,'sun_cost',CARDS[v.key].cost),x,y,u.uid)
        }
        if(v.hp<=0){
          if(u.level)emit(g,'digest',x,y,{key:'gravebuster',uid:u.uid,level:u.level,diet:v.key==='grave'?'grave':'plant'})
          if(!u.echo&&u.level>=2)drop(g,'p',125,x,y,u.uid)
          if(!u.echo&&u.level===4)job(g,'promotion',1,{effect:'living',x,y,seed:roll(g,u,100000)})
        }
      }
      vanish(g,u);return
    }
    case 'magnet':magnet(g,u);return
    case 'mine':case 'squash':case 'spike':case 'rock':case 'bite':contact(g,u);return
    case 'thyme':warp(g,u);return
  }
}
export function specialJob(g,a,u){
  switch(a.kind){
    case 'promotion':return promotionJob(g,a)
    case 'warpReturn':returnWarp(g,a.list,a.level);return true
    case 'caltrop':if(u)caltrop(g,u);return true
    case 'bite':if(u)bite(g,u);return true
    case 'squashAim':
      if(u){
        if(u.level>=3){
          const combo={x:u.x,y:u.y,owner:origin(u),index:0,used:[],shock:{}}
          vanish(g,u)
          squashDrop(g,combo)
          return true
        }
        const next=near(g,u,1.48,1.48,'ground',solid)
        u.landing=next?next.x-18/80:a.x
        job(g,'squashHit',13,{uid:u.uid,plant:true,x:u.landing,y:a.y})
      }
      return true
    case 'squashHit':
      if(u){
        blast(g,a.x,a.y,'squash',u)
        u.expires=g.tick+26
      }
      return true
  }
  return false
}

function promotionJob(g,a){
  const {x,y,owner}=a
  switch(a.effect){
    case 'impact':{
      const v=byId(g,a.uid)
      if(v&&v.side==='z'&&(a.tx==null||v.shift?.end===g.tick&&v.shift.tx===a.tx||!v.shift&&v.x===a.tx)){
        // 原生落地回调随位移取消，不会追着被改道的单位补一次爆炸。
        if(v.shift)v.x=v.shift.tx
        wound(g,v,900,'p','pierce',owner)
        emit(g,'impact',v.x,v.y,{key:'bite',uid:v.uid})
      }
      return true
    }
    case 'puff':sprout(g,'puff',x,y,a.level);return true
    case 'living':{
      const choices=Object.keys(units).filter(k=>units[k].mode==='book'&&!CARDS[k].quick&&!CARDS[k].requires&&!(g.sudden&&CARDS[k].producer))
      if(choices.length&&sprout(g,choices[a.seed%choices.length],x,y,4))
        emit(g,'digest',x,y,{key:'gravebuster',level:4,diet:'living'})
      return true
    }
    case 'squashDrop':squashDrop(g,a.combo);return true
    case 'squash':case 'cherry':{
      const combo=a.combo
      blast(g,x,y,a.effect,owner,true,combo)
      if(combo){
        if(++combo.index<6)job(g,'promotion',1,{effect:'squashDrop',combo})
        else if(combo.owner.level===4)job(g,'promotion',1,{effect:'quake',x:combo.x,y:combo.y,combo})
      }
      return true
    }
    case 'quake':quake(g,a,2,1,3,a.combo,true);return true
    case 'doom':
      doomWave(g,x,y,owner,true)
      if(owner.level===4)doomWave(g,x,y,owner,false)
      emit(g,'blast',x,y,{key:'doom',level:owner.level,uid:owner.uid,secondary:true})
      return true
    case 'reed':
      discharge(g,{x,y,...owner},null,a.onlyUnits,true)
      return true
    default:return statusJob(g,a)
  }
}

// Each discharge has a private visited set. Forks commit their targets before
// queuing the next hop so JSON snapshot/restore cannot duplicate a target.
export function discharge(g,u,a=null,onlyUnits=false,repeat=false){
  const owner=a?.owner||(u&&origin(u))
  const level=owner?.level||0
  const nodes=a?.nodes||[a||u],visited=a?.visited||[],next=[]
  const chain=a?.depth||0
  if(a)repeat=!!a.repeat
  if(!a){
    onlyUnits ||= hasTroops(g,u)
    if(level&&!repeat)job(g,'promotion',Math.ceil(.12*HZ),{effect:'reed',x:u.x,y:u.y,owner,onlyUnits})
  }
  const count=a?level===4?2:1:level>=3?2:1
  for(const node of nodes)for(let i=0;i<count;i++){
    const {x,y}=node
    let q,best=Infinity
    for(const v of g.units){
      if(onlyUnits&&v.key==='grave'||visited.includes(v.uid))continue
      if(laneGap(v,y)>1||!(v.iceShell>0&&attackable(g,v)||hostile(g,v)))continue
      if(a&&fixed(v))continue
      if(a?Math.abs(v.x-x)>1:v.x<x-.25)continue
      const d=squareDist(v.x-x,laneGap(v,y))
      if(d<best){best=d;q=v}
    }
    if(!a&&!onlyUnits){
      let row=-1
      for(let r=Math.max(y-1,0);r<=Math.min(ROWS-1,y+1);r++){
        if(g.targets[r]<=0||visited.includes(-1-r))continue
        const d=squareDist(COLS-x,r-y)
        if(d<best){row=r;best=d}
      }
      if(row>=0){
        emit(g,'bolt',x,y,{ax:COLS,ay:row,key:'reed',uid:owner?.uid,level,chain,repeat})
        target(g,row,CARDS.reed.damage,owner)
        visited.push(-1-row);next.push({x:COLS,y:row})
        continue
      }
    }
    if(!q)break
    visited.push(q.uid)
    const at={x:q.x,y:nearestLane(q,y),uid:q.uid,troop:q.key!=='grave'&&q.key!=='barrier'}
    next.push(at)
    emit(g,'bolt',x,y,{ax:q.x,ay:at.y,key:'reed',uid:owner?.uid,level,chain,repeat})
    wound(g,q,CARDS.reed.damage,'p','under',owner)
  }
  // LightningReedAttack finishes the entire direct layer before resolving
  // splash. A splash must never steal the second direct hit or recurse.
  if(level>=2)for(const impact of next){
    if(!impact.troop)continue
    around(g,impact,v=>{
      if(v.uid!==impact.uid&&v.key!=='grave'&&hostile(g,v)&&squareDist(v.x-impact.x,v.y-impact.y)<=96**2)
        wound(g,v,Math.round(CARDS.reed.damage*.3),'p','under',owner)
    },1.2,1)
  }
  const depth=chain+1
  if(next.length&&depth<4)job(g,'reedArc',2,{nodes:next,visited,owner,depth,repeat})
}

// snapdragon_flame.gd 每列间隔 0.2 秒，共用一次真实承伤名单。离场后火焰仍继续推进。
export function breathe(g,x,y,seen=null,onlyUnits=false,owner,band=seen?1:0){
  const level=owner?.level||0,columns=level?4:2
  const src={key:'snap',x,y,level},hits=new Set(seen)
  onlyUnits ||= hasTroops(g,src)
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(onlyUnits&&v.key==='grave')continue
    if(!nearHeat(src,v)||v.x>x+band+1.24||v.x<x+band-.24||hits.has(v.uid))continue
    if(v.iceShell>0){crackIce(g,v,3000);hits.add(v.uid);continue}
    if(!hostile(g,v,'air'))continue
    ignite(v)
    let damage=CARDS.snap.damage*(level>=2&&v.armor>0?2:1)
    if(level>=3)damage=Math.round(damage*1.15)
    if(level===4)damage=Math.round(damage*1.35)
    const execute=level>=3&&!fixed(v)&&!CARDS[v.key].boss&&!CARDS[v.key].fort&&
      v.hp-(v.armor||0)<bodyMax(v)*.2
    wound(g,v,damage,'p',execute?'snapExecute':level===4?'bypass':'direct',owner,false,{target:v.uid,hits})
    hits.add(v.uid)
    if(execute&&v.hp<=0)emit(g,'burn',v.x,v.y,{key:'snap',uid:v.uid})
  }
  if(!seen)emit(g,'snap',x,y,{key:'snap',level,uid:owner?.uid,columns,palette:level===4?3:level>=2?1:0,delay:4})
  if(band+1<columns)job(g,'flame',4,{x,y,hit:[...hits],onlyUnits,owner:owner&&origin(owner),band:band+1})
}
