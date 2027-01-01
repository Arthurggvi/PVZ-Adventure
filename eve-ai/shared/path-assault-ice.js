// 穴居僵尸和雪人小鬼共用同一个身体。推冰只是移动石壳，碎冰不是第二次部署。
import {CARDS,TICK_RATE as Hz} from './cards.js'
import {byId,pose,summoned} from './field.js'
import {bodyMax} from './promotions.js'
import {scales} from './promotion-book.js'

export function snowLayer(u){
  const body=bodyMax(u)
  u.armor=body
  u.hp+=body
  u.maxHp=body*2
  u.snowLayers=(u.snowLayers||0)+1
}
function ice(g,u,x){
  // 原始场景的内藏小鬼为 270，不能重复套用单独出牌的 370 和等阶成长。
  const imp=summoned(g,'frostimp',x,u.y,Math.max(0,u.born-Math.max(g.start,g.tick)))
  if(!imp)return null
  const scale=scales[u.level||0]
  imp.bodyMax=Math.round(CARDS.frostimp.carriedBody*scale.hp*(imp.bodyMax||CARDS.frostimp.body)/CARDS.frostimp.body)
  imp.armor=Math.round(600*scale.armor)
  imp.hp=imp.maxHp=imp.bodyMax+imp.armor;imp.stone=u.line||u.uid
  if(u.level){
    imp.level=u.level;imp.carried=true
    imp.deathHP=Math.round((imp.deathHP||CARDS.frostimp.deathHP)*scale.hp)
  }
  if(imp.baseBody!==undefined){
    imp.baseBody=Math.round(CARDS.frostimp.carriedBody*scale.hp)
    imp.baseDeath=Math.round(CARDS.frostimp.deathHP*scale.hp)
  }
  if(u.reinforced)imp.reinforced=true
  return imp
}
const slide=(u,v,start)=>({owner:u.uid,start,end:start+14,ax:v.x,cells:2,free:true,auto:u.level===4})
export function initIce(g,u){
  for(let i=0;i<3;i++){
    const v=ice(g,u,u.x-.75-i)
    if(!v)break
    if(!i)u.push=v.uid
    if(u.level&&!u.silenceEnd)v.slide=slide(u,v,u.born)
  }
  if(!u.level||u.silenceEnd)return
  u.nextPush=u.hold=u.born+14
  if(u.level===4)u.nextIce=u.born+5*Hz
  pose(g,u,'push',u.hold-g.tick)
}
// 已启动的冰块自带滑行计划。本体退场不回收，冰壳被击碎时才终止。
// 队尾还没有腾出一格时保留补位，不在同一格塞入两个冰块。
export function feedIce(g,u){
  if(u.level===4&&g.tick>=u.nextIce){
    u.nextIce+=5*Hz
    u.iceDue=(u.iceDue||0)+1
    if(!(u.hold>g.tick))pose(g,u,'push',14)
  }
  if(!u.iceDue)return
  const x=u.x-.75
  for(const v of g.units)if(v.stone===(u.line||u.uid)&&v.hp>0&&v.y===u.y&&x-v.x<1-1e-6)return
  const v=ice(g,u,x)
  if(!v)return
  u.iceDue--
  u.push=v.uid
  if(u.level===4)v.slide=slide(u,v,g.tick)
}
export function releaseIce(g,v,carrier){
  snowLayer(v)
  const u=byId(g,carrier)||g.units.find(q=>q.hp>0&&q.key==='caveman'&&q.line===carrier)
  if(!u||u.level<3||u.side!=='z'||u.echo||u.silenceEnd||u.iceReplaced>=3)return
  u.iceReplaced=(u.iceReplaced||0)+1
  u.iceDue=(u.iceDue||0)+1
  feedIce(g,u)
}
// 三转、四转的冰队可包含刚补进的尾块。整队同步移动以免中间碎冰后前半队永远停下。
export function pushTrain(g,u){
  if(u.nextPush>g.tick||u.side!=='z')return false
  let tail
  for(const v of g.units){
    if(v.stone!==(u.line||u.uid)||v.hp<=0||v.y!==u.y||v.slide||v.born>g.tick)continue
    if(!tail||v.x>tail.x)tail=v
  }
  if(!tail||tail.x>=u.x||u.x-tail.x>1.06)return false
  u.push=tail.uid;u.nextPush=g.tick+28
  u.hold=g.tick+14;pose(g,u,'push',28)
  for(const v of g.units){
    if(v.stone!==(u.line||u.uid)||v.hp<=0||v.y!==u.y||v.slide||v.born>g.tick)continue
    v.slide={start:g.tick+14,end:g.tick+28,ax:v.x,owner:u.uid,cells:2}
  }
  return true
}
