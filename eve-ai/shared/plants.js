// 植物逻辑只依赖对局快照。20 Hz 下以原动画标记越过的第一帧作为离手时刻，
// 已离手的弹道、连锁、火焰不依附施法者。未离手的动作与原植物 uid 绑定。
import {coversLane,laneGap} from './lanes.js'
import {CARDS, COLS, ROWS, TICK_RATE as HZ, vehicle} from './cards.js'
import {byId, crackIce, emit, job, pose, vanish, wound} from './field.js'
import {startIce,finishIce,endurian,iceEligible} from './touch-plants.js'
import {frostPlots} from './path-plants-ice.js'
import {mature, produce, roll, wake} from './plant-placement.js'
import {breathe, discharge, hostile, rockBeds, special, specialJob} from './plant-effects.js'
import {fire, foe, lob, starAim} from './plant-flight.js'
import {byPokra,focusFor,inFan,inMist,locked,nearHeat,troop} from './aim.js'
import {attackRate,knock} from './promotion-status.js'
import {launchLob, extraShots, extraAim, laser, laserClock, chargeBonus, chargeDuration, launchSeeds} from './promotion-volley.js'
import {attackJob} from './promotion-flight.js'
import {raidTarget} from './promotion-corn.js'
export {afterPlant, plantPriceError, plantSpotError} from './plant-placement.js'
export {umbrellaBlock} from './plant-effects.js'
export {lob, projectileTurn} from './plant-flight.js'

// 各数组按「动作持续帧数、离手帧...」排列。普通植物的动作按场景 TimeScale
// 计算，冒险版植物按脚本原始 30 FPS 事件计算。连射计时均从本轮起点算。
const clocks={
  pea:[14,7],snow:[12,6],repeat:[20,6,14],gatling:[22,7,10,14,17],three:[10,5],
  puff:[10,8],fume:[25,9],scaredy:[12,7],gloom:[45,14,20,27,34],
  cactus:[10,5],star:[14,9],cabbage:[31,10],corn:[28,9],melon:[31,10],winter:[31,10],
  reed:[20,3],boom:[27,14],electric:[48,26],dandelion:[44,21],snap:[28,13],
  citron:[26,6],magic:[26,10],pomegranate:[40,19,20,21,23,24,25],
  pepperpult:[40,9],sap:[54,14],apple:[32,16]
}
const high=[8,4]
const gatlingBurst=[null,[22,7,8,10,11,13,14,16,17],[22,3,4,6,7,8,10,11,12,14,15,16,17]]
const doubleMist=[45,14,17,20,23,25,28,31,34]
const jitter={reed:3,boom:3,electric:2,snap:3,pepperpult:3,sap:3,apple:5}
const lobbing=new Set(['cabbage','corn','melon','winter','pepperpult','sap','apple'])
const lockFirst=new Set(['pepperpult','sap','apple'])
const recheck=new Set(['dandelion','snap','pomegranate','pepperpult','sap','apple'])
const lanes=(y)=>y>=0&&y<ROWS

function front(g,u,y,mode='ground',reach=Infinity,onlyUnits=false,used){
  let q,best=Infinity
  for(const v of g.units){
    if(!coversLane(v,y)||v.x<u.x-.25||v.x>u.x+reach||!foe(g,v,mode)||used?.has(v.uid))continue
    if(v.key==='grave'&&(onlyUnits||!(u.level>=2)&&(u.key==='puff'||u.key==='fume')&&v.x-u.x>3))continue
    if(u.key==='sap'&&(v.side!=='z'||v.key==='grave'||vehicle(v)||CARDS[v.key].fixed))continue
    // 冒险版投手优先活动目标，只有后备目标时才砸固定设施。
    const rank=lockFirst.has(u.key)&&(v.key==='grave'||CARDS[v.key].fixed)?100:0
    if(v.x+rank<best){q=v;best=v.x+rank}
  }
  return q
}
const behind=(g,u)=>g.units.some(v=>coversLane(v,u.y)&&v.x<u.x-.25&&foe(g,v))
const hasFlag=(g,y)=>g.targets[y]>0
const detect=(g,u,row)=>front(g,u,row)||hasFlag(g,row)
function fears(g,u){
  return g.units.some(v=>laneGap(v,u.y)<=1&&Math.abs(v.x-u.x)<1.37&&
    (80*(v.x-u.x))**2+(100*laneGap(v,u.y))**2<=109**2&&
    hostile(g,v,'all')&&v.key!=='grave'&&!CARDS[v.key].fixed)
}

function onGuard(g,u){
  const t=g.tick
  if(u.key==='scaredy'){
    const hide=fears(g,u)
    if(!!u.scared!==hide){
      u.scared=hide
      pose(g,u,hide?'hide':'grow',hide?20:15)
      u.cd=t+15
    }
    return hide
  }
  if(u.key==='cactus'){
    const high=g.units.some(v=>v.air&&(u.level||coversLane(v,u.y)&&v.x>=u.x-.25)&&hostile(g,v,'air'))
    if(high!==!!u.high){
      u.high=high
      pose(g,u,high?'high':'low',high?24:20)
      u.cd=u.end
    }
  }
  if(u.key==='pepperpult'&&t>=(u.warmAt??u.born+6*HZ)){
    u.warmAt=t+6*HZ
    for(const v of g.units)if(v.iceShell>0&&laneGap(v,u.y)<=1&&Math.abs(v.x-u.x)<=1)crackIce(g,v,1000)
  }
  if(u.key==='citron'){
    const start=u.chargeStart??u.cd-8*HZ
    if(u.action==='atk'&&t>=u.end&&t<start)pose(g,u,'recovery',start-t)
    if(t>=start&&t<u.cd){
      // ChargedPlasmaWeapon updates the neighbors every .2 seconds.
      // Keep fractional progress even as a nearby family plant moves or dies.
      if(u.level===4&&!(u.chargeCheck>t)){
        u.chargeCheck=t+Math.ceil(.2*HZ)
        const duration=chargeDuration(g,u,attackRate(g,u))
        if(duration!==u.chargeTicks){
          u.cd=t+Math.ceil((u.cd-t)*duration/(u.chargeTicks||8*HZ))
          u.chargeTicks=duration
        }
      }
      if(u.action!=='charge'||u.end!==u.cd){
        u.action='charge';u.at=u.cd-(u.chargeTicks||8*HZ);u.end=u.cd
      }
    }
  }
  return false
}

// 苹果三路共用一次索敌结果。任何一路有僵尸，其他空路不单独装弹打靶。
function aimLobs(g,u,onlyUnits){
  const k=u.key,aim=[],spread=k==='apple'||k==='melon'&&u.level||k==='winter'&&u.level>=3?1:0
  for(let row=u.y-spread;row<=u.y+spread;row++){
    if(!lanes(row))continue
    const v=front(g,u,row,k==='sap'?'ground':'air',Infinity,onlyUnits)
    if(v)aim.push({row,uid:v.uid,x:v.x})
    else if(!onlyUnits&&k!=='sap'&&hasFlag(g,row))aim.push({row,uid:0})
  }
  if(!aim.length&&k==='corn'&&u.level>=2){
    const v=g.units.find(q=>raidTarget(g,q))
    if(v)aim.push({row:v.y,uid:v.uid,x:v.x})
  }
  return aim
}
function throwFruit(g,u,a){
  const k=u.key,mode=k==='sap'?'ground':'air'
  if(k==='melon'&&u.level||k==='winter'&&u.level>=3){
    // MelonVolley.build 的本行、上、下次序。跨行受击体只能被直接锁定一次，
    // 余行仍向主目标同列发射。每枚瓜保留自己的溅射和已提交的释放时刻。
    const only=a.focus===true,used=new Set()
    const rows=[u.y,u.y-1,u.y+1].filter(lanes)
    const pattern=rows.map(row=>{
      const v=front(g,u,row,'air',Infinity,only,used)
      if(v)used.add(v.uid)
      return v
    })
    const anchor=pattern.find(Boolean)?.x??a.aim.find(q=>q.uid)?.x??COLS-1
    for(let i=0;i<rows.length;i++){
      const row=rows[i]
      const v=pattern[i]||(!only&&hasFlag(g,row)?null:{x:anchor})
      launchLob(g,u,k,row,v,CARDS[k].damage,a.focus,lob,i)
    }
    return
  }
  // 空袭许可只属于粒弹。没有本行黄油目标时，改由粒弹兑现这次攻击。
  const localButter=u.butter&&(!(u.level>=2)||front(g,u,u.y,'air',Infinity,a.focus===true))
  const ammo=k==='corn'?(localButter?'butter':'kernel'):k
  const damage=ammo==='butter'?40:CARDS[k].damage||0
  for(const aim of a.aim){
    const row=aim.row
    let q=lockFirst.has(k)&&byId(g,aim.uid)
    if(k==='sap'){
      // 投出时选中离目标前方 0.33 格最近的地块。飞行中没有追踪。
      const point=q&&coversLane(q,row)&&foe(g,q)?q.x:aim.x
      const x=Math.min(COLS-1,Math.max(0,Math.round(point-.33)))
      lob(g,'p',ammo,u.x,row,{x},0,undefined,u.y,a.focus,u)
      continue
    }
    const onlyUnits=a.focus===true
    if(!q||!coversLane(q,row)||q.x<u.x-.25||!foe(g,q,mode)||onlyUnits&&q.key==='grave')
      q=front(g,u,row,mode,Infinity,onlyUnits)
    if(!q&&onlyUnits&&(!aim.uid||byId(g,aim.uid)?.key==='grave'))continue
    // 已蓄力而目标消失时，落向最后有效点。不可凭空转为打靶。
    if(!q&&aim.uid)q={uid:aim.uid,x:aim.x}
    if(!q&&!hasFlag(g,row))continue
    launchLob(g,u,ammo,row,q,damage,a.focus,lob)
  }
}
function choose(g,u,onlyUnits){
  const y=u.y,k=u.key
  if(lobbing.has(k)){
    const aim=aimLobs(g,u,onlyUnits)
    return aim.length?{aim}:null
  }
  switch(k){
    case 'magic':if(behind(g,u))return {dir:-1};break
    case 'star':return starAim(g,u,onlyUnits)
    case 'puff':case 'fume':
      // 对战旗靶在末格（下标 8），弹道仍抵达右侧的可视靶心。
      return front(g,u,y,'ground',u.level>=2?Infinity:(k==='puff'?249:350)/80)||
        (u.level>=2||k==='fume'&&COLS-1-u.x<=3)&&hasFlag(g,y)?{}:null
    case 'gloom':return g.units.some(v=>inMist(u,v)&&foe(g,v))?{}:null
    case 'pomegranate':return g.units.some(v=>inFan(u,v)&&foe(g,v))?{}:null
    case 'snap':return g.units.some(v=>nearHeat(u,v)&&foe(g,v,'air'))?{}:null
    case 'dandelion':
      // 先沿轮转次序找真实目标，三路都空才让种子飞向仍有旗靶的一路。
      for(let pass=0;pass<(onlyUnits?1:2);pass++)for(let i=0;i<3;i++){
        const n=((u.cursor||0)+i)%3,row=y+[0,1,-1][n]
        if(lanes(row)&&(pass?hasFlag(g,row):front(g,u,row,'jump',Infinity,onlyUnits)))return {row,cursor:(n+1)%3}
      }
      return null
    case 'reed':case 'electric':case 'three':
      for(let row=y-1;row<=y+1;row++){
        if(!lanes(row))continue
        if((row===y||k!=='electric')&&hasFlag(g,row)||front(g,u,row,k==='electric'?'air':'ground'))return {}
      }
      return null
    case 'citron':return front(g,u,y,'air')||hasFlag(g,y)?{}:null
    case 'boom':return front(g,u,y,'jump')||hasFlag(g,y)||u.level>=2&&behind(g,u)?{}:null
    case 'cactus':if(u.high)return {high:true};break
  }
  return detect(g,u,y)?{}:null
}

function arm(g,u,delay,detail) {
  job(g,'plantShot',delay,{plant:true,uid:u.uid,x:u.x,y:u.y,...detail})
}
function split(g,u){
  // 两颗头同用一个持续时钟，逢整拍分别索敌，0.25 秒后后头单独再查。
  const back=behind(g,u),ahead=!u.rearOnly&&detect(g,u,u.y)
  if(ahead||back){
    // 前后头各自记录最近一次原生 OneShot 请求。后头补射时仍可复原前头的收势。
    if(ahead)u.frontShot=g.tick
    if(back)u.rearShot=g.tick
    u.heads=(ahead?1:0)+(back?2:0)
    pose(g,u,'atk',10)
    if(ahead){
      arm(g,u,4,{dir:1})
      if(u.level)for(let i=1;i<=(u.level===4?5:u.level);i++)arm(g,u,4+i*2,{dir:1,index:i})
    }
    if(back)arm(g,u,4,{dir:-1})
  }
  u.cd=g.tick+Math.ceil((u.rearOnly?25-Math.floor(roll(g,u,15)/5):5)/attackRate(g,u))
  u.rearOnly=!u.rearOnly
}
function begin(g,u,a){
  const k=u.key,rate=attackRate(g,u)*(u.magicChain?2:1)
  let period=Math.max(1,CARDS[k].period-(k==='citron'&&u.level===4?chargeBonus(g,u)*6:0))
  let pulses
  if(k==='three'&&u.level){
    pulses=laserClock(u,period,rate)
    period=pulses.period
    a.interval=pulses.gap
  }
  if(u.prime){
    delete u.prime
    const wait=Math.ceil(roll(g,u,period*5/3+1)/5/rate)
    if(wait){u.cd=g.tick+wait;return}
  }
  const times=a.high?high:k==='gatling'&&u.level?gatlingBurst[u.level]:k==='gloom'&&u.level?doubleMist:clocks[k]
  if(k==='corn')u.butter=u.level!==4&&roll(g,u,4)===0&&(!(u.level>=2)||a.aim[0]?.row===u.y&&!!a.aim[0]?.uid)
  if(k==='magic'){u.face=a.dir||1;delete u.magicChain}
  if(a.cursor!==undefined&&!(k==='dandelion'&&u.level))u.cursor=a.cursor
  if(k==='pomegranate'&&u.level)a.extraSeeds=4+(u.level===4?(u.seeds||0):0)
  const charge=k==='melon'&&u.level===4?HZ:0
  pose(g,u,'atk',Math.ceil(times[0]/rate)+charge)
  if(k==='cactus'&&u.level)a.round=g.tick
  for(let i=1;i<times.length;i++)arm(g,u,Math.ceil(times[i]/rate)+charge,{...a,index:i-1})
  if(u.level&&k==='repeat'){
    // AttackReleaseClock.configure_extra inserts marks between both native peas.
    for(let i=1;i<=u.level;i++){
      const mark=times[1]+(times.at(-1)-times[1])*i/(u.level+1)
      arm(g,u,Math.ceil(mark/rate),{...a,index:i+1})
    }
  }else if(u.level)extraShots(g,u,a,times[1]/rate,arm,rate,pulses)
  u.cd=g.tick+Math.ceil((period-(jitter[k]?roll(g,u,jitter[k]+1):0))/rate)+charge
  if(k==='citron'){
    u.chargeTicks=chargeDuration(g,u,rate)
    u.chargeStart=u.cd-u.chargeTicks
    u.chargeCheck=u.chargeStart
  }
}

// 用整数相位累计每帧的发射份额。20 Hz 的裁判不能把 12/s 四舍五入成每两帧一发。
// 只在真实接敌帧推进，停止射击后不积攒欠发弹；本体沿原攻击动画循环。
function continuous(g,u,aim){
  const gun=u.key==='gatling',frequency=gun?12:8
  const rate=attackRate(g,u)*(u.chariotUntil>g.tick?2:1)
  const amount=Math.round(frequency*rate*100)
  let phase=(u.cadence??Math.max(0,HZ*100-amount))+amount
  if(u.action!=='atk'||u.end<=g.tick)pose(g,u,'atk',Math.ceil(clocks[u.key][0]/rate))
  while(phase>=HZ*100){
    phase-=HZ*100
    if(gun){
      fire(g,u,0,u.y,1,null,null,{barrel:u.level===4?-1:0})
      if(u.level===4)fire(g,u,1,u.y,1,null,null,{barrel:1})
      emit(g,'shot',u.x,u.y,{key:u.key,uid:u.uid,row:u.y,dir:1,i:0})
    }else{
      aim.x=u.x;aim.y=u.y
      release(g,u,aim)
    }
  }
  u.cadence=phase
}

const combo=[
  [18,36,8],[16,48,8,18],[14,56,8,18,30],[12,70,8,18,30,40],[10,43,18]
]
function pokra(g,u){
  const stage=u.nextCombo||0
  if(stage<4&&!g.units.some(v=>byPokra(u,v)&&foe(g,v))){u.cd=g.tick+2;return}
  const [length,frames,...marks]=combo[stage]
  u.combo=stage
  u.nextCombo=(stage+1)%5
  pose(g,u,'atk',length)
  const jab=stage!==4,focus=focusFor(g,{key:u.key,x:u.x,y:u.y,uid:u.uid,jab,level:u.level})
  for(const mark of marks){
    const tick=Math.ceil(mark*length/frames)
    arm(g,u,tick,{jab,focus,finish:stage===3&&u.level===4&&mark===marks[marks.length-1]})
    if(!jab&&u.level>=2)arm(g,u,tick+2,{jab:false,focus,index:1})
  }
  u.cd=g.tick+length+(stage===4&&!u.level?3*HZ:0)
}
function jab(g,u,onlyUnits,finish){
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(!byPokra(u,v)||!foe(g,v)||onlyUnits&&v.key==='grave')continue
    const receipt=finish&&g.tierAuras?{target:v.uid}:undefined
    if(wound(g,v,CARDS.pokra.damage,'p','direct',u,false,receipt)&&v.side==='z'&&v.key!=='loom'){
      v.stall=Math.max(v.stall||0,g.tick+2*HZ)
      if(finish)knock(g,receipt?.recipient?byId(g,receipt.recipient)||v:v,1)
    }
  }
}

// plant_053_heath_seeker.gd distributes slots over the three source release
// markers before quantizing to game ticks. Additional darts shorten the gap.
function dartMark(slot,total){
  if(slot===total)return Math.ceil(50/30*HZ)
  const group=Math.floor(slot*3/total),first=Math.ceil(group*total/3)
  const gap=Math.min(.01,2/30/Math.ceil(total/3))
  return Math.ceil(((22+2*group)/30+(slot-first)*gap)*HZ-1e-8)
}
function seeker(g,u){
  let i=u.darts||0
  const total=[9,12,12,13,26][u.level||0]
  if(i===total){vanish(g,u);return}
  const mark=n=>dartMark(n,total)
  const tick=mark(i)
  if(!i)u.focus=focusFor(g,u)
  else locked(g,u)
  while(mark(i)===tick)fire(g,u,i++,u.y,1,null,u.focus,{count:total})
  u.darts=i
  u.cd=g.tick+mark(i)-tick
  emit(g,'shot',u.x,u.y,{key:u.key,uid:u.uid,i})
}

export function plantFields(g){
  if(g.frostPlots)frostPlots(g,iceEligible)
  if(g.rockBeds)rockBeds(g)
}
export function plantTurn(g,u){
  if(u.asleep||u.iceShell>0||u.hp<=0)return
  const d=CARDS[u.key]
  if(u.key==='sunbean'||u.key==='rock'&&u.level&&!u.echo)return
  if(d.producer){if(!d.economy)produce(g,u);return}
  if(u.ladderMute||u.disarmUntil>g.tick)return
  if(u.key==='iceberg'){startIce(g,u);return}
  if(u.key==='endurian'){endurian(g,u);return}
  if(onGuard(g,u)||g.tick<u.cd)return
  if(u.key==='split'){split(g,u);return}
  if(u.key==='pokra'){pokra(g,u);return}
  if(u.key==='seeker'){seeker(g,u);return}
  if(!d.period){special(g,u);return}
  const focus=focusFor(g,u)
  const aim=choose(g,u,focus===true)
  if(aim){
    if(focus)aim.focus=focus
    if(u.key==='gatling'&&u.level>=3||u.key==='gloom'&&u.level===4)continuous(g,u,aim)
    else begin(g,u,aim)
  }
  else{
    if(u.cadence!=null)delete u.cadence
    if(u.hotBlood)u.hotBlood=0
    if(u.fumeStacks)u.fumeStacks=0
    if(recheck.has(u.key))u.cd=g.tick+3
  }
}

function release(g,u,a){
  const k=u.key
  if(u.x!==a.x||u.y!==a.y)return
  if(k==='scaredy'&&(u.scared||fears(g,u)))return
  if(k==='cactus'&&!!a.high!==!!u.high)return
  const onlyUnits=locked(g,a)
  if(lobbing.has(k))throwFruit(g,u,a)
  else if(k==='reed')discharge(g,u,null,onlyUnits)
  else if(k==='snap')breathe(g,u.x,u.y,null,onlyUnits,u)
  else if(k==='three'&&u.level)laser(g,u,onlyUnits,a.index,a.interval)
  else if(k==='dandelion'&&u.level)extraAim(g,u,a,fire)
  else if(k==='pomegranate'&&u.level)launchSeeds(g,u,a,fire)
  else if(k==='three'){
    for(let row=u.y-1;row<=u.y+1;row++)fire(g,u,0,row,1,null,a.focus)
  }else if(k==='gloom'){
    const hits=u.level&&g.tierAuras?new Set():undefined
    for(let i=0,n=g.units.length;i<n;i++){
      const v=g.units[i]
      if(!inMist(u,v)||!foe(g,v)||onlyUnits&&v.key==='grave')continue
      const receipt=hits?{hits,target:v.uid}:undefined
      if(wound(g,v,CARDS.gloom.damage,'p','pierce',u,false,receipt)&&u.level>=3){
        // 每轮八脉冲，各 0.1 格，未命中不可补推。
        const q=receipt?.recipient?byId(g,receipt.recipient):v
        if(q)knock(g,q,.1,1)
      }
    }
    emit(g,'fume',u.x,u.y,{key:k,uid:u.uid})
  }else if(a.jab)jab(g,u,onlyUnits,a.finish)
  else if(k==='pokra'&&u.level===4){
    for(let row=u.y-1;row<=u.y+1;row++)fire(g,u,a.index,row,1,null,a.focus)
  }
  else fire(g,u,a.index,a.row,a.dir,a.locks,a.focus,a)
  emit(g,'shot',u.x,u.y,{key:k,uid:u.uid,i:a.index||0,row:a.row??u.y,dir:a.dir||1})
}
export function spell(g,a){
  if(a.kind==='iceberg'){finishIce(g,a);return true}
  if(a.kind==='promotion'&&specialJob(g,a,null))return true
  if(a.kind==='promotionFlight')return attackJob(g,a)
  if(a.kind==='coffee'){wake(g,a.uid);return true}
  if(a.kind==='mature'){mature(g,byId(g,a.uid));return true}
  if(a.kind==='reedArc'){discharge(g,null,a);return true}
  if(a.kind==='flame'){breathe(g,a.x,a.y,a.hit,a.onlyUnits,a.owner,a.band);return true}
  if(a.kind==='warpReturn')return specialJob(g,a,null)
  if(!a.plant)return false
  const u=byId(g,a.uid)
  if(!u||u.asleep||u.travel>g.tick)return true
  if((u.disarmUntil>g.tick||u.ladderMute)&&!CARDS[u.key].producer){
    if(a.kind!=='plantShot'){a.t=g.tick+1;g.jobs.push(a)}
    return true
  }
  if(u.key==='electric'&&a.kind==='plantShot'&&(u.iceShell>0||u.stun>g.tick||u.dazzle>g.tick)){
    u.end=g.tick-1
    return true
  }
  if(u.iceShell>0||u.stun>g.tick||u.hold>g.tick){
    a.t=g.tick+1;g.jobs.push(a)
    return true
  }
  if(a.kind==='plantShot'){release(g,u,a);return true}
  return specialJob(g,a,u)
}
