import { CARDS, COLS, ROWS, TICK_RATE as Hz, vehicle } from './cards.js'
import { cap, emit, job, pose, summoned, zone } from './field.js'
import { sampleImp } from './imp-flight.js'
import { roll } from './zombie-placement.js'

// 对应 AttackComponentZombieNorm.attack_end。只关闭啃咬自己的动作，
// 不打断刚覆盖它的破报、换线、投掷等片段，也不影响投石车的同名 atk。
import { slowRate } from './promotion-control.js'
import { bodyMax } from './promotions.js'
export function endBite(g,u){
  if(u.tierPrey){
    if(u.level===4)u.tierDecay=(u.tierDecay||0)+Math.floor((g.tick-u.tierBiteAt)/4)
    delete u.tierPrey
  }
  const chewing=u.biting||u.action==='atk'&&u.bite!==undefined
  u.biting=0
  if(!chewing)return
  u.bite=0;u.garlic=0
  if(u.bitePause!==undefined)delete u.bitePause
  if(u.action==='atk'){
    u.action='idle'
    u.at=u.end=g.tick
  }
}

// History.local samples at .05 s. Equal-velocity runs with unchanged health share a
// segment, so a walking zombie contributes one record rather than 81 snapshots.
function sample(g,u){
  const t=g.tick,armor=u.armor||0,lost=+!!u.lost
  const a=u.trail??=[]
  while(a.length>1&&a[1][0]<=t-4*Hz)a.shift()
  const last=a[a.length-1]
  if(last&&last[2]===u.y&&last[3]===u.hp&&last[4]===armor&&last[5]===lost){
    const n=t-last[0],dx=u.x-last[1]
    if(n===1){last[6]=dx;return}
    if(Math.abs(dx-last[6]*n)<1e-9)return
  }
  const point=[t,u.x,u.y,u.hp,armor,lost,0]
  // A damaged bucket and a fresh cone can have the same remaining HP.
  // Store the actual 1.3 iron type for this one randomized loadout.
  if(u.key==='rocket')point.push(u.helmet||0)
  a.push(point)
}
function previous(a,t){
  let i=a.length-1
  while(i>0&&a[i][0]>t)i--
  return a[i]
}
const living=u=>u.side==='z'&&u.hp>0&&!u.echo&&u.key!=='grave'&&!u.dropping&&!u.stone&&!u.commander&&!CARDS[u.key].fort
const near=(u,x,y)=>Math.abs(Math.round(u.x)-Math.round(x))<=1&&Math.abs(u.y-y)<=1
function restore(u,a){
  u.hp=a[3];u.armor=a[4];u.lost=!!a[5]||((u.key==='pogo'||u.key==='coaster')&&!!u.spent)
  if(u.key==='loom')u.nextStall=Math.floor(100*(bodyMax(u)-u.hp)/bodyMax(u)/30)*30+30
  if(u.key==='rocket')u.helmet=u.armor?(a[7]??u.helmet):0
  if(u.key==='clockbucket'&&!u.armor)u.teeth=0
  if(CARDS[u.key].air)u.air=u.armor>0
  if(u.key==='punch')u.embedded=u.armor>0
}
export function rememberDeath(g,u){
  if(!u.trail?.length||u.side!=='z')return
  const queue=g.watchDead??=[]
  queue.push({key:u.key,level:u.level,t:g.tick,line:u.line||u.uid,x:u.x,y:u.y,trail:u.trail,
    helmet:u.helmet||0,spent:!!u.spent,thrown:u.thrown||false,reinforced:u.reinforced,whiteFire:u.whiteFire})
}
function rewind(g,u){
  const t=g.tick
  for(const v of g.units){
    if(!living(v)||!v.trail?.length||!near(v,u.x,u.y)||v.born>t)continue
    restore(v,previous(v.trail,t-4*Hz))
  }
  if(g.watchDead?.length){
    g.watchDead=g.watchDead.filter(a=>{
      if(a.t<t-3*Hz)return false
      if(a.line===(u.line||u.uid)||!near(a,u.x,u.y))return true
      if(g.units.some(v=>v.hp>0&&(v.line||v.uid)===a.line))return false
      const at=t-3*Hz,b=previous(a.trail,at)
      const v=summoned(g,a.key,b[1]+Math.max(0,at-b[0])*b[6],b[2],0,a.level)
      if(!v)return true
      v.line=a.line;v.trail=a.trail;v.spent=a.spent;v.thrown=a.thrown
      if(a.reinforced)v.reinforced=true
      if(a.whiteFire)v.whiteFire=true
      if(g.casualties)g.casualties=g.casualties.filter(rec=>rec.uid!==a.line)
      if(v.key==='rocket')v.helmet=a.helmet
      restore(v,b)
      if(v.key==='digger'&&v.lost)v.burrow=false
      // A resurrected watch must never open a second window for the same burst.
      if(v.key==='pocketwatch')v.spent=true
      emit(g,'revive',v.x,v.y,{key:v.key,uid:v.uid,ax:a.x,ay:a.y})
      return false
    })
  }
  emit(g,'rewind',u.x,u.y,{key:u.key})
}

function cast(g,u){
  for(let x=1;x<=3;x++){
    const group=g.units.filter(v=>v.type==='p'&&v.hp>0&&v.x===x&&v.born<=g.tick)
    if(!group.length)continue
    const {y}=group[roll(g,group.length)]
    job(g,'dial',15,{x,y})
    pose(g,u,'throw',15)
    emit(g,'dial',x,y,{key:u.key,ax:u.x,ay:u.y})
    return
  }
}
export function dialImpact(g,a){
  for(const v of g.units){
    if(v.type==='p'&&v.hp>0&&v.born<=g.tick&&near(v,a.x,a.y))v.clockSlow=g.tick+60
  }
  emit(g,'glass',a.x,a.y)
}

function plantClock(g,u){
  const t=g.tick
  // 052 的零速通知清除还未发出的电球。冷却停在原进度，已离手的球独立飞行。
  if(u.key==='electric'&&u.action==='atk'&&u.end>=t&&(u.iceShell>0||u.dazzle>t||u.stun>t)){
    u.end=t-1
    for(let i=g.jobs.length-1;i>=0;i--){
      const a=g.jobs[i]
      if(a.kind==='plantShot'&&a.uid===u.uid)g.jobs.splice(i,1)
    }
  }
  if(!u.iceShell&&!(u.dazzle>t)){
    if(!(u.clockSlow>t))return
    // crew.gd restores speed linearly from 10% to 100% over 60 ticks.
    u.slowDebt=(u.slowDebt||0)+9*(u.clockSlow-t)
    if(u.slowDebt<600)return
    u.slowDebt-=600
  }
  if(u.cd>=t&&!(u.stun>t))u.cd++
  if(u.end>=t)u.end++
  if(u.hold>t)u.hold++
  else u.hold=t+1
  for(const a of g.jobs)if(a.plant&&a.uid===u.uid&&a.t>=t)a.t++
}

// Attack timers, walk distance and bite cadence use the same action rate.
// Cold and resin occupy the same channel. STALL is separate and survives fire.
// 个人移动减速与舞台动作时钟分离。钟声加快后者，冰缓不会延长已离手的抛物线。
export const stageRate=(g,u)=>u.stun>g.tick||u.travel>g.tick?0:u.side==='z'&&g.chime>g.tick?2:1
function personalRate(g,u){
  const t=g.tick,d=CARDS[u.key]
  let rate=u.side==='z'&&g.chime>t?2:1
  if(u.embedded||u.jump?.launch||u.jump?.imp||u.key==='punch'&&u.action==='dizzy'&&u.hold>t)return rate
  if(u.key==='catapult'&&u.hp<=d.bodyStages[2]*bodyMax(u)/d.body)rate*=.5
  if(u.key==='clockbucket'&&u.armor>0)rate*=1+(u.teeth||0)/10
  if(u.key==='mainspring'&&u.sprint>0)rate*=5
  if(u.key==='fusion'||u.key==='loom')return rate
  if(u.warpSlow>t)rate*=Math.max(1/12,1-(u.warpSlow-t)*11/(12*160))
  let slow=u.icePoints?Math.max(.1,1-u.icePoints*.1):1
  if(u.stall>t)slow*=.7
  if(u.slow>t||!u.jump&&!vehicle(u)&&!u.air&&!u.burrow&&g.zones.some(a=>a.kind==='sap'&&
    a.y===u.y&&a.end>t&&Math.abs(a.x-u.x)<.5))slow*=.5
  return rate*slowRate(u,slow)
}
export function actionRate(g,u){
  let rate=personalRate(g,u)
  if(u.echo||u.entrance||u.key!=='dancer'&&u.key!=='backup')return rate
  // A classic troupe shares the lowest movement factor, even when only
  // a single flank dancer is chilled. Urban reinforcements are independent.
  const group=u.boss||u.uid
  for(const v of g.units){
    if(v===u||v.hp<=0||v.born>g.tick||v.side!==u.side||(v.boss||v.uid)!==group)continue
    rate=Math.min(rate,personalRate(g,v),v.stun>g.tick?.5:Infinity)
  }
  return rate
}
export const CITY_RAISE=3*.84+.416675
const CITY_LOOP=CITY_RAISE+2*1.7
const timers=['hold','end','landingUntil','call','focus','volley','fuse','runAt','fireAt','cd']
function shiftTimers(g,u,rate){
  const t=g.tick
  // 冻结和变速不重开吃动画。重连时按实际推进的动作秒数寻帧。
  if(u.biting&&u.action==='atk')u.bitePause=(u.bitePause||0)+1-rate
  u.timeDebt=(u.timeDebt||0)+1-rate
  const diff=Math.trunc(u.timeDebt)
  if(!diff)return
  u.timeDebt-=diff
  for(const k of timers){
    if(!(u[k]>=t)||k==='cd'&&u.stun>t)continue
    u[k]=Math.max(t,u[k]+diff)
  }
  for(const a of g.jobs)if(a.zombie&&a.uid===u.uid&&a.t>=t)a.t=Math.max(t,a.t+diff)
}
function clock(g,u){
  const t=g.tick,k=u.key
  if(k==='clockbucket'&&u.armor>0){
    u.teeth=Math.floor((t-(u.resetAt||u.born))/Hz)
  }else if(k==='pocketwatch'&&!u.spent&&u.ring<=t&&!u.echo){
    u.spent=true
    rewind(g,u)
  }else if(k==='mainspring'){
    const rate=u.stun>t?0:actionRate(g,u)/(u.sprint>0?5:1)
    u.coil=(u.coil||0)+rate
    if(u.sprint>0)u.sprint=Math.max(0,u.sprint-rate)
    if(u.coil>=100){
      u.coil-=100;u.sprint=40-u.coil
      emit(g,'wind',u.x,u.y)
    }
  }else if((k==='restorer'||k==='standingclock'||k==='regulator')&&!u.spent&&!u.echo){
    if(u.stun>t||u.travel>t){u.ring++;return}
    if(t<u.ring)return
    if(k==='regulator'){u.ring=t+100;cast(g,u)}
    else{
      u.ring=t+40;g.chime=t+30
      emit(g,'clock',u.x,u.y)
    }
  }
}
function tracks(g){
  let occupied=false
  for(const u of g.units){
    if(u.side!=='z'||u.hp<=0||u.echo||u.born>g.tick)continue
    if(u.key==='bobsled'&&u.armor>0)occupied=true
    if(u.key!=='icecar')continue
    // IceRoad's 30 s lifetime starts when the car retires. Renew the whole
    // trail, including the first column, as long as the source is present.
    const left=cap(Math.round(u.x),0,COLS-1)
    for(let x=left;x<COLS;x++)zone(g,'ice',x,u.y,30*Hz)
  }
  if(occupied||!g.zones.length||g.suspendWave>g.tick)return
  // Touch MP counts only while at least one road reaches inside 700 px and
  // no sled is in use. Several eligible lanes still share a single timer.
  let bits=0
  for(const a of g.zones)if(a.kind==='ice'&&a.x<COLS-1&&a.end>g.tick)bits|=1<<a.y
  if(!bits)return
  g.sledTicks=(g.sledTicks||0)+(g.sudden?3:1)
  if(g.sledTicks<60*Hz)return
  const choices=[]
  for(let y=0;y<ROWS;y++)if(bits&(1<<y))choices.push(y)
  const y=choices[roll(g,choices.length)],v=summoned(g,'bobsled',COLS-.06,y)
  if(v){
    g.sledTicks=0
    emit(g,'wave',v.x,y,{key:v.key,uid:v.uid})
  }
}
export function zombieFieldTick(g){
  const t=g.tick
  tracks(g)
  if(g.watchDead?.length&&g.watchDead[0].t<t-60)g.watchDead=g.watchDead.filter(a=>a.t>=t-60)
  const track=g.z.deck?.includes('pocketwatch')||g.units.some(u=>u.key==='pocketwatch'&&!u.spent)
  for(let i=0,n=g.units.length;i<n;i++){
    const u=g.units[i]
    if(u.hp<=0||u.born>t)continue
    if(u.type==='p'){plantClock(g,u);continue}
    // 碎报及被击退可能发生在本帧僵尸行动之后，下一帧即使被硬控也应解除旧目标。
    if(u.biting&&(u.action!=='atk'||u.shift||u.retreat))endBite(g,u)
    if(track&&living(u))sample(g,u)
  }
  // Resolve all bell pulses before movement so hitting a threshold is independent
  // of whether the carrier happened to be summoned before or after an ally.
  for(let i=0,n=g.units.length;i<n;i++){
    const u=g.units[i]
    if(u.type==='z'&&u.side==='z'&&u.hp>0&&u.born<=t&&u.ring!==undefined&&!(u.disarmUntil>t))clock(g,u)
    else if(u.key==='clockbucket'&&u.hp>0&&u.born<=t)clock(g,u)
  }
  for(const u of g.units){
    if(u.type!=='z'||u.hp<=0||u.key==='grave'||u.born>t||u.climbing>t||u.key==='loom'||u.commander||CARDS[u.key].fort)continue
    if(u.jump?.imp||u.jump?.launch){
      const j=u.jump,diff=1-stageRate(g,u)
      if(diff){
        j.start+=diff;j.end+=diff;u.end=j.end
        if(j.imp)for(const a of g.jobs)if(a.uid===u.uid&&a.kind==='impLand')a.t=j.end
      }
      if(j.imp)u.x=sampleImp(j,t).x
      continue
    }
    const rate=u.stun>t||u.travel>t?0:actionRate(g,u)
    if(rate!==1)shiftTimers(g,u,rate)
    if(u.danceAt<=t&&(u.hold>t||u.stun>t||u.travel>t||u.shift))u.danceAt=t+40
    // 原管理器开场先播一次 armraise，然后才进入四次举手、两次行走的循环。
    // 独立舞步遇到黄油、复苏倒数各自停拍，不锁住全队。
    if(u.cityBeat!=null&&!(u.downUntil>t||u.born===t)){
      u.cityBeat+=rate*1.3/Hz
      if(u.cityBeat>=CITY_LOOP)u.cityBeat-=CITY_LOOP
    }
  }
}
