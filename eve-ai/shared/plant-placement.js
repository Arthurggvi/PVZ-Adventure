// 对战以整数帧推进。每株的随机流可随快照序列化，与资源掉落的随机数相互独立。
import {CARDS, FRONT, ROWS, TICK_RATE as HZ} from './cards.js'
import {byId, emit, graveAt, job, plantAt, pose, vanish, summoned} from './field.js'
import {drop, productionDelay} from './drops.js'
import {front} from './tarot.js'
import {promotedAwake,bodyMax,around} from './promotions.js'
import {charm} from './promotion-status.js'
import {grantGuard} from './promotion-zombie.js'
import {payHealth} from './promotion-damage.js'
import {chargeDuration} from './promotion-volley.js'
import {guardNeighbors} from './path-plants.js'
import {grantSun} from './sun-bean.js'

// CoffeeBean_idle + crumble 触发点，再加宿主三段伸缩。见 plant_000_base.gd。
const beanOpen=25,stretch=30
export const COFFEE_TICKS=beanOpen+stretch

export function roll(g,u,n) {
  let r=u.pulseSeed??(g.seed^Math.imul(u.uid+1,0x9e3779b1))
  r=(Math.imul(r,1664525)+1013904223)>>>0
  u.pulseSeed=r
  return Math.floor((r/4294967296)*n)
}

export function plantPriceError(g,key) {
  // 阳光、冷却与死斗禁产全部走战斗入口，不另设生产数量限制。
  return ''
}

const fitsShell=k=>k!=='mine'&&k!=='spike'&&k!=='rock'&&k!=='pumpkin'&&!CARDS[k].quick
// null 表示合法的重叠或越线操作，普通格子继续由战斗入口检查。
export function plantSpotError(g,key,x,y) {
  const FRONT=front(g,'p',y,key),level=g.p.levels?.[key]||0
  if(g.zones.some(a=>a.kind==='crater'&&a.x===x&&a.y===y&&a.end>g.tick))return '坑洞还未恢复'
  if(key==='gravebuster'){
    const recycle=plantAt(g,x,y)
    if(level>=3&&recycle&&!recycle.echo&&!CARDS[recycle.key].quick&&!(recycle.travel>g.tick||recycle.iceShell>0))return null
    if(!graveAt(g,x,y))return level>=3?'请选择植物或墓碑':'请瞄准墓碑'
    return plantAt(g,x,y)?'那里正在吞碑':null
  }
  if(key==='pumpkin'){
    const v=plantAt(g,x,y)
    if(!v)return '' // 允许先放下空壳，空地仍检查前线、冰道和坑洞。
    if(v.key==='pumpkin'||v.shell>0)return '已有南瓜头'
    if(x>=FRONT||v.side!=='p'||v.echo||!fitsShell(v.key)||v.bomb)return '这株不能套南瓜头'
    if(v.travel>g.tick||v.iceShell>0||v.ladder)return '无法套上南瓜头'
    return null
  }
  const req=CARDS[key].requires
  if(!req&&key!=='coffee'){
    if(x<FRONT&&fitsShell(key)){
      const shell=plantAt(g,x,y)
      if(shell?.key==='pumpkin'&&!shell.echo&&!shell.ladder&&!(shell.travel>g.tick||shell.iceShell>0)){
        if(g.zones.some(a=>a.kind==='ice'&&a.x===x&&a.y===y&&a.end>g.tick))return '冰道上不能种植'
        return null
      }
    }
    return ''
  }
  if(x>=FRONT)return '请点己方植物'
  const u=plantAt(g,x,y)
  if(!u||u.echo||u.side!=='p'||(req&&u.key!==req))
    return req?'请点'+CARDS[req].name:'请点睡菇'
  if(u.travel>g.tick||u.waking>g.tick)return '动作尚未完成'
  if(u.iceShell>0)return '植物被冰封'
  if(key==='coffee'&&!u.asleep&&level<3)return '请点睡菇'
  return null
}

const basicShooter=new Set(['pea','repeat','gatling','snow','cactus','three','star','puff','scaredy','fume','gloom','cabbage','corn','melon','winter'])
function start(g,u){
  const k=u.key,t=g.tick
  if(k==='twin'&&u.cropSlot)return
  u.cd=t
  // 原生攻击组件在首次检测到目标时等待 0~1/3 周期。不会在无目标时暗中走完。
  if(basicShooter.has(k)&&!(k==='gatling'&&u.level>=3||k==='gloom'&&u.level===4))u.prime=true
  if(k==='mine'){u.armed=u.level>=2;u.cd=u.armed?t:t+15*HZ}
  if(k==='blover'){u.cd=t+9;u.expires=t+2*HZ;pose(g,u,'atk',16)}
  if(k==='gravebuster'){
    const target=graveAt(g,u.x,u.y)||plantAt(g,u.x,u.y)
    if(!target||target===u){vanish(g,u);return}
    const duration=u.level?60:90
    u.cd=t+duration;u.eat=target.uid
    if(u.level)u.inv=u.cd+1
    pose(g,u,'atk',duration)
  }
  if(k==='cherry'||k==='pepper'||k==='freeze'||k==='doom'){
    u.cd=t+HZ
    pose(g,u,'atk',HZ)
  }
  if(k==='citron'){
    const duration=chargeDuration(g,u)
    u.chargeTicks=duration;u.chargeStart=t
    u.cd=t+duration
    pose(g,u,'charge',duration)
  }
  if(k==='snap')u.cd=t+10
  if(k==='boom')u.cd=t+30
  if(k==='sap'||k==='apple'||k==='pepperpult')u.cd=t+HZ
  if(k==='split'){
    const remaining=roll(g,u,151)
    u.rearOnly=remaining<=25
    u.cd=t+Math.max(1,Math.ceil((u.rearOnly?remaining:remaining-25)/5))
  }
  if(k==='thyme')u.cd=t+2
  if(k==='seeker'){u.cd=t+15;pose(g,u,'atk',34)}
  if(k==='bloom'){u.cd=t+15;pose(g,u,'atk',49)}
  if(k==='sunshroom'||k==='twin'){
    u.cd=t+productionDelay(g,u,true)
  }
}

// 只有实际成功支付的种植会到这里。镜像没有独立的出牌、升级和生产事务。
export function afterPlant(g,u,free=false) {
  if(u.echo)return
  const d=CARDS[u.key]
  if(u.key==='bloom'&&u.level){
    if(!free){
      grantSun(g,u,[0,300,400,500,650][u.level])
      emit(g,'bloom',u.x,u.y,{uid:u.uid,key:u.key,i:0})
    }
    vanish(g,u)
    return
  }
  if(u.key==='guardnut'&&u.level)guardNeighbors(g,u)
  if(u.key==='rock'&&u.level)g.rockBeds=true
  if(!free){
    const discounted=!!g.p.rebate?.[u.key]
    if(discounted)delete g.p.rebate[u.key]
    if(u.key==='sunshroom'&&u.level>=2&&!discounted){
      g.p.cd.sunshroom=g.tick
      const rebate=g.p.rebate??={}
      rebate.sunshroom=25
    }
  }
  const outer=plantAt(g,u.x,u.y)
  if(!u.spread&&outer!==u&&outer?.key==='pumpkin'&&fitsShell(u.key)){
    u.shell=outer.hp
    if(outer.level){u.shellLevel=outer.level;u.shellMax=bodyMax(outer);u.shellBorn=outer.born}
    if(outer.guardHp>0)u.guardHp=outer.guardHp
    vanish(g,outer,'upgrade')
  }
  if(d.economy)return
  if(u.key==='pumpkin'){
    const host=outer
    if(host===u)return
    host.shell=u.hp
    if(u.level){host.shellLevel=u.level;host.shellMax=bodyMax(u);host.shellBorn=u.born}
    g.units.splice(g.units.indexOf(u),1)
    return
  }
  if(u.key==='coffee'){
    const host=plantAt(g,u.x,u.y)
    // 豆壳第 25 帧打开，宿主每 10 帧纵向缩放至 .8、1.2、1，结束才永久醒来。
    let granted=false
    around(g,host,q=>{
      if(q===u||q.type!=='p'||q.echo||q.iceShell>0||q.waking>g.tick||CARDS[q.key].quick&&!q.asleep)return
      // coffee_bean_use_plan.gd 按唤醒前的状态合并支付，死亡目标不得领盾或触发额外冷却。
      const fraction=(u.level===4?.2:0)+(!q.asleep&&u.level>=3?.1:0)
      if(!payHealth(g,q,fraction))return
      if(q.asleep){
        q.waking=g.tick+COFFEE_TICKS
        job(g,'coffee',COFFEE_TICKS,{uid:q.uid})
      }else if(u.level>=3){
        q.coffeeEnd=g.tick+10*HZ
        emit(g,'wake',q.x,q.y,{key:q.key,uid:q.uid})
      }
      if(u.level===4){
        grantGuard(g,q,2000);granted=true
      }
    },u.level>=2?1:0)
    if(granted)g.p.cd.coffee+=5*HZ
    // 豆子只在显示层叠加，逻辑层里原蘑菇仍是唯一可被吃、铲或抓走的单位。
    g.units.splice(g.units.indexOf(u),1)
    return
  }
  if(d.mushroom)u.asleep=!promotedAwake(u.key,u.level)
  // 阳光菇的睡眠只禁眨眼、生产，GrowTimer 独立推进。
  if(u.key==='sunshroom'){
    u.growAt=g.tick+100*HZ
    job(g,'mature',100*HZ,{uid:u.uid,plant:true})
  }
  if(d.requires){
    const base=plantAt(g,u.x,u.y)
    if(base.level&&(u.key==='gatling'||u.key==='twin'||u.key==='rock'))u.baseLevel=base.level
    if(u.key==='twin'&&(u.level||u.baseLevel)){
      // 保留花头的生产随机流和本轮倒计时，部署收益不推进增产计数。
      for(const field of ['cropSlot','cropAt','cropCount','cropOffset','cropBonus','cd'])
        if(base[field]!=null)u[field]=base[field]
      if(u.level&&!free)twinSun(g,u,twinCount(u.level),0,0)
    }
    if(d.mushroom)u.asleep=!!base.asleep
    if(base.shell>0){
      u.shell=base.shell
      if(base.shellLevel){u.shellLevel=base.shellLevel;u.shellMax=base.shellMax;u.shellBorn=base.shellBorn??base.born}
    }
    if(base.guardHp>0)u.guardHp=base.guardHp
    if(base.ladder){u.ladder=true;u.ladderHp=base.ladderHp;u.ladderMute=base.ladderMute}
    vanish(g,base,'upgrade')
  }
  if(!u.asleep)start(g,u)
  if(u.key==='puff'&&u.level===4&&!free)for(const [dx,dy] of [[1,0],[-1,0],[0,1],[0,-1]])
    sprout(g,'puff',u.x+dx,u.y+dy,u.level)
  if(u.key==='hypno'&&u.level>=3&&!u.asleep)around(g,u,q=>{
    if(Math.abs(Math.round(q.x)-u.x)<=1)charm(g,q,u)
  },1.5,1)
}
export function sprout(g,key,x,y,level,spread=false){
  if(x<0||x>=front(g,'p',y,key)||y<0||y>=ROWS||plantSpotError(g,key,x,y))return
  if(!spread&&plantAt(g,x,y)||spread&&g.units.some(q=>q.hp>0&&q.spread&&q.x===x&&q.y===y))return
  if(g.zones.some(a=>a.x===x&&a.y===y&&a.kind==='ice'&&a.end>g.tick))return
  const q=summoned(g,key,x,y,0,level)
  if(!q)return
  if(spread)q.spread=true
  afterPlant(g,q,true)
  emit(g,'grow',x,y,{key,uid:q.uid})
  return q
}
export function wake(g,id){
  const u=byId(g,id)
  if(!u?.asleep||u.waking!==g.tick)return
  u.waking=0;u.asleep=false
  start(g,u)
  emit(g,'wake',u.x,u.y,{uid:u.uid,key:u.key})
}

export function mature(g,u){
  if(!u||u.grown||u.key!=='sunshroom')return
  u.grown=true
  if(u.level>=3&&!u.echo&&!g.sudden)for(let n=1;n<=3;n++)for(const [dx,dy] of [[n,0],[-n,0],[0,n],[0,-n]]){
    if(u.x+dx===u.x&&u.y+dy===u.y)continue
    sprout(g,'sunshroom',u.x+dx,u.y+dy,u.level,true)
  }
  if(u.level===4&&!u.echo)for(const key of g.p.deck){
    const left=g.p.cd[key]-g.tick
    if(left>0)g.p.cd[key]=g.tick+Math.ceil(left/2)
  }
  if(!u.asleep)pose(g,u,'grow',HZ)
  emit(g,'grow',u.x,u.y,{uid:u.uid,key:u.key})
}
const twinCount=level=>level===4?6:level>=2?4:2
function twinSun(g,u,n,head,bonus,offset=0){
  for(let i=0;i<n;i++){
    const side=head||(i%2?1:-1)
    drop(g,'p',25+(i?0:bonus),u.x+side*.2,u.y,u.uid,offset)
  }
}
function twins(g,u){
  const count=twinCount(u.level),split=u.level>=3
  if(u.secondCrop&&g.tick>=Math.ceil((u.cropAt+u.cd)/2)){
    twinSun(g,u,count/2,1,0)
    delete u.secondCrop
  }
  if(g.tick<u.cd)return
  const bonus=(u.baseLevel>=2?25:0)+(u.cropBonus||0)
  twinSun(g,u,split?count/2:count,split?-1:0,bonus,-(u.cropOffset||0))
  if(u.baseLevel>=3)u.cropBonus=Math.min(100,(u.cropBonus||0)+15)
  let dt=productionDelay(g,u)
  if(split){
    // 交替向上、向下取整，避免 20 Hz 的半帧余量在长局中累积。
    const ticks=dt+(u.cropHalf||0)
    dt=Math.ceil(ticks/2)
    u.cropHalf=ticks-2*dt
    u.secondCrop=true
  }
  u.cd=g.tick+dt
}
export function produce(g,u) {
  if(u.echo)return
  if(u.key==='twin'&&(u.level||u.baseLevel)){twins(g,u);return}
  const t=g.tick
  if(u.key==='bloom'){
    // 30 FPS 素材的第 20、29、38 帧在 20 Hz 下错开，起手另有 0.05 秒。
    if(t<u.cd)return
    const i=u.blooms||0
    if(i===3){vanish(g,u);return}
    // goldbloom_sun_component.gd 中最后一朵只产基础值的 2/3。
    drop(g,'p',i===2?50:75,u.x,u.y,u.uid)
    u.blooms=i+1
    u.cd=t+[6,6,22][i]
    emit(g,'bloom',u.x,u.y,{uid:u.uid,key:u.key,i})
    return
  }
  if(t>=u.cd){
    const twin=u.key==='twin'
    const offset=-(u.cropOffset||0)
    const value=twin||u.grown?25:15
    drop(g,'p',u.key==='sunshroom'&&u.level>=2?Math.round(value*1.5):value,u.x,u.y,u.uid,offset)
    if(twin)drop(g,'p',25,u.x,u.y,u.uid,offset)
    u.cd=t+productionDelay(g,u)
  }
}
