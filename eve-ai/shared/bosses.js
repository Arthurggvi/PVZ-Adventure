import { ROWS, TICK_RATE as HZ } from './cards.js'
import { clips } from './boss-clips.js'
import { emit } from './field.js'
import { roll } from './zombie-placement.js'
import { actionRate } from './zombie-clock.js'
import { maxHp } from './promotions.js'
import { dukeAction } from './white-duke.js'
import { advanceRecruits,advanceShades,advanceSweep,generalAction,HOME,ignite,livingStandard,startSweep } from './black-general.js'

// 职责与 1.3 的 BossAlternatingActionScheduler 一致。行为树只在一个动作完全
// 结束后选择下一个动作。演出状态与换行预占全部写进快照，不靠本地定时器。
const black=['command','charge','lead'],white=['resurrect','command','frenzy','breach']
const DARK='blackGeneral',LIGHT='whiteDuke'
const turnDelay=b=>b.stage===1?5:4
function animate(u,state,clip){
  const b=u.commander
  b.state=state;b.clip=clip;b.serial++
  b.elapsed=0;b.released=false
}
function cast(u,skill){
  animate(u,skill,u.key===DARK?'raise':'point')
}
export function enterBoss(g,u){
  u.x=HOME
  u.commander={stage:1,look:1,safe:true,cursor:0,serial:0,moveNext:false,flagAt:0,rate:1}
  animate(u,'enter','teleport_in')
  if(u.key===LIGHT){
    u.commander.revivalClock=3*HZ
    g.dukeActive=true
  }
  emit(g,'bossIn',u.x,u.y,{uid:u.uid,key:u.key})
}
// 对齐 ZombieManager.choose_boss_lane，在最低占用数里抽取，计入尚未抵达的新行。
function nextLane(g,u,phase=false){
  const load=Array(ROWS).fill(0)
  for(const v of g.units){
    if(v===u||v.hp<=0||!v.commander)continue
    load[v.y]++
    const to=v.commander.to
    if(to!=null&&to!==v.y)load[to]++
  }
  if(!phase)load[u.y]=Infinity
  const n=Math.min(...load),group=[]
  for(let y=0;y<ROWS;y++)if(load[y]===n)group.push(y)
  if(phase&&group.includes(2))return 2
  return group[roll(g,group.length)]
}
function idle(u,mustMove){
  const b=u.commander
  b.moveNext=mustMove
  b.safe=b.changing=false
  animate(u,'idle',u.key===DARK?'idle':'moonwalk')
}
// 必须在本次受伤同步抢占。处理同一步的连击时，不能再次跨阶段或多结算旧技能。
export function phaseCrossed(g,u){
  const b=u.commander
  if(!b||b.stage!==1||u.hp<=0||u.hp*2>=maxHp(u))return
  b.stage=2;b.safe=b.changing=true
  if(u.key===LIGHT)b.look=2
  delete b.to;delete b.sweep
  cast(u,'phase')
  emit(g,'bossPhase',u.x,u.y,{key:u.key,uid:u.uid})
}
function decide(g,u){
  const b=u.commander,dark=u.key===DARK
  if(b.moveNext){
    b.to=nextLane(g,u)
    animate(u,'move',dark?'run':'walk')
    return
  }
  if(dark&&g.tick>=b.flagAt&&!livingStandard(g)){
    cast(u,'flag')
    return
  }
  const cycle=dark?black:white
  const skill=cycle[b.cursor]
  b.cursor=(b.cursor+1)%cycle.length
  if(skill==='charge')animate(u,'windup','windup')
  else cast(u,skill)
}
// 与 ZB000Base.advance_boss_lane_change 相同，冲锋后从停下的坐标斜着返回。
// 飞行物在到达前依旧锁原逻辑行，表现使用连续脚点和层级。
function move(g,u,dt){
  const b=u.commander,y=b.row??u.y
  const dx=HOME-u.x,dy=b.to-y
  const step=(u.key===DARK?140:72.5)*dt,dist=Math.hypot(dx*80,dy*100)
  if(dist>step+1e-7){
    const weight=step/dist
    u.x+=dx*weight
    b.row=y+dy*weight
    return
  }
  u.x=HOME;u.y=b.to
  delete b.row;delete b.to
  if(u.key===LIGHT)dukeAction(g,u,'change')
  idle(u,false)
}
function release(g,u){
  const b=u.commander
  if(b.released)return
  b.released=true
  if(u.key===DARK)generalAction(g,u,b.state)
  else dukeAction(g,u,b.state)
  emit(g,'bossCast',u.x,u.y,{uid:u.uid,key:u.key,skill:b.state,stage:b.stage,serial:b.serial})
}
function home(u){
  u.x=HOME
  const b=u.commander
  if(b.to!=null)u.y=b.to
  delete b.row;delete b.to
  b.warp=b.serial
}
function finished(g,u){
  const b=u.commander
  switch(b.state){
    case 'enter':cast(u,'opening');break
    case 'opening':case 'finish':idle(u,false);break
    case 'phase':
      if(u.key===DARK){
        b.to=nextLane(g,u,true)
        animate(u,'armOut','teleport_out')
      }else animate(u,'returnOut','teleport_out')
      break
    case 'armOut':
      b.look=2;ignite(g,u);home(u)
      animate(u,'armIn','teleport_in')
      break
    case 'armIn':animate(u,'windup','windup');break
    case 'windup':
      if(b.batch!=null)return
      animate(u,'sweep','charge')
      startSweep(g,u)
      break
    case 'stop':
      if(b.changing)animate(u,'returnOut','teleport_out')
      else idle(u,true)
      break
    case 'returnOut':
      home(u);animate(u,'returnIn','teleport_in')
      break
    case 'returnIn':
      if(u.key===DARK)cast(u,'finish')
      else idle(u,false)
      break
    default:idle(u,true)
  }
}
export function bossTick(g,u){
  const b=u.commander,t=g.tick
  const paused=u.travel>t||u.stun>t||u.hold>t||u.asleep||!b.safe&&u.disarmUntil>t&&b.state!=='move'
  const rate=b.rate=paused?0:actionRate(g,u)
  if(rate<=0||u.born>=t)return
  const dt=rate/HZ
  if(u.key===DARK){
    advanceRecruits(g,b,dt)
    advanceShades(g,u,dt)
  }
  b.elapsed+=dt
  if(b.state==='idle'){
    if(b.elapsed+1e-7>=turnDelay(b))decide(g,u)
    return
  }
  if(b.state==='move')return move(g,u,dt)
  if(b.state==='sweep'){
    if(advanceSweep(g,u,dt))animate(u,'stop','charge_stop')
    return
  }
  const clip=clips[u.key][b.clip]
  if(b.clip==='point'&&b.stage===2){
    const peak=clip._play_summon_spotlight[0],inhale=peak-.099909
    if(b.elapsed-dt<inhale&&b.elapsed>=inhale)emit(g,'dukeBreathe',u.x,u.y,{uid:u.uid})
    if(b.elapsed-dt<peak&&b.elapsed>=peak){
      emit(g,'dukeChord',u.x,u.y,{uid:u.uid,alternate:!!b.alternate})
      b.alternate=!b.alternate
    }
  }
  if(b.state==='returnIn'&&u.key===DARK){
    const appear=clip._emit_teleport_appeared[0]
    if(b.elapsed-dt<appear&&b.elapsed>=appear)emit(g,'bossRoar',u.x,u.y,{uid:u.uid})
  }
  if(!b.released&&(b.clip==='raise'||b.clip==='point')){
    const marker=b.clip==='point'?.7:clip._emit_flag_raised[0]
    if(b.elapsed+1e-7>=marker)release(g,u)
  }
  if(b.elapsed+1e-7>=clip.length)finished(g,u)
}
