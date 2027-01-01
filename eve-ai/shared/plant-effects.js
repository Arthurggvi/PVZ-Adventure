// 非飞行技能。把目标锁定、原动作命中标记与脱手后的独立效果分开。
import {coversLane,laneGap,nearestLane} from './lanes.js'
import {CARDS, COLS, ROWS, TICK_RATE as HZ} from './cards.js'
import {attackable, summoned, byId, crackIce, disarm, emit, canFreeze, freeze, job, pose, slow, target, vanish, wound, zone} from './field.js'
import {cancelBounce,guardedMine,hasSpring} from './spring.js'
import {hasTroops,hostile,nearHeat} from './aim.js'
import {roll,sprout} from './plant-placement.js'
import {around,bodyMax,maxHp,stat} from './promotions.js'
import {units} from './promotion-book.js'
import {origin} from './promotion-damage.js'
import {drop} from './drops.js'
import {pushAllowance} from './promotion-control.js'
import {restorePlants} from './promotion-tick.js'
import {attackRate,burn,knock,stun,statusJob} from './promotion-status.js'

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
function blast(g,x,y,key,owner,secondary=false){
  const line=key==='pepper',doom=key==='doom',mine=key==='mine',squash=key==='squash',level=owner?.level||0
  const rows=line&&level>=2||mine&&level>=3?1:doom?3:key==='cherry'?1:0
  const r=doom?250:mine?60:115
  const damage=squash&&secondary?900:level===4&&(line||key==='cherry')?3600:1800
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
      squash?dx>.75:!line&&squareDist(Math.max(0,dx-.25),Math.max(0,dy-.4))>r*r)continue
    landed=true
    wound(g,v,damage,'p',squash||mine?'blast':'ash',owner)
    if(doom&&level>=2){
      if(v.hp>0){
        v.fragile=100;v.degrade=Math.max(v.degrade||0,.3)
        v.fearUntil=g.tick+5*HZ
        burn(g,v,owner,5)
      }else if(level>=3)job(g,'promotion',1,{effect:'doom',x:Math.round(v.x),y:v.y,owner:origin(owner)})
    }
  }
  if(line){
    g.zones=g.zones.filter(a=>a.kind!=='ice'||Math.abs(a.y-y)>rows)
    if(level>=3)for(let row=Math.max(0,y-1);row<=Math.min(ROWS-1,y+1);row++){
      const fire=g.zones.find(a=>a.kind==='fireLine'&&a.y===row)
      const data={kind:'fireLine',x,y:row,end:g.tick+5*HZ,next:g.tick,owner:origin(owner)}
      if(fire)Object.assign(fire,data)
      else g.zones.push(data)
    }
  }
  if(doom&&!level)zone(g,'crater',x,y,180*HZ)
  if(key==='cherry'&&level>=3&&!secondary)job(g,'promotion',Math.round(.55*HZ),{effect:'cherry',x,y,owner:origin(owner)})
  if(squash&&level>=2&&!secondary){
    const point={x:Math.round(x),y}
    if(landed)quake(g,point,1,1.5,2)
    if(level>=3){
      const cells=[]
      for(let dx=-1;dx<=1;dx++)for(let dy=-1;dy<=1;dy++){
        const xx=point.x+dx,yy=y+dy
        if(xx>=0&&xx<COLS&&yy>=0&&yy<ROWS)cells.push({x:xx,y:yy})
      }
      for(let i=0;i<6&&cells.length;i++){
        const busy=cells.filter(a=>g.units.some(v=>hostile(g,v)&&v.key!=='grave'&&v.y===a.y&&Math.round(v.x)===a.x))
        const pool=busy.length?busy:cells
        const cell=pool[roll(g,owner,pool.length)]
        job(g,'promotion',5+i*4,{effect:'squash',...cell,owner:origin(owner)})
      }
    }
    if(level===4)job(g,'promotion',26,{effect:'quake',...point})
  }
  emit(g,'blast',x,y,{key})
}
function quake(g,point,radius,distance,seconds){
  around(g,point,v=>{
    if(v.side!=='z'||v.key==='grave')return
    knock(g,v,distance,10,true)
    stun(g,v,Math.max(0,(v.stun||0)-g.tick)+seconds*HZ)
  },radius)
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
    if(extra)v.deepCold=true
    slow(g,v,20*HZ+extra)
    if(u.level===4){
      wound(g,v,Math.round(.3*bodyMax(v)),'p','bypass',u)
      if(v.hp<=0)continue
      v.fragile=Math.min(100,(v.fragile||0)+50)
    }
    if(v.jump||v.landingUntil>g.tick||v.bomb||!canFreeze(v)||!(v.slow>g.tick))continue
    const before=v.stun||0
    freeze(g,v,(cold?60+roll(g,u,21):80+roll(g,u,41))+extra)
    if(u.level>=3)g.suspendWave=Math.max(g.suspendWave||0,v.stun||0)
    if(v.stun>g.tick||before>g.tick)wound(g,v,20,'p','under',u)
  }
  emit(g,'freeze',u.x,u.y,{key:u.key})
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
    if(score<best){candidate=v;best=score}
  }
  return candidate
}
function magnet(g,u){
  const total=u.level===4?13:u.level>=2?3:1
  let count=0,armor=0
  for(;count<total;count++){
    const v=magnetCandidate(g,u)
    if(!v)break
    armor+=v.ladderHp||v.armor||0
    if(v.ladder)removeLadder(v)
    else if(!disarm(g,v))break
    emit(g,'pull',u.x,u.y,{uid:u.uid,ax:v.x,ay:v.y,key:v.key})
  }
  if(!count){u.cd=g.tick+1;return}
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
function caltrop(g,u){
  const count=u.level===4?g.units.filter(v=>coversLane(v,u.y)&&Math.abs(v.x-u.x)<=57.5/80&&hostile(g,v)&&rolling(v)).length:0
  for(let i=0,n=g.units.length;i<n&&u.hp>0;i++){
    const v=g.units[i]
    if(!coversLane(v,u.y)||Math.abs(v.x-u.x)>57.5/80||!hostile(g,v)||!rolling(v))continue
    if(v.steel||v.key==='punch'&&v.embedded){
      if(v.key==='punch')disarm(g,v)
      else wound(g,v,Math.max(v.hp,1800),'p','tire',u)
      if(u.key==='rock')wound(g,u,50,'z','crush',v)
      else vanish(g,u)
      emit(g,'tire',v.x,v.y,{key:v.key})
    }else{
      const damage=20*stat(u,'damage')*(1+Math.min(5,count))+(u.level>=3?.05*Math.max(0,maxHp(v)-v.hp):0)
      wound(g,v,Math.round(damage),'p','under',u)
      if(u.level>=2)knock(g,v,12/80)
    }
  }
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
  const eat=v=>{
    if(v.inv>g.tick||!hostile(g,v))return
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
    if(v.x<u.x-.25||v.x>u.x+3.25||laneGap(v,u.y)>1||!hostile(g,v))continue
    if(knock(g,v,2,12,true))job(g,'promotion',12,{effect:'impact',uid:v.uid,owner:origin(u)})
  }
  emit(g,'munch',u.x,u.y,{key:u.key})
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
          drop(g,'p',2*CARDS[v.key].cost,x,y,u.uid)
        }
        if(v.hp<=0){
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
      if(v&&v.side==='z')wound(g,v,900,'p','blast',owner)
      return true
    }
    case 'puff':sprout(g,'puff',x,y,a.level);return true
    case 'living':{
      const choices=Object.keys(units).filter(k=>units[k].mode==='book'&&!CARDS[k].quick&&!CARDS[k].requires&&!(g.sudden&&CARDS[k].producer))
      if(choices.length)sprout(g,choices[a.seed%choices.length],x,y,4)
      return true
    }
    case 'squash':case 'cherry':blast(g,x,y,a.effect,owner,true);return true
    case 'quake':quake(g,a,2,1,3);return true
    case 'doom':
      for(let i=0,n=g.units.length;i<n;i++){
        const v=g.units[i]
        if(!hostile(g,v,'all')||v.key==='grave')continue
        const dx=Math.abs(Math.round(v.x)-x),dy=laneGap(v,y)
        if(!dx||!dy)wound(g,v,900,'p','ash',owner)
        if(owner.level===4&&dx<=1&&dy<=1)wound(g,v,900,'p','ash',owner)
      }
      emit(g,'blast',x,y,{key:'doom'})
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
  if(!a){
    onlyUnits ||= hasTroops(g,u)
    if(level&&!repeat)job(g,'promotion',2,{effect:'reed',x:u.x,y:u.y,owner,onlyUnits})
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
        emit(g,'bolt',x,y,{ax:COLS,ay:row,key:'reed'})
        target(g,row,CARDS.reed.damage,owner)
        visited.push(-1-row);next.push({x:COLS,y:row})
        continue
      }
    }
    if(!q)break
    visited.push(q.uid)
    const at={x:q.x,y:nearestLane(q,y)}
    next.push(at)
    emit(g,'bolt',x,y,{ax:q.x,ay:at.y,key:'reed'})
    wound(g,q,CARDS.reed.damage,'p','under',owner)
    if(level>=2)around(g,q,v=>{
      if(v!==q&&v.key!=='grave'&&hostile(g,v)&&squareDist(v.x-q.x,v.y-q.y)<=96**2)
        wound(g,v,Math.round(CARDS.reed.damage*.3),'p','under',owner)
    },1.2,1)
  }
  const depth=(a?.depth||0)+1
  if(next.length&&depth<4)job(g,'reedArc',2,{nodes:next,visited,owner,depth})
}

// Flame travels in two bands. The second band rechecks its lane and cannot hit
// a moving target twice. The promoted muzzle extends this band by two cells.
export function breathe(g,x,y,seen=null,onlyUnits=false,owner){
  const level=owner?.level||0,hit=seen||[]
  const src={key:'snap',x,y,level}
  onlyUnits ||= hasTroops(g,src)
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(onlyUnits&&v.key==='grave')continue
    if(!nearHeat(src,v)||(!seen?v.x>x+1.24:v.x<x+.76)||hit.includes(v.uid))continue
    if(v.iceShell>0){crackIce(g,v,3000);continue}
    if(!hostile(g,v,'air'))continue
    hit.push(v.uid)
    ignite(v)
    const power=level>=4?1.5:level>=3?1.15:1
    const armor=level>=2&&v.armor>0?2:1
    const execute=level>=3&&v.key!=='grave'&&v.hp-(v.armor||0)<bodyMax(v)*.2
    const damage=execute?1000000:Math.round(CARDS.snap.damage*power*armor)
    wound(g,v,damage,'p',level===4||execute?'bypass':'direct',owner)
    if(execute)emit(g,'burn',v.x,v.y,{key:'snap'})
  }
  if(!seen){
    emit(g,'snap',x,y,{key:'snap'})
    job(g,'flame',4,{x,y,hit,onlyUnits,owner:owner&&origin(owner)})
  }
}
