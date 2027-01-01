import {rally} from './guard.js'
import { CARDS, ROWS, COLS, TICK_RATE as Hz } from './cards.js'
import { initPromotion, maxHp, bodyMax, deathHP as threshold, supports } from './promotions.js'
import { tarotBorn, tarotDamage, tarotDefeat, justiceLost } from './tarot.js'
import { loseTierGear, tierDeath, tierDefense, gearReduction } from './promotion-zombie.js'
import { aura, immune, suppressed, origin, promotionPower, protect, promotionKill, shellDeath, suffered, sapEcho } from './promotion-damage.js'
import { absorbBlast,covered,litBy,emitting,cleanse } from './promotion-light.js'
import { hardTime } from './promotion-control.js'
import { deathEffects, spreadFire, triggerFire, bowling } from './promotion-status.js'
import { crushedAsh } from './plant-effects.js'
import {infusionHit} from './promotion-fume.js'
import { prepareZombie } from './zombie-placement.js'
import { assaultBorn, refundBasic, replaceGear, statueCrack } from './path-assault.js'
import { releaseIce } from './path-assault-ice.js'
import { bladeResponse, chargePaper, queueEncore } from './path-city.js'
import { laneGap } from './lanes.js'
import { loomHit,LOOM_ASH } from './loom.js'
import { hasSpring, loseSpring } from './spring.js'
import { hazeDeath } from './haze.js'
import { hazeArmorKill, hazeRank } from './path-haze.js'
import { rememberDeath } from './zombie-clock.js'
import { phaseCrossed } from './bosses.js'
import { beanHit,beanLoss,settleBean } from './sun-bean.js'
import { guardNeighbors } from './path-plants.js'
import { recordFallen } from './white-duke.js'
import { livingStandard, retireGeneral } from './black-general.js'

export const cap=(x,a,b)=>Math.min(b,Math.max(a,x))
export const age=g=>g.tick-g.start
export const byId=(g,id)=>g.units.find(u=>u.uid===id&&u.hp>0)
export const plantAt=(g,x,y)=>g.units.find(u=>u.type==='p'&&!u.spread&&u.hp>0&&u.y===y&&u.x===x)
export const graveAt=(g,x,y)=>g.units.find(u=>u.key==='grave'&&u.hp>0&&u.y===y&&u.x===x)
export function emit(g,kind,x,y,data={}) {
  g.events.push({n:++g.eid,t:g.tick,kind,x,y,...data})
  if(g.events.length>96)g.events.splice(0,16)
}
export function job(g,kind,delay,data) {
  g.jobs.push({kind,t:g.tick+delay,...data})
}
export function zone(g,kind,x,y,duration) {
  const a=g.zones.find(a=>a.x===x&&a.y===y&&a.kind===kind)
  if(a)a.end=g.tick+duration
  else g.zones.push({kind,x,y,end:g.tick+duration})
}
export function pose(g,u,name,duration) {
  u.action=name;u.at=g.tick;u.end=g.tick+duration
}
// 旗令承诺的名额提前保留。行军任务出队后正好释放自己的一个位置。
export function roomLeft(g){
  let slots=130-g.units.length
  for(const action of g.jobs)if(action.kind==='march'||action.kind==='encore')slots--
  return slots
}
export function summoned(g,id,x,y,delay=0,level=0,echo=false,line=0) {
  if(y<0||y>=ROWS||g.units.length+g.jobs.length>=130&&roomLeft(g)<=0||!CARDS[id])return null
  const d=CARDS[id],t=Math.max(g.start,g.tick)+delay
  const u={uid:++g.uid,key:id,x,y,hp:d.hp,type:d.side,side:d.side,born:t,cd:t+9}
  if(line)u.line=line
  if(d.armor)u.armor=d.armor
  if(d.economy)u.cd=t+7*Hz
  if(u.type==='z')prepareZombie(g,u,echo?0:level)
  if(echo){u.echo=true;if(level)u.level=level}
  else{
    if(level)initPromotion(g,u,level)
    tarotBorn(g,u)
    if(u.type==='z'&&u.level&&!line)assaultBorn(g,u)
  }
  g.units.push(u)
  return u
}

export function attackable(g,v,mode='ground') {
  if(v.hp<=0||v.born>g.tick||v.x>=COLS+.35||v.visibleAt>g.tick||v.warpUntil>g.tick||v.commander?.safe)return false
  if(v.air&&!(v.altitude<25)&&mode!=='air'&&mode!=='all')return false
  if(v.burrow&&mode!=='underground'&&mode!=='all')return false
  return true
}
export function closest(g,x,y,reach=99,lanes=0,side='z',test=null,mode='ground') {
  let chosen=null,best=Infinity
  for(const v of g.units){
    if(v.side!==side&&!(side==='z'&&v.type==='p'&&v.iceShell>0))continue
    if(laneGap(v,y)>lanes||v.x<x-.45||v.x>x+reach+.09||!attackable(g,v,mode)||test&&!test(v))continue
    const distance=Math.abs(v.x-x)+laneGap(v,y)*1.2
    if(distance<best){best=distance;chosen=v}
  }
  return chosen
}
export function vanish(g,u,kind='fade') {
  if(!u||u.hp<=0)return
  if(u.key==='blackGeneral')retireGeneral(g,u)
  u.hp=0
  if(kind==='dig'&&u.level&&!u.echo){
    if(u.key==='nut')bowling(g,u)
    if(u.key==='pumpkin')shellDeath(g,u)
  }
  emit(g,kind,u.x,u.y,{key:u.key,side:u.side,uid:u.uid})
}

// PlantIceShell owns a second, persistent health pool. An ally hitting its enemy
// proxy can only break the shell. A bite on the plant can carry through to flesh.
export function iceShell(g,v){
  if(!v||v.type!=='p'||v.hp<=0||v.iceShell>0||v.suppressed?.iceShell>0||v.inv>g.tick||v.chariotUntil>g.tick||immune(g,v))return false
  v.iceShell=3000
  if(v.hunterIce)delete v.hunterIce
  cleanse(g,v)
  if(v.iceShell)emit(g,'frost',v.x,v.y,{uid:v.uid,key:v.key})
  return true
}
export function crackIce(g,v,amount){
  if(!v||!v.iceShell||v.hp<=0||!(amount>0))return 0
  const n=Math.min(v.iceShell,amount)
  v.iceShell-=n
  if(!v.iceShell){
    if(v.hunterIce)delete v.hunterIce
    emit(g,'thaw',v.x,v.y,{uid:v.uid,key:v.key})
  }
  return n
}
export function popBalloon(g,u){
  if(!u||!u.air||u.hp<=0)return false
  if(u.key==='balloon')u.popLift=u.altitude||0
  u.hp-=u.armor||0;u.armor=0;u.air=false;u.lost=true;u.altitude=0
  if(u.key==='neonballoon'){
    const tiles=u.level>=3&&!u.echo&&!u.silenceEnd?4:3
    u.jump={start:g.tick,end:g.tick+17,ax:u.x,tx:u.x+(u.side==='p'?tiles:-tiles),glide:true}
    pose(g,u,'glide',17)
  }else{
    u.hold=g.tick+32
    if(u.key==='balloon'&&u.level>=2)u.popBlast=u.hold
    pose(g,u,'fall',32)
  }
  emit(g,'pop',u.x,u.y,{uid:u.uid,key:u.key})
  return true
}
function breakItem(g,v){
  if(v.lost)return
  const id=v.key,t=g.tick
  if(v.air){popBalloon(g,v);return}
  if(v.stone){
    const owner=v.stone
    delete v.stone;delete v.slide
    v.hold=t+6
    pose(g,v,'fall',6)
    emit(g,'thaw',v.x,v.y,{key:v.key,uid:v.uid})
    if(v.level&&!v.echo&&!v.silenceEnd)releaseIce(g,v,owner)
    return
  }
  if(v.level&&replaceGear(g,v))return
  v.lost=true
  if(v.level)loseTierGear(g,v)
  if(id==='neonpaper'||id==='paper'){
    // The one-second gasp is outside the 2x post-break branch. Its
    // transition blends into the unarmored walk over the final .1 s.
    const charge=id==='neonpaper'&&v.level&&!v.echo&&!v.silenceEnd
    if(id==='neonpaper'){v.inv=charge?Math.max(v.inv||0,t+60):t+60;v.rushAt=t+60}
    if(charge)chargePaper(g,v)
    else{v.hold=t+18;pose(g,v,'gasp',18)}
    emit(g,'paper',v.x,v.y,{uid:v.uid})
    return
  }
  if(id==='jack'||id==='parcel'){delete v.center;v.bomb=false}
  if(id==='allstar')v.charge=0
  if(id==='clockbucket')v.teeth=0
  if(id==='pogo'||id==='coaster')loseSpring(g,v)
  if(id==='punch'){
    v.embedded=false;delete v.lock
    if(!v.jump?.launch){
      v.hold=t+11
      pose(g,v,'dizzy',11)
    }
    emit(g,'spill',v.x,v.y,{key:id,uid:v.uid})
  }
  if(id==='rocket')v.helmet=0
  if(id==='digger'&&v.burrow){
    v.burrow=false;v.rising=true;v.hold=t+Hz;v.visibleAt=t+Hz
    pose(g,v,'lostpick',Hz)
  }
  emit(g,'clank',v.x,v.y,{key:id,uid:v.uid})
}
export function disarm(g,u){
  if(!u||u.hp<=0||u.lost||u.key==='rocket'&&u.helmet!==2)return false
  if(u.armor&&u.key!=='digger'){u.hp-=u.armor;u.armor=0}
  breakItem(g,u)
  return true
}
function reactions(g,v,damage,before){
  const k=v.key,t=g.tick
  if(v.echo)return
  if(k==='neonpole'&&(!v.level||v.silenceEnd)&&!v.spent&&!v.jump&&v.hp<=maxHp(v)/2&&v.hp>threshold(v)){
    // 1.3 urban_pole.gd 在失血信号内脱手，飞行后独立于投掷者。
    v.spent=true
    const dx=(v.side==='z'?-1:1)*680/80/Hz
    g.shots.push({key:'carbon',side:v.side,source:v.uid,t,x:v.x,y:v.y,dx,dy:0,travel:0})
    emit(g,'pole',v.x,v.y,{key:k,uid:v.uid,side:v.side})
  }
  if(v.side!=='z')return
  if(k==='fusion'){
    v.split=(v.split||0)+damage
    while(v.split>=700){
      v.split-=700
      summoned(g,'basic',v.x,v.y,4,v.level)
    }
  }
  if(v.hp<=0)return
  if(k==='bull'&&(!v.level||v.silenceEnd)&&before>v.armor){
    const step=(maxHp(v)-bodyMax(v))/4
    v.knives=(v.knives||0)+Math.ceil(before/step)-Math.ceil(v.armor/step)
  }
  if(k==='restorer'&&!v.spent&&v.hp*2<bodyMax(v)){
    v.spent=true
    const clock=summoned(g,'standingclock',v.x-29/80,v.y)
    if(clock){clock.ring=v.ring;clock.maker=v.uid;if(v.level)clock.bellRank=v.level}
    pose(g,v,'place',15)
    emit(g,'place',v.x,v.y,{uid:v.uid,key:'standingclock'})
  }
}
export function defeat(g,v,side,kind,source,direct=true){
  // Retain the last health values on the effect so the renderer can finish the
  // appropriate death pose after the simulation has removed the actor.
  const body=v.hp-(v.armor||0)
  if(v.beanLeft&&kind!=='mower'&&!v.bomb&&body>threshold(v))settleBean(g,v,true)
  v.hp=0
  if(v.key==='guardnut'&&v.level===4)guardNeighbors(g,v,0,true)
  if(v.key==='blackGeneral')retireGeneral(g,v)
  if(v.uid===g.standardId)delete g.standardId
  if(v.paidTroop)recordFallen(g,v)
  if(CARDS[v.key]?.haze&&!v.echo)hazeDeath(g,v,kind)
  const k=v.key,noBody=kind==='devour'||kind==='mower'
  if(v.basicRefund)refundBasic(g,v)
  if(v.encore)queueEncore(g,v)
  if(k==='statue'&&!noBody&&!v.echo&&v.side==='z'){
    // A stone shell is a replacement request, not a casualty. The new
    // body becomes targetable on the next tick, outside the current hit.
    emit(g,'fade',v.x,v.y,{key:k,side:v.side,uid:v.uid})
    const child=summoned(g,'basic',v.x,v.y,1,v.level)
    if(child&&v.reinforced)child.reinforced=true
    return
  }
  if(side&&side!==v.side&&!v.echo){
    g[side].stat.kills++
    if(side==='z'&&source?.key==='hazeArmor')hazeArmorKill(g,source)
    if(!v.spread){
      tarotDefeat(g,v,side,source)
      promotionKill(g,v,side,source)
    }
  }
  if(!v.echo&&g.hasPromotions){
    if(v.key==='pumpkin')shellDeath(g,v)
    deathEffects(g,v,kind,source)
    if(v.type==='z'&&v.level&&v.side==='z'&&!noBody)tierDeath(g,v)
  }
  const fade=!v.commander&&!v.dukeGrave&&!CARDS[k].fort&&(noBody||v.type==='p'||k==='grave')
  const flat=kind==='bossCharge'&&v.type==='p'&&direct
  emit(g,fade?'fade':'die',v.x,v.y,{key:k,side:v.side,uid:v.uid,...(flat?{flat:true}:{}),...(fade?{}:{body,armor:v.armor||0,...(v.haze&&(kind==='ash'||kind==='blast')?{blast:true}:{})})})
  if(v.echo||v.side!=='z'||v.type!=='z'||noBody)return
  if(!v.encore)rememberDeath(g,v)
  if(k==='fusion'){
    for(const dy of [-1,1]){
      const child=summoned(g,'basic',v.x,v.y+dy,4,v.level)
      if(child&&v.reinforced)child.reinforced=true
    }
  }
  if(k==='paparazzo')job(g,'lastflash',8,{x:v.x,y:v.y})
  if(k==='mushroom'||v.spored){
    const spore=summoned(g,'fungus',v.x,v.y,5)
    if(spore&&k==='mushroom'&&v.level&&!v.silenceEnd){spore.mist=v.level;spore.cd=spore.born}
    if(spore&&v.reinforced)spore.reinforced=true
    if(spore&&k!=='mushroom'){spore.hp=2000;spore.weak=true}
  }
}
function mitigate(g,v,n){
  if(g.hasPromotions){
    if(v.wounds>0)n+=Math.min(2*n,v.wounds)
    if((v.degrade||v.fragile||v.resin)&&!suppressed(g,v)){
      const bonus=(v.degrade||0)+Math.min(100,v.fragile||0)*.01+(v.resin?.level>=2&&v.resin.end>g.tick?.3:0)
      n=Math.round(n*(1+bonus))
    }
    if(aura(g,v))n=Math.round(n*.5)
    if(v.type==='z')n=tierDefense(g,v,n)
  }
  if(v.key==='neonpaper'&&v.armor>0)n=Math.max(0,n-50)
  if(v.side==='z'&&v.key!=='grave'){
    if(g.standardId&&!CARDS[v.key].fort)n=Math.max(0,n-(livingStandard(g)?.block||0))
    // 活着的旗手提供一次全军光环。相同光环只取一次，处决走独立路径。
    if(g.hazeGuardUntil>g.tick&&g.units.some(u=>u.key==='hazeFlag'&&u.side==='z'&&u.hp>0&&u.born<=g.tick&&u.guardUntil>g.tick))n=Math.max(0,n-30)
    let reduction=1
    if(v.key==='hazeFlame'&&!v.line&&hazeRank(v)&&g.tick<v.born+5*Hz)reduction*=.5
    if(g.units.some(u=>u.key==='clockdoor'&&u.side==='z'&&u.y===v.y&&u.hp>0&&
      u.armor>0&&u.x<v.x&&u.born<=g.tick))reduction*=.01
    if(v.key==='clockbucket'&&v.armor>0)reduction*=.30
    if(g.hasPromotions){
      let rank=0
      for(const u of supports(g).clocks){
        if(u!==v&&u.level>rank&&u.side==='z'&&u.hp>0&&u.born<=g.tick&&!(u.travel>g.tick||u.silenceEnd>g.tick)&&
          Math.abs(u.y-v.y)<=1&&Math.abs(Math.round(u.x)-Math.round(v.x))<=1)rank=u.level
      }
      if(rank)reduction*=[1,.9,.8,.6,.4][rank]
    }
    if(v.jump?.glide)reduction*=.2
    if(reduction!==1)n=Math.round(n*reduction)
  }
  if(n>0&&(v.key==='neonballoon'||v.key==='balloon'&&v.level)&&v.air&&v.armor>0)n=1
  if(v.shield>0&&v.shieldEnd>g.tick){
    const absorbed=Math.min(n,v.shield)
    n-=absorbed;v.shield-=absorbed
  }
  return n
}
// 1.3 plantern_protection.gd::sacrifice。只在本次伤害足以击穿外壳时找最近的灯，
// 同距取更早入场的灯，先写入独立的免伤期限，再消耗灯，不递归触发第二次献祭。
function sacrifice(g,v,side,source){
  if(v.echo||CARDS[v.key].quick||v.type!=='p'||side!=='z')return false
  let lamp,dist=Infinity
  for(const q of g.units){
    if(q===v||q.key!=='plantern'||!emitting(g,q))continue
    const dx=Math.abs(q.x-v.x),dy=Math.abs(q.y-v.y)
    // 对战保留原卡九宫格代死，四转扩为灯罩真实光缘，并可代另一盏灯。
    if(q.level===4?!litBy(q,v):v.key==='plantern'||dx>1||dy>1)continue
    const d=dx*dx*64+dy*dy*100
    if(d<dist||d===dist&&q.uid<lamp.uid){lamp=q;dist=d}
  }
  if(!lamp)return false
  v.hp=Math.ceil(bodyMax(v)*.1)
  v.sanctuary=v.inv=g.tick+5*Hz
  defeat(g,lamp,side,'sacrifice',source)
  emit(g,'wake',v.x,v.y,{key:'plantern',uid:v.uid,ax:lamp.x,ay:lamp.y})
  return true
}
// A1 is headgear, A2 a screen held in front. Real bypasses A2 only.
// Penetration hits A2 and the target beneath it independently.
export function wound(g,v,amount,side,kind='direct',source,redirected=false,receipt){
  if(!v||v.hp<=0||!(amount>0)||v.warpUntil>g.tick||v.climbing>g.tick||v.commander?.safe)return 0
  const t=g.tick
  if(v.prism){
    vanish(g,v,'thaw')
    job(g,'promotion',1,{effect:'prism',x:v.x,y:v.y,owner:v.prism})
    return 0
  }
  // 都市报纸的破报保护只挡常规火力。整次灰烬伤害贯穿报纸和本体，
  // 包括破报前摇中再次命中的情况；致死时不触发推队友的破报事件。
  const paperAsh=v.key==='neonpaper'&&side==='p'&&(kind==='ash'||kind==='blast')
  if(kind!=='mower'&&v.jump?.glide&&v.key==='neonballoon'&&v.level>=3&&!v.echo&&!v.silenceEnd)return 0
  if(kind!=='mower'&&(v.chariotUntil>t||v.inv>t&&!paperAsh))return 0
  if(kind==='blast'&&source?.hypnoBlast&&source.side==='p'&&CARDS[v.key].boss)amount=300
  if(kind==='crush'&&v.key==='rock'&&v.level>=2&&!v.echo&&amount===50)amount=25
  const bodyLoss=kind==='garlicPoison'
  if(!redirected&&!bodyLoss&&kind!=='sapEcho'&&kind!=='mower')
    amount=promotionPower(g,side,source,tarotDamage(g,side,source,amount))
  // 斩戈直接处决本体，不转移给铁桶护卫，也不结算防具、格挡或易伤。
  const snapExecute=kind==='snapExecute'
  if(snapExecute)amount=v.hp-(v.armor||0)
  const execute=snapExecute||bodyLoss||kind==='mower'||kind==='devour'||kind==='tire'
  if(!execute&&!redirected&&(g.tierAuras||g.tierGuards)){
    if(kind==='blast'&&v.type==='p'&&covered(g,v,source))return 0
    const guard=protect(g,v,kind)
    if(guard){
      if(kind==='blast'&&guard.key==='umbrella'){
        if(guard.action!=='block'||!(guard.end>t)){
          pose(g,guard,'block',11)
          emit(g,'block',guard.x,guard.y,{key:guard.key,uid:guard.uid,ax:v.x,ay:v.y,blast:true})
        }
        return 0
      }
      if(kind==='blast'&&guard.key==='plantern')return absorbBlast(g,guard,side,source,v)
      return wound(g,guard,amount,side,kind,source,true,receipt)
    }
  }
  // 同一批范围攻击按实际承伤者结算一次，护卫挡下的命中不能再由本体重复吃到。
  // hits 仅在本次同步结算内保留，跨帧弹道只存已命中的编号数组。
  if(receipt?.hits){
    if(receipt.hits.has(v.uid))return 0
    receipt.hits.add(v.uid)
  }
  if(receipt?.mark&&source&&v.side==='z'&&!v.echo&&v.key!=='grave'&&v.key!=='barrier'){
    // 先记录被护卫实际截走的印记，致命一击也能触发正确的死亡效果。
    const owner=source.side?origin(source):source
    if(receipt.mark==='skadi')v.skadi=owner
    else if(receipt.mark==='cactusMark')v.cactusMark=owner
  }
  if(!execute&&v.iceShell>0&&side==='z'&&v.hunterIce)amount*=v.hunterIce
  else if(!execute&&v.iceShell>0){
    const n=crackIce(g,v,amount)
    if(side==='p'||n===amount)return n
    amount-=n
  }
  if((kind==='crush'||kind==='bossCharge')&&crushedAsh(g,v))return 0
  const ash=kind==='ash'&&v.key==='loom'
  let dmg=ash?LOOM_ASH:execute?amount:mitigate(g,v,amount)
  if(receipt?.bossCap!=null&&CARDS[v.key].boss)dmg=Math.min(dmg,receipt.bossCap)
  const transferShell=!execute&&v.shell>0&&v.shellLevel>=2
  if(!execute&&!transferShell&&v.key==='tall'&&v.level>=3)dmg=Math.min(dmg,Math.ceil(bodyMax(v)*.1))
  if(dmg<=0)return 0
  if(receipt?.capacity)receipt.resolved=dmg
  if(v.key==='tall'&&(kind==='crush'||kind==='bossCharge'))v.crushAt=t
  if(!execute&&!transferShell&&v.type==='p'&&dmg>=v.hp+(v.shell||0)+(v.guardHp||0)&&sacrifice(g,v,side,source))return 0
  if(kind==='devour'&&v.beanLeft)settleBean(g,v,true)
  const before=v.armor||0,body=v.hp-before
  if(receipt)receipt.hadShield=!!(before&&CARDS[v.key].screen)
  let absorbed=0
  if(!execute&&v.type==='p'&&v.shell>0){
    // PlantDamageDistribution.transfer_shell 在护壳破碎时仍消费整次宿主伤害。
    absorbed=Math.min(transferShell?2*dmg:dmg,v.shell)
    v.shell-=absorbed;dmg=transferShell?0:dmg-absorbed
    if(!v.shell){
      shellDeath(g,v)
      emit(g,'clank',v.x,v.y,{key:'pumpkin',uid:v.uid})
    }
  }
  const shellPaid=absorbed
  if(!execute&&dmg>0&&v.guardHp>0){
    const n=Math.min(v.guardHp,dmg)
    v.guardHp-=n;dmg-=n;absorbed+=n
  }
  const guardPaid=absorbed
  if(v.beanLeft&&!v.beanLevel&&kind!=='devour')beanHit(g,v,dmg,kind)
  if(before>0&&kind!=='bypass'&&!snapExecute&&!bodyLoss){
    const a2=CARDS[v.key].screen
    if(!(a2&&kind==='under')){
      const mod=execute?1:1-gearReduction(v)
      const hit=Math.min(before,Math.round(dmg*mod))
      absorbed+=hit
      if(!(a2&&kind==='pierce'))dmg=kind==='bowling'||hit<before?0:Math.max(0,dmg-Math.round(hit/mod))
      v.armor-=hit;v.hp-=hit
      if(!v.armor&&!execute&&v.key!=='digger'&&!(paperAsh&&body-dmg<=threshold(v)))breakItem(g,v)
      // 同次命中的余量继续消耗刚补上的雪甲或头盔。只有原甲耗完、确实换甲时才重入。
      if(hit===before&&!execute&&v.level&&(v.key==='rocket'||v.key==='frostimp')){
        while(dmg>0&&v.armor>0){
          const paid=Math.min(v.armor,dmg)
          v.armor-=paid;v.hp-=paid;absorbed+=paid;dmg-=paid
          if(!v.armor)breakItem(g,v)
        }
      }
      if(v.inv>t&&!execute&&!paperAsh)dmg=0
    }
  }
  if(v.key==='neonbackup'&&!v.encore&&!v.recovered&&!execute&&dmg>=body){
    v.recovered=true;v.inv=v.downUntil=t+100
    v.hold=t+100
    pose(g,v,'recovery',100)
    dmg=Math.max(0,body-1)
  }
  const loss=Math.min(body,dmg),taken=absorbed+loss
  if(v.beanLeft&&v.beanLevel)beanLoss(g,v,body,loss,absorbed-guardPaid,kind)
  if(receipt?.capacity)receipt.unspent=Math.max(0,dmg-loss)
  if(taken>0&&(v.ghostFire||v.explosiveFire)&&(kind==='burn'||receipt?.fireSplash))
    triggerFire(g,v,source)
  if(v.sunInfusion&&v.side==='z'&&taken>0)infusionHit(g,v,taken)
  if(receipt&&taken>0)receipt.recipient=v.uid
  v.hp-=loss
  if(v.level&&v.key==='statue'&&loss&&!execute)statueCrack(g,v)
  if(v.level&&v.key==='bull'&&before>v.armor&&!execute)bladeResponse(g,v,before)
  if(v.key==='guardnut'&&loss>0&&side==='z'&&!v.echo&&!execute)guardNeighbors(g,v,loss)
  if(!execute&&v.level&&taken>0){
    if(v.key==='football'||v.key==='icecar'||v.key==='yeti')v.tierHits=(v.tierHits||0)+1
    if(v.type==='p')suffered(g,v,loss,taken-shellPaid)
    v.lastHit=t
  }
  v.hit=t+3
  if(side)g[side].stat.damage+=taken
  // Compare body alone, even when a Real strike leaves the screen intact.
  // Echoes use the independent, reduced pool supplied by the queen.
  const deathHP=v.type==='z'?threshold(v):0
  if(body-loss<=deathHP){
    if(receipt)receipt.casualty=v.uid
    if(!execute&&v.key==='fusion')reactions(g,v,loss,before)
    defeat(g,v,side,kind,source,!receipt||receipt.target===v.uid)
  }else if(!execute){
    if(v.commander&&loss>0)phaseCrossed(g,v)
    if(v.key==='loom'&&loss>0)loomHit(g,v,ash)
    reactions(g,v,loss,before)
    if(v.seedFire&&taken>0)spreadFire(g,v,false)
  }
  if(v.resin&&kind!=='sapEcho'&&!execute)sapEcho(g,v,taken,side,source)
  return taken
}
function coldImmune(v){
  return v.burrow||v.rising||v.stone||v.key==='grave'||CARDS[v.key].fixed&&!v.commander||
    v.key==='bobsled'||v.key==='icecar'||v.key==='fusion'||v.key==='loom'
}
export function slow(g,v,duration){
  if(coldImmune(v)||v.hp<=0)return
  if(v.key==='explorer')v.charge=0
  v.slow=Math.max(g.tick+duration,v.slow||0)
}
export function canFreeze(v){
  return !coldImmune(v)&&v.hp>0&&!hasSpring(v)&&!v.air&&v.key!=='hunter'&&v.key!=='ski'&&v.key!=='caveman'
}
export function freeze(g,v,duration){
  if(coldImmune(v)||v.hp<=0)return
  if(hasSpring(v)||v.jump?.imp||v.landingUntil>g.tick){slow(g,v,duration);return}
  if(v.air||v.key==='hunter'||v.key==='ski'||v.key==='caveman'){
    slow(g,v,2*duration);return
  }
  if(v.key==='explorer')v.charge=0
  duration=hardTime(g,v,duration)
  if(!duration)return
  v.stun=Math.max(g.tick+duration,v.stun||0)
  if(CARDS[v.key].haze)v.frozenUntil=Math.max(v.frozenUntil||0,g.tick+duration)
}
export function target(g,y,amount,source,fraction=1){
  if(source)amount=promotionPower(g,'p',source,tarotDamage(g,'p',source,amount))
  if(y<0||y>=ROWS||g.targets[y]<=0||!amount)return
  if(g.finishCheck)g.finishCheck.hits.push({y,d:amount,f:fraction})
  const dmg=Math.min(g.targets[y],amount)
  g.targets[y]-=dmg
  g.p.stat.damage+=dmg
  if(g.targets[y]===0){
    if(rally(g,y)){
      justiceLost(g,'z')
      // 这批命中打掉了后备。破门同帧裁判只累计新靶受到的伤害。
      const finish=g.finishCheck
      if(finish){
        finish.targets[y]=g.targets[y]
        finish.hits=finish.hits.filter(v=>v.y!==y)
      }
      return
    }
    g.p.stat.broken++
    justiceLost(g,'z')
    emit(g,'break',COLS,y)
  }else emit(g,'target',COLS,y)
}
