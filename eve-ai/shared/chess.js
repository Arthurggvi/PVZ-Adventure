import {immune} from './promotion-damage.js'
import {hardTime,disarmActions} from './promotion-control.js'
import {front} from './tarot.js'
import {units as book,seconds} from './promotion-book.js'
import {careerPromoted} from './career-time.js'
import { CARDS, COLS, ROWS, FRONT, TICK_RATE as HZ } from './cards.js'
import { coversLane, spanArea } from './lanes.js'
import { cancelBounce } from './spring.js'
import { byId, attackable, wound, emit, summoned } from './field.js'

// 每轮双方拿到同一组牌。按对局种子、轮次抽取，不消耗其它战斗随机数。
export const ROOK=0,BISHOP=1,KNIGHT=2,QUEEN=3,KING=4,PAWN=5
export const PAWN_TIME_LABEL=seconds.join(' / ')+' 秒'
export const TALENTS=[
  {name:'贯城炮',wind:24,value:[900,1200,1500]},
  {name:'折光审判',wind:18,value:[8,10,12]},
  {name:'双将',wind:18,value:[90,150,210]},
  {name:'镜中换位',wind:18,value:[6,8,10]},
  {name:'王车易位',wind:4,value:[240,330,420]},
  {name:'升变',wind:0,value:[1,1,1]}
]
// 先等一分钟，此后每 45 秒发一轮。决胜补给提速独立于棋技。
export const FIRST_STAR=60*HZ, STAR_INTERVAL=45*HZ, FINAL_INTERVAL=STAR_INTERVAL
export const STAR_RAMP=120*HZ
export const fieldStar=(start)=>({wave:0,tier:1,face:[],next:start+FIRST_STAR})
export const relocates=sign=>sign===BISHOP||sign===KNIGHT||sign===QUEEN
export const power=(sign,tier)=>TALENTS[sign].value[tier-1]
export function explain(sign,tier) {
  const a=power(sign,tier)
  return ['贯穿 · 共享 '+a,'斜移折射 · 定身 '+a+' 秒','震晕 1 秒 · 护盾 '+a+' · 缴械 '+(1.5+.5*tier)+' 秒 · 双将追击','留影 '+a+' 秒 · 可换回','同路易位 · 十字净化 · 护盾 '+a,'选择手牌升变 · '+PAWN_TIME_LABEL][sign]
}
const sides=['p','z']
export const starsFor=(g,side)=>g[side]?.stars||g.star
function roll(g,b,owner){
  const n=++b.wave
  // 等级按战斗时间同步。星星多发的轮次不提前解锁三级主教。
  const round=1+Math.floor((g.tick-g.start-FIRST_STAR)/STAR_INTERVAL)
  b.tier=round>=6?3:round>=3?2:1
  let x=(g.seed^Math.imul(n,0x9e3779b1))>>>0
  x=Math.imul(x^(x>>>16),0x7feb352d)
  x=Math.imul(x^(x>>>15),0x846ca68b)
  x=(x^(x>>>16))>>>0
  // 攻击、机动、支援各一。若上轮完全相同，轮换其中一项。
  const next=[x&1,2+(x>>1&1),4+(x>>2&1)]
  if(next.every((v,i)=>v===b.face[i]))next[(x>>>4)%3]^=1
  // 星星保留本轮的三枚，再从另外三枚中取两枚。两边都持有时按
  // 同一种子拿到同一套，使用记录和冷却各自独立。避免连续两轮缺同一枚。
  if(owner){
    let omit=(x>>>8)%3
    if(b.face.length===5&&!b.face.includes(next[omit]^1))omit=(omit+1+(x>>>11&1))%3
    for(let i=0;i<3;i++)if(i!==omit)next.push(next[i]^1)
  }
  b.face=next;b.at=g.tick
  const haste=owner?1+Math.min(4,Math.floor((g.tick-g.start)/STAR_RAMP))/4:1
  b.next=g.tick+Math.ceil(STAR_INTERVAL/haste)
  for(const s of sides){
    if(owner?s!==owner:g[s].stars)continue
    const p=g[s]
    p.ability=g.tick;p.chosen=-1;p.usedSigns=0
  }
  if(owner||sides.some(s=>!g[s].stars))emit(g,'deal',(COLS-1)/2,(ROWS-1)/2,{wave:n,tier:b.tier,side:owner||''})
}
export const square=u=>Math.round(u.x)
export const cell=(x,y)=>Number.isInteger(x)&&Number.isInteger(y)&&x>=0&&x<COLS&&y>=0&&y<ROWS
export const frozenCell=(g,x,y)=>g.zones.some(a=>a.kind==='ice'&&a.y===y&&a.x===x&&a.end>g.tick)
export function mobile(g,u,side,sign=KNIGHT) {
  if(!u||u.side!==side||u.type!==side||u.hp<=0||u.x<-.45||u.x>=COLS-.5||u.born>g.tick)return false
  if(u.fling&&u.travel>g.tick)return false
  if(u.shift||u.laneShift?.until>g.tick||u.slide||u.climbing>g.tick||u.asleep||u.waking>g.tick||u.iceShell>0||u.burrow||u.rising||u.aboard||u.warpUntil>g.tick||u.embedded||u.launching||u.downUntil>g.tick||u.air||CARDS[u.key].fixed)return false
  if(u.echo||u.dukeGrave||u.key==='barrier'||u.key==='fungus'||u.key==='bungee'||u.stone||u.bomb||u.jump||u.dropping||CARDS[u.key].quick)return false
  if(sign!==KING&&(u.stun>g.tick||u.hold>g.tick||u.haze?.mode==='down'))return false
  if(relocates(sign)){
    if(u.key==='fusion'||u.key==='loom'||u.side==='z'&&u.x<1.5)return false
    if(u.push&&byId(g,u.push)?.stone===u.uid)return false
  }
  return true
}
// 五枚棋子同轮各用一次。第一枚免费，额外棋技消耗本方资源。
// 回程和追击从 startCast 的 follow 分支进入，不占新棋子。
export const STAR_FEES=Object.freeze([0,25,50,75,100])
export function skillPrice(s){
  if(s.tarot!=='star'||!s.usedSigns)return 0
  let used=0
  for(let bits=s.usedSigns;bits;bits&=bits-1)used++
  return STAR_FEES[used]||0
}
export const starGap=b=>Math.ceil((b.next-(b.at??b.next-STAR_INTERVAL))/STAR_FEES.length)
export function available(g,side,sign){
  const s=g[side]
  return !!s&&g.phase==='battle'&&!s.cast&&starsFor(g,side).face.includes(sign)&&s.ability<=g.tick&&s.money>=skillPrice(s)&&
    !(sign===PAWN&&s.training)&&!(s.usedSigns&(1<<sign))&&(s.tarot==='star'||s.chosen<0)
}
function spatialError(g,side,u,sign,x,y) {
  if(!cell(x,y))return '请选择落点'
  const a=square(u),b=u.y,dx=Math.abs(a-x),dy=Math.abs(b-y),dist=Math.max(dx,dy)
  if(!dist)return '请选择落点'
  if(side==='p'&&(x>=front(g,side,y,u.key)||frozenCell(g,x,y)||g.zones.some(a=>a.kind==='crater'&&a.x===x&&a.y===y&&a.end>g.tick)))return '不能移到这里'
  const grave=u.key==='grave'
  if(grave&&x<FRONT)return '墓碑不能越线'
  if(side==='z'&&!grave&&(x<2||sign!==BISHOP&&a-x>2))return '无法越过此线'
  if(sign===KNIGHT){
    if(dx*dy!==2)return '请选择亮格'
  }else if(sign===BISHOP){
    if(dx!==dy)return '请沿斜线移动'
  }else if(dist>3||(dx&&dy&&dx!==dy))return '请选择亮格'
  const sx=Math.sign(x-a),sy=Math.sign(y-b)
  for(const v of g.units){
    if(v.hp<=0||u.uid===v.uid||v.key==='bungee')continue
    const vx=square(v)
    if(vx===x&&coversLane(v,y))return '落点被占'
    if(sign===QUEEN||sign===BISHOP)for(let i=1;i<dist;i++)
      if(a+sx*i===vx&&coversLane(v,b+sy*i))return '棋路被挡'
  }
  return ''
}
export function movesFor(g,side,u,sign=starsFor(g,side).face[1]){
  if(!relocates(sign)||!available(g,side,sign)||!mobile(g,u,side,sign))return []
  const out=[]
  for(let y=0;y<ROWS;y++)for(let x=0;x<COLS;x++)
    if(!spatialError(g,side,u,sign,x,y))out.push({x,y,sign})
  return out
}
export function skillArea(sign,x,y,px,py) {
  const dx=Math.abs(x-px),dy=Math.abs(y-py)
  if(sign===KNIGHT)return knightRing(x,y,px,py)
  if(sign===KING)return (dx<.5&&dy<=2)||(dy===0&&dx<=2.45)
  return false
}

const point=v=>[v.x,v.y]
const mark=v=>({x:Math.max(0,Math.min(COLS-1,square(v))),y:v.y})
// A restraint is not a hit. Damage shields do not spend HP. Immunity,
// invulnerability and the promotion control ledger still apply.
export function canBind(g,v,at=g.tick){
  return !['grave','barrier','loom','fusion'].includes(v.key)&&!v.prism&&
    !(v.inv>at||v.chariotUntil>at||v.climbing>at||v.guardUntilCC>at)&&(v.hardLeft==null||v.hardLeft+1e-6>=1)&&!immune(g,v)
}
// The file comes from the departure square, including walking units
// between columns. Keep moving horizontally, reflect vertically once.
const fileOf=x=>Math.max(0,Math.min(COLS-1,Math.round(x)))
export function bishopRay(ax,ay,x,y){
  const origin=Math.round(ax),dx=Math.sign(x-origin),dy=Math.sign(ay-y)
  const ray=[]
  if(!cell(origin,ay)||!cell(x,y)||!dx||!dy||Math.abs(x-origin)!==Math.abs(ay-y))return ray
  for(let a=x+dx,b=y+dy;cell(a,b);a+=dx,b+=dy)ray.push({x:a,y:b})
  return ray
}
// The continuously moving target occupies one square. A cast can hit
// several units in that square but never both diagonals or the return ray.
export function bishopHits(ax,ay,x,y,px,py){
  const origin=Math.round(ax),step=(py-y)*Math.sign(ay-y)
  return step>0&&cell(x,y)&&cell(origin,ay)&&x!==origin&&Math.abs(x-origin)===Math.abs(y-ay)&&
    py>=0&&py<ROWS&&fileOf(px)===x+step*Math.sign(x-origin)
}
export function knightRing(x,y,px,py){
  return Math.max(Math.abs(fileOf(px)-x),Math.abs(py-y))===1
}

function effect(g,kind,side,duration,data){
  const list=g.prism??=[]
  list.push({kind,side,at:g.tick,until:g.tick+duration,...data})
  if(list.length>22)list.shift()
}
function consume(g,s,sign){
  const p=g[s],star=starsFor(g,s)
  const cost=skillPrice(p)
  if(cost){p.money-=cost;p.stat.spent+=cost}
  p.usedSigns=(p.usedSigns||0)|(1<<sign)
  p.chosen=sign
  const more=p.tarot==='star'&&star.face.some(k=>!(p.usedSigns&(1<<k)))
  p.ability=more?Math.min(star.next,g.tick+starGap(star)):star.next
}
export function canSwap(g,side,a,b){
  if(!mobile(g,a,side,KING)||!mobile(g,b,side,KING)||a.y!==b.y)return false
  if(a===b)return true
  for(const v of [a,b]){
    const k=CARDS[v.key]
    if(k.fixed||k.economy||k.producer||v.push||v.key==='fusion'||v.key==='loom'||v.travel>g.tick||
       (side==='p'?v.x>=front(g,side,v.y,v.key):v.x<2))return false
  }
  return true
}
export function startCast(g,side,cmd){
  const {sign,wave,uid}=cmd,p=g[side],star=starsFor(g,side)
  if(cmd.follow)return resolveFollow(g,side,cmd)
  if(wave!==star.wave||!Number.isInteger(sign)||!available(g,side,sign))return '本轮棋子不可用'
  const t=g.tick,tier=star.tier,end=t+TALENTS[sign].wind
  if(sign===PAWN){
    const key=cmd.key
    if(typeof key!=='string'||!p.deck.includes(key))return '请选择卡组中的牌'
    const lv=p.levels?.[key]||0
    if(!book[key]?.steps[lv]||!seconds[lv])return lv?'已升满':'无等阶技能'
    p.training={key,from:t,until:t+HZ*seconds[lv],lv}
    consume(g,side,sign)
    p.stat.steps++
    emit(g,'cast',0,0,{side,sign,key,lv})
    return ''
  }
  {
    const u=byId(g,uid)
    if(!mobile(g,u,side,sign)||u.travel>t)return '请选择己方单位'
    const ax=u.x,ay=u.y,x=relocates(sign)?cmd.x:ax,y=relocates(sign)?cmd.y:ay
    if(relocates(sign)){
      const error=spatialError(g,side,u,sign,x,y)
      if(error)return error
    }
    const c={uid,sign,wave,tier,x,y,ax,ay,start:t,end}
    if(sign===KING&&cmd.partner!=null&&cmd.partner!==uid){
      const ally=byId(g,cmd.partner)
      if(!canSwap(g,side,u,ally))return '无法易位'
      c.partner=point(ally);c.partnerId=ally.uid
    }
    p.cast=c
    u.travel=end
  }
  consume(g,side,sign)
  const {x,y}=p.cast
  emit(g,'cast',x,y,{side,sign,uid})
  return ''
}
function check(g,side){
  const c=g[side].cast
  if(!c||g.tick<c.end)return
  const u=byId(g,c.uid)
  const valid=mobile(g,u,side,c.sign)&&u.y===c.ay&&Math.abs(c.ax-u.x)<.05&&
    (!relocates(c.sign)||!spatialError(g,side,u,c.sign,c.x,c.y))
  return {side,c,u,valid}
}
function ward(g,v,hp,duration){
  v.shield=Math.max(v.shieldEnd>g.tick?v.shield:0,hp)
  v.shieldEnd=Math.max(v.shieldEnd||0,g.tick+duration*HZ)
}
function echo(g,v,tier){
  const d=CARDS[v.key]
  if(d.economy||d.producer||d.summon||g.units.length>=118)return
  const copy=summoned(g,v.key,v.x,v.y,0,v.level||0,true)
  if(!copy)return
  const percent=38+tier*8
  copy.hp=Math.max(1,Math.ceil(v.hp*percent/100))
  copy.armor=Math.min(copy.hp-1,Math.ceil((v.armor||0)*percent/100))
  copy.expires=g.tick+power(QUEEN,tier)*HZ
  copy.echo=true
  copy.cd=Math.max(g.tick+5,v.cd||0)
  for(const k of ['armed','rising','lost','spent','chew','thrown','charge','ammo','phase','fuse','ladder','grown','helmet','reverse','sleep','burrow','air','altitude','embedded','retreat','crushes'])if(k in v)copy[k]=v[k]
  copy.thrown=true;copy.call=copy.expires+1
  return copy
}
function exchange(a,b){
  const {x,y}=a
  cancelBounce(a);cancelBounce(b)
  a.x=b.x;a.y=b.y;b.x=x;b.y=y
}
// 追击和换回可与星星的下一枚并存，按来源分别记账。
function resolveFollow(g,s,cmd){
  const p=g[s],t=g.tick,k=cmd.follow
  if(k!=='strike'&&k!=='return')return '棋子不可用'
  const f=p[k]
  if(!f||t>=f.end||p.cast||f.at!==cmd.at)return '时机已过'
  const a=byId(g,f.uid)
  if(!a||a.side!==s)return '目标已离场'
  if(k==='strike'){
    const v=byId(g,cmd.uid)
    if(!f.targets.includes(cmd.uid)||v?.side===s||!v||!attackable(g,v,'air'))return '请选择被将住的敌人'
    effect(g,'cut',s,15,{a:point(v),b:point(a)})
    wound(g,v,300+150*f.tier,s,'royal')
    emit(g,'chess',v.x,v.y,{side:s,sign:KNIGHT,follow:k})
  }else{
    const b=byId(g,f.echo)
    if(!b||b.side!==s||!b.echo||b.expires<=t)return '镜像已消散'
    if(!mobile(g,a,s,QUEEN)||[a,b].some(v=>v.travel>t||v.warpUntil>t||v.air||v.burrow||v.jump||v.stone||v.slide||v.laneShift?.until>t||v.x<0||v.x>COLS-0.5))return '暂时无法换回'
    effect(g,'swap',s,22,{a:point(a),b:point(b),pair:[a.uid,b.uid]})
    exchange(a,b)
    emit(g,'chess',a.x,a.y,{side:s,sign:QUEEN,follow:k})
  }
  delete p[k]
  return ''
}

function restrain(g,s,accept,duration){
  const t=g.tick,bound=[],spots=[]
  let end=t
  for(const v of g.units){
    if(v.side===s||!accept(v)||!attackable(g,v,'air')||!canBind(g,v))continue
    const span=hardTime(g,v,duration)
    if(!span)continue
    v.stun=Math.max(v.stun||0,t+span)
    bound.push(v.uid);spots.push(point(v))
    end=Math.max(end,v.stun)
    emit(g,'smite',v.x,v.y,{side:s})
  }
  if(bound.length){
    const previous=g[s].holdMarks
    if(previous&&previous.end>t){
      for(const id of previous.targets){
        const u=byId(g,id)
        if(u?.stun>t&&!bound.includes(id)){bound.push(id);end=Math.max(end,u.stun)}
      }
    }
    g[s].holdMarks={at:t,end,targets:bound}
  }
  return spots
}
function verdict(g,s,c){
  const {ax,ay,x,y,tier}=c
  const ray=bishopRay(ax,ay,x,y)
  const spots=restrain(g,s,v=>bishopHits(ax,ay,x,y,v.x,v.y),power(BISHOP,tier)*HZ)
  effect(g,'verdict',s,22,{a:[ax,ay],b:[x,y],ray:ray.map(point),spots})
}
function lance(g,s,c,u){
  const way=s==='p'?1:-1,spots=[]
  let stop=way>0?COLS-.53:-.47,left=power(ROOK,c.tier)
  const line=g.units.filter(v=>v.side!==s&&coversLane(v,u.y)&&(v.x-u.x)*way>=-.34&&attackable(g,v,'air'))
  line.sort((a,b)=>(a.x-b.x)*way||a.uid-b.uid)
  for(const v of line){
    const cost=v.hp+(v.shell||0)+(v.guardHp||0)+(v.shieldEnd>g.tick?v.shield||0:0)+(v.iceShell||0)
    spots.push([v.x,u.y])
    wound(g,v,left,s,'royal')
    emit(g,'salvo',v.x,u.y,{side:s})
    left-=cost
    if(v.hp>0||left<=0){stop=v.x;break}
  }
  effect(g,'lance',s,19,{a:point(u),b:[stop,u.y],spots})
}
function leap(g,s,c,u){
  const {x,y,tier,ax,ay}=c,t=g.tick,end=t+HZ*(1.5+tier*.5)
  ward(g,u,power(KNIGHT,tier),6)
  const list=g.units.filter(v=>v.side!==s&&!CARDS[v.key].economy&&
    Math.abs((mark(v).x-x)*(v.y-y))===2&&attackable(g,v,'air')&&!immune(g,v))
  const targets=list.map(v=>v.uid)
  for(const v of list)disarmActions(g,v,end)
  const stunned=restrain(g,s,v=>knightRing(x,y,v.x,v.y),HZ)
  effect(g,'hooves',s,22,{a:[ax,ay],b:point(u),spots:list.map(point),stunned})
  if(list.length)g[s].bindMarks={at:t,end,targets}
  if(list.length>=2)g[s].strike={at:t,end:t+3*HZ,targets,uid:u.uid,tier}
}
function guard(g,s,c,u){
  const {x,y,tier}=c,t=g.tick,v=byId(g,c.partnerId)
  const action={a:point(u),b:point(u),uid:u.uid,spots:[]}
  if(v&&canSwap(g,s,u,v)){
    action.pair=[u.uid,v.uid];action.b=point(v)
    exchange(u,v)
  }
  for(const a of g.units){
    if(a.side!==s||a.hp<=0||a.born>t||a.key==='bungee'||!spanArea(a,KING,x,y,skillArea))continue
    if(a.key!=='loom')a.stun=0
    if(a.frozenUntil)a.frozenUntil=0
    if(a.disarmUntil)a.disarmUntil=0
    a.slow=0;a.butterUntil=0
    ward(g,a,power(KING,tier),8);action.spots.push(point(a))
  }
  effect(g,'aegis',s,29,action)
}
// Both sides commit to their destination before either impact queries the
// board. This also lets a tied knight jump out of a ray (or into one).
function land(g,entry){
  const {u,c,valid}=entry
  if(!valid||!relocates(c.sign))return
  if(c.sign===QUEEN)entry.decoy=echo(g,u,c.tier)
  cancelBounce(u)
  u.x=c.x;u.y=c.y;u.blink=g.tick+8
}
function release(g,{side:s,c,u,valid,decoy}){
  const p=g[s]
  p.cast=null
  const {x,y,ax,ay,sign,tier}=c,t=g.tick
  if(!valid){emit(g,'denied',x,y,{side:s,sign});return}
  if(relocates(sign)){
    if(sign===BISHOP)verdict(g,s,c)
    else if(sign===KNIGHT)leap(g,s,c,u)
    else{
      effect(g,'bloom',s,22,{a:[ax,ay],b:point(u)})
      if(decoy)p.return={at:t,end:decoy.expires,uid:u.uid,echo:decoy.uid}
    }
  }else if(sign===ROOK)lance(g,s,c,u)
  else if(sign===KING)guard(g,s,c,u)
  p.stat.steps++
  emit(g,'chess',x,y,{side:s,sign,ax,ay,tier,key:u?.key})
}
const priority=k=>k===KING?0:k===BISHOP?3:relocates(k)?1:2
const timed=['strike','return','holdMarks','bindMarks']
export function useStar(g){
  if(g.prism?.length&&g.prism.some(e=>e.until<=g.tick))g.prism=g.prism.filter(e=>e.until>g.tick)
  for(const s of sides){
    const p=g[s]
    for(const k of timed)if(p[k]?.end<=g.tick)delete p[k]
    if(p.return&&(!byId(g,p.return.uid)||!byId(g,p.return.echo)))delete p.return
    if(p.strike&&(!byId(g,p.strike.uid)||!p.strike.targets.some(id=>byId(g,id))))delete p.strike
    if(p.tarot!=='star')continue
    p.stars??=fieldStar(g.start)
    if(g.tick>=p.stars.next)roll(g,p.stars,s)
  }
  if(g.tick>=g.star.next)roll(g,g.star)
  if(!g.p.cast&&!g.z.cast)return
  const a=check(g,'p'),b=check(g,'z')
  if(a?.valid&&b?.valid&&relocates(a.c.sign)&&relocates(b.c.sign)&&a.c.x===b.c.x&&a.c.y===b.c.y){
    g.p.cast=g.z.cast=null
    emit(g,'contest',a.c.x,a.c.y)
  }else if(a||b){
    const batch=[a,b].filter(Boolean).sort((v,w)=>priority(v.c.sign)-priority(w.c.sign))
    for(const data of batch)land(g,data)
    for(const data of batch)release(g,data)
  }
}
// 只改卡组等级。已经落场的单位保留各自出生时的等阶，包括高塔换牌前的单位。
export function promotions(g){
  for(const s of sides){
    const p=g[s],a=p.training
    if(!a||g.tick<a.until)continue
    const levels=p.levels??={}
    levels[a.key]=a.lv+1
    if(s==='z')careerPromoted(g,a.key,a.lv+1)
    delete p.training
    emit(g,'promote',0,0,{side:s,sign:PAWN,key:a.key,lv:a.lv+1})
  }
}
export function cannon(g,a){
  let first=null,distance=Infinity
  const dir=Math.sign(a.dx),end=a.x+a.dx
  for(const v of g.units){
    if(v.side===a.side||!coversLane(v,a.y)||!attackable(g,v,'air'))continue
    const gap=(v.x-a.x)*dir
    if(gap<-.34||gap>Math.abs(a.dx)+.24||gap>=distance)continue
    distance=gap;first=v
  }
  if(first){
    wound(g,first,a.damage,a.side,'royal')
    emit(g,'salvo',first.x,a.y,{side:a.side})
    return false
  }
  a.x=end
  return end>-.5&&end<COLS-.25
}
