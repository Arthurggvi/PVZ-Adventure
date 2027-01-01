// 触控版陆地行的逻辑像素与房间格坐标之间的换算。出土基准是格子左缘再减 25 像素。
// 车辆命中盒与进屋线独立。重型车、撑杆和舞王进入房屋的阈值彼此不同。
import {CARDS,ROWS} from './cards.js'
import {emit,wound} from './field.js'
import {CS} from './drops.js'
import {entryTime} from './finish.js'
import {spendGuard} from './pace.js'
import {justiceLost} from './tarot.js'
const edge={loom:-100,pole:-100,neonpole:-100,giant:-100,neongiant:-100,atlas:-100,
  football:-125,allstar:-125,icecar:-125,catapult:-125,
  dancer:-80,neondancer:-80,backup:-80,neonbackup:-80}
const normal=[36,42],large=[-17,125],car=[0,153],runner=[50,57]
const boxes={loom:[-14,142],giant:large,neongiant:large,atlas:large,icecar:car,catapult:car,football:runner,allstar:runner,
  bobsled:[-50,275],digger:[50,28]}
export const toLeft=x=>Math.trunc(x*80+15)
export const doorway=key=>edge[key]??-50
export const mowerOffset=(g,y)=>g.carts[y]<0&&g.rollers?.[y]?g.rollers[y].px+21:0
const canEnter=(g,v)=>v.side==='z'&&v.type==='z'&&v.hp>0&&v.born<=g.tick&&
   !v.reverse&&!v.retreat&&!v.burrow&&!v.rising&&!v.dropping&&!v.aboard&&
   !(v.warpUntil>g.tick)&&!!CARDS[v.key].speed
// Same contact rectangle for short-range touch plants. Gap is negative.
export function contactDepth(v,left,right){
  const [offset,width]=boxes[v.key]||normal
  const x=toLeft(v.x)+offset
  return Math.min(x+width,right)-Math.max(left,x)
}
export function contactLeft(v){return toLeft(v.x)+(boxes[v.key]||normal)[0]}
export function overlaps(v,px){
  const cart=Math.trunc(px)
  return contactDepth(v,cart,cart+50)>(v.key==='balloon'?20:0)
}
function fire(g,v){
  const y=v.y
  g.carts[y]=-g.tick
  g.rollers??={}
  g.rollers[y]={px:-21,chomp:25}
  g.z.stat.broken++
  justiceLost(g,'p')
  emit(g,'cart',-.8,y)
  wound(g,v,1000000,'p','mower')
}
// 先正常破车，再越过门线才消耗一枚后备。整队同帧进屋只触发一次。
// 若首辆车仍在行驶，延续同一次扫荡，避免多车重叠或吞掉前车的命中。
function intercept(g,v){
  const y=v.y
  let r=g.rollers?.[y]
  if(!r?.reinforced){
    if(!spendGuard(g,'p'))return false
    if(!r){
      g.carts[y]=-g.tick
      g.rollers??={}
      r=g.rollers[y]={px:-21,chomp:25}
      emit(g,'cart',-.8,y)
    }
    r.reinforced=true
    emit(g,'relief',-.8,y,{side:'p'})
  }
  wound(g,v,1000000,'p','mower')
  return true
}
export function carts(g){
  let entered=false
  for(const v of g.units){
    if(v.x>1.25||!canEnter(g,v))continue
    if(g.carts[v.y]===1&&overlaps(v,-21))fire(g,v)
    else if(toLeft(v.x)<=doorway(v.key)){
      if(intercept(g,v))continue
      entered=true
      entryTime(g.finishCheck,v,(doorway(v.key)-15)/80)
    }
  }
  if(!g.rollers)return entered
  for(let y=0;y<ROWS;y++){
    const r=g.rollers[y]
    if(!r)continue
    // 车辆以厘秒细分移动。咬合减速在正中最低 1 px/cs，两端恢复 3.33。
    for(let n=0;n<CS;n++){
      for(const v of g.units){
        if(v.y!==y||v.side!=='z'||v.hp<=0||v.key==='grave'||v.dropping||v.burrow||v.rising||v.commander||
           v.born>g.tick||v.climbing>g.tick||v.warpUntil>g.tick||!overlaps(v,r.px))continue
        wound(g,v,1000000,'p','mower')
        r.chomp=50
      }
      if(r.chomp>0)r.chomp--
      r.px+=r.chomp>0?1+2.33*((r.chomp-25)/25)**2:3.33
    }
    if(r.px>800){
      g.carts[y]=r.reinforced?1:0
      if(r.reinforced)g.z.stat.broken=Math.max(0,g.z.stat.broken-1)
      delete g.rollers[y]
    }
  }
  return entered
}
