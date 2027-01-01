// Touch's Sun Bean stores possible sunlight on the eater. It never starts a
// production timer. The remainder belongs to the zombie, including on a second gulp.
import {CARDS} from './cards.js'
import {deathHP} from './promotions.js'
import {drop} from './drops.js'
import {attackable,emit} from './field.js'
import {laneGap} from './lanes.js'

// 部署与吞食为直接入账的触发技，不等待场上掉落物自动收取。
export function grantSun(g,u,amount){
  g.p.money+=amount
  g.p.stat.earned+=amount
  emit(g,'income',u.x,u.y,{side:'p',amount,uid:u.uid,key:u.key})
}
function markBean(v,level){
  v.beanLevel=Math.max(level,v.beanLevel||0)
  const cap=v.beanLevel===4?400:v.beanLevel>=2?300:200
  v.beanLeft=Math.max(v.beanLeft||0,cap-(v.beanPaid||0))
}
export function swallowBean(v,g,u){
  const level=u&&!u.echo?u.level||0:0
  if(!level){
    if(!v.beanLevel)v.beanLeft=(v.beanLeft||0)+200
    return
  }
  grantSun(g,u,50)
  markBean(v,level)
  if(level<3)return
  const radius=level===4?1:0,near=[]
  for(const q of g.units){
    if(q===v||q.side!=='z'||q.type!=='z'||q.key==='grave'||q.key==='barrier'||q.echo||
      Math.abs(Math.round(q.x)-u.x)>radius||laneGap(q,u.y)>radius||!attackable(g,q,'air'))continue
    near.push(q)
  }
  const d=q=>Math.abs(q.x-u.x)+laneGap(q,u.y)
  near.sort((a,b)=>d(a)-d(b)||a.uid-b.uid)
  for(let i=0;i<Math.min(near.length,level===4?4:2);i++)markBean(near[i],level)
}
export function beanCapacity(v,kind){
  const armor=v.armor||0,shield=CARDS[v.key].screen
  // Piercing damage hitting a screen and a body in one pass only counts once.
  const skip=kind==='bypass'||shield&&(kind==='under'||kind==='pierce')
  return Math.max(0,v.hp-armor-deathHP(v))+(skip?0:armor)
}
function pay(g,v,n){
  const points=(v.beanCarry||0)+Math.trunc(n)
  const rate=v.beanLevel>=2?10:5
  let value=Math.min(v.beanLeft,Math.floor(points/20)*rate)
  v.beanLeft-=value
  if(v.beanLevel)v.beanPaid=(v.beanPaid||0)+value
  v.beanCarry=v.beanLeft?points%20:0
  for(const coin of [50,25,15,5])while(value>=coin){
    drop(g,'p',coin,v.x,v.y,v.uid)
    value-=coin
  }
}
export function beanHit(g,v,n,kind){
  if(!v.beanLeft||n<=0||kind==='mower'||v.bomb)return
  pay(g,v,Math.min(n,beanCapacity(v,kind)))
}
// 新路线在防具减伤、无敌和濒死截断之后计算。穿透同时命中门和本体仍只算一次。
export function beanLoss(g,v,body,loss,armorLost,kind){
  if(!v.beanLeft||v.bomb||kind==='mower'||kind==='devour')return
  const hp=Math.min(loss,Math.max(0,body-deathHP(v)))
  const effective=CARDS[v.key].screen&&kind==='pierce'?hp:hp+armorLost
  if(effective>0)pay(g,v,effective)
}
// A swallow/instant removal or a mind-control transfer can bypass ordinary
// damage. Settle once, before the eater disappears. A lost head has no credit.
export function settleBean(g,v,removed=false){
  if(!v.beanLeft)return
  if(!v.beanLevel||removed)pay(g,v,beanCapacity(v))
  delete v.beanLeft
  delete v.beanCarry
}
