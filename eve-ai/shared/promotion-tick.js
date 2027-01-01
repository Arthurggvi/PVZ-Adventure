import { CARDS,TICK_RATE as Hz } from './cards.js'
import { alive,around,bodyMax,heal } from './promotions.js'
import { tierZombieTick,grantGuard } from './promotion-zombie.js'
import { origin } from './promotion-damage.js'
import { blessing,cleanse } from './promotion-light.js'
import { controlLedger } from './promotion-control.js'
import { emit,job,plantAt,pose,roomLeft,wound,vanish } from './field.js'
import { tickStatus,burn } from './promotion-status.js'

// Rewind stores only plant state transitions, for the five seconds that can
// actually be restored. The running time of a timer is reconstructed on cast.
const timelineKeys=['x','y','hp','guardHp','guardLoss','shell','shellMax','shellLevel','shellBorn','iceShell','hunterIce',
  'ladder','ladderMute','ladderHp','asleep','grown','degrade','shaded','armed','rising','prime','cropBonus','cropCount','cropOffset','cropHalf','secondCrop','cropAt','dialSpan',
  'metalGift','iron','ironAt','lastHit','garlicLoss','garlicPaid','suppressed']
const timers=['stun','slow','inv','sanctuary','clockStop','clockSlow','dazzle','waking','disarmUntil','coffeeEnd','chew','growAt','digestEnd']
const tracked=[...timelineKeys,...timers]
const suppressedKeys=[...timers,'iceShell','ladderMute']
function sample(g){
  const past=g.plantPast??={}
  const cutoff=g.tick-5*Hz
  for(const v of g.units){
    if(v.type!=='p'||v.hp<=0||v.echo||CARDS[v.key].quick&&!v.asleep)continue
    const history=past[v.uid]??={initial:{...v},rows:[]}
    const list=history.rows,last=list.at(-1)
    history.last=g.tick
    // 冻结时 cd 每帧加一。保存剩余时长，避免每个受冻单位每帧复制一份状态。
    const stopped=v.stun>g.tick&&v.cd>=g.tick
    const cd=stopped?v.cd-g.tick:v.cd
    if(!last||last.cd!==cd||last.stopped!==stopped||tracked.some(k=>k==='suppressed'?
      !!v.suppressed!==!!last.s.suppressed||v.suppressed&&suppressedKeys.some(name=>v.suppressed[name]!==last.s.suppressed?.[name]):
      v[k]!==last.s[k])){
      const s={}
      for(const k of tracked)if(v[k]!==undefined)s[k]=v[k]
      if(v.suppressed)s.suppressed={...v.suppressed}
      list.push({t:g.tick,cd,stopped,s})
    }
    while(list.length>1&&list[1].t<=cutoff)list.shift()
  }
  if(g.tick%Hz===0)for(const id in past)if(past[id].last<cutoff)delete past[id]
}
export function restorePlants(g,source){
  if(!g.plantPast)return
  const t=Math.max(g.start,g.tick-5*Hz),elapsed=g.tick-t
  const pending=new Map()
  for(const u of g.units){
    if(u.type!=='p'||u===source||u.echo||u.hp<=0)continue
    if(u.born>t){vanish(g,u);continue}
    if(g.plantPast[u.uid])pending.set(u.uid,u)
  }
  for(const history of Object.values(g.plantPast)){
    const u=history.initial,row=history.rows[0]
    if(!row||row.t>t||u.born>t||history.last<t)continue
    let v=pending.get(u.uid)
    if(!v){
      const occupant=plantAt(g,row.s.x,row.s.y)
      if(roomLeft(g)<=0||!u.spread&&occupant&&occupant!==source&&!pending.has(occupant.uid))continue
      v={...u};g.units.push(v)
      emit(g,'grow',row.s.x,row.s.y,{key:v.key,uid:v.uid})
    }
    for(const key of tracked){
      if(key in row.s)v[key]=row.s[key]
      else delete v[key]
    }
    for(const k of timers)if(v[k]>t)v[k]+=elapsed
    if(v.suppressed){
      v.suppressed={...v.suppressed}
      for(const k of timers)if(v.suppressed[k]>t)v.suppressed[k]+=elapsed
    }
    if(v.key==='rock'&&v.level)g.rockBeds=true
    if(v.cropAt!=null)v.cropAt+=elapsed
    if(v.shellBorn!=null)v.shellBorn+=elapsed
    if(v.ironAt!=null)v.ironAt+=elapsed
    if(v.lastHit!=null)v.lastHit+=elapsed
    if(row.cd!=null)v.cd=Math.max(g.tick,row.cd+(row.stopped?g.tick:elapsed))
    // ClockmakerPlantState 还原攻击钟和咀嚼状态，不重播历史动画或回收已经脱手的弹药。
    for(let i=g.jobs.length-1;i>=0;i--){
      const a=g.jobs[i]
      if(a.uid===v.uid&&['mature','coffee','bite','plantShot','caltrop'].includes(a.kind))g.jobs.splice(i,1)
    }
    delete v.travel;delete v.fling;delete v.lock
    if(v.chew>g.tick)pose(g,v,'chew',v.chew-g.tick)
    else pose(g,v,'idle',0)
    if(v.waking>g.tick)job(g,'coffee',v.waking-g.tick,{uid:v.uid})
    if(v.key==='sunshroom'&&!v.grown&&v.growAt!=null)
      job(g,'mature',Math.max(1,v.growAt-g.tick),{plant:true,uid:v.uid})
  }
}
function plants(g,u){
  const age=g.tick-u.born
  if(u.key==='magnet'&&u.metalGift&&u.cd<=g.tick){
    const recipient=plantAt(g,u.x+1,u.y)
    if(recipient&&!recipient.echo){
      grantGuard(g,recipient,u.metalGift)
      emit(g,'metalGift',recipient.x,recipient.y,{key:'magnet',uid:recipient.uid})
    }
    delete u.metalGift;delete u.digestEnd
  }
  // 南瓜头独立计时，套在白天休眠的菇上仍会修复自身和宿主。
  const shellAge=g.tick-(u.shellBorn??u.born)
  if(!u.echo&&u.shellLevel>=3&&u.shell>0&&shellAge>0&&shellAge%Hz===0){
    heal(u,Math.max(1,Math.round(bodyMax(u)*.01)))
    u.shell=Math.min(u.shellMax,u.shell+Math.max(1,Math.round(.01*u.shellMax)))
  }
  if(age<=0||u.echo||u.ladderMute||u.asleep)return
  if(u.key==='nut'&&u.level>=3&&(g.tick-(u.lastHit??u.born))%Hz===0&&!(u.guardHp>=1000))
    grantGuard(g,u,Math.min(100,1000-(u.guardHp||0)))
  if(age%Hz)return
  if(!u.level)return
  if(u.key==='pumpkin'&&u.level>=3)heal(u,Math.max(1,Math.round(.01*bodyMax(u))))
  if(u.key==='plantern')blessing(g,u)
  if(u.key==='garlic'&&u.level>=2&&!(u.disarmUntil>g.tick)&&age%(3*Hz)===0){
    const targets=[]
    around(g,u,q=>{
      if(q.side!=='z'||q.key==='grave'||CARDS[q.key].fixed||Math.abs(Math.round(q.x)-u.x)>1)return
      q.garlicPoison=(q.garlicPoison||0)+1
      q.garlicNext??=g.tick+Hz
      q.garlicSource=origin(u)
      if(targets.length<8)targets.push([q.x,q.y])
    },1.5,1)
    if(targets.length)emit(g,'garlicPulse',u.x,u.y,{uid:u.uid,key:u.key,targets})
  }
}
export function tickPromotions(g){
  if(g.p.levels?.thyme>=2||g.p.training?.key==='thyme')sample(g)
  if(!g.hasPromotions)return
  for(let i=0,n=g.units.length;i<n;i++){
    const u=g.units[i]
    if(!alive(g,u)||u.prism)continue
    if(u.type==='p'){
      cleanse(g,u)
      if(u.level||u.shellLevel)plants(g,u)
    }else{
      // A knock-up and a stun may land on the same hit. Resolve the airborne
      // trajectory while actions are suspended instead of teleporting on thaw.
      if(u.shift?.arc&&u.stun>g.tick){
        const s=u.shift,f=Math.min(1,(g.tick-s.start)/(s.end-s.start))
        u.x=s.ax+(s.tx-s.ax)*f
        if(f>=1)delete u.shift
      }
      if(u.level){controlLedger(g,u);tierZombieTick(g,u)}
      if(u.hp>0&&u.side==='z')tickStatus(g,u)
    }
  }
  let pulses
  for(const a of g.zones){
    if(a.kind!=='fireLine'||a.next>g.tick||a.end<g.tick)continue
    a.next+=Hz/2
    const factor=a.owner.level===4?2:1
    const hits=(pulses??={})[a.owner.uid]??=new Set()
    for(const v of g.units)if(v.side==='z'&&v.y===a.y&&v.key!=='grave'&&alive(g,v)&&
      !(v.air||v.jump||v.burrow||v.shift?.arc||v.dropping||v.warpUntil>g.tick)){
      wound(g,v,40*factor,'p','fire',a.owner,false,{target:v.uid,hits})
      if(v.hp>0)burn(g,v,a.owner,2,factor)
    }
  }
}
