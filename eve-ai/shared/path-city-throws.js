import {COLS,ROWS,TICK_RATE as Hz} from './cards.js'
import {attackable,byId,emit,job,pose,vanish,wound} from './field.js'
import {origin} from './promotion-damage.js'
import {aimedThrow,frontThrow} from './imp-flight.js'
import {roll} from './zombie-placement.js'

const inRow=(g,v,u)=>v.type==='p'&&v.side!==u.side&&v.y===u.y&&v.x<u.x&&attackable(g,v)&&!(v.travel>g.tick)
function heaviest(g,u){
  const tiles=[]
  for(const v of g.units)if(inRow(g,v,u))tiles.push(v.x)
  let best=null,count=0
  for(const x of tiles){
    let n=0
    for(const col of tiles)if(Math.abs(col-x)<=1)n++
    if(n>count||n===count&&x>best){best=x;count=n}
  }
  return best
}
export function tossPack(g,u,launch){
  if(u.x<=0)return false
  const base=frontThrow(u.x,()=>roll(g,65536)/65536)
  if(u.key==='atlas'){
    const tx=heaviest(g,u)??base?.tx??0
    return launch(g,u,aimedThrow(u.x,tx,base))
  }
  let targets
  if(u.level===4){
    targets=[]
    for(const v of g.units)if(inRow(g,v,u)&&!targets.includes(v.x))targets.push(v.x)
    targets.sort((a,b)=>a-b)
    for(let x=0;x<u.x&&targets.length<3;x++)if(!targets.includes(x))targets.push(x)
    while(targets.length<3)targets.push(0)
    targets.length=3
  }else if(u.level>=2){
    const lead=Math.max(0,Math.min(base?.tx??0,u.x-1))
    targets=[lead,lead+1]
  }else targets=[base?.tx??0]
  let count=0
  for(const x of targets)if(launch(g,u,aimedThrow(u.x,x,base)))count++
  return count>0
}
// 重球只在第一弹携带小鬼。接下来是纯冲击轨迹，独立于投手与已落地的小鬼。
export function weightImpact(g,a){
  const {x,y,owner}=a
  const hit={hits:new Set()}
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(v.side!=='p'||!attackable(g,v))continue
    const dx=Math.abs(Math.round(x)-Math.round(v.x)),dy=Math.abs(v.y-y)
    if(dx<=1&&dy<=1)wound(g,v,dx||dy?420:1200,'z','blast',owner,false,hit)
  }
  emit(g,'smash',x,y,{key:'atlas'})
  if(owner?.level>=2&&Math.round(x)>0&&(!a.bounce||owner.level===4)){
    const tx=Math.max(0,Math.round(x)-2)
    job(g,'weightBounce',Math.ceil(.5*Hz),{x:tx,y,ax:x,start:g.tick,owner,bounce:true,ball:a.uid??a.ball})
  }
}
// 只在 1.3 _plan 的第 2 到第 6 列里重新找落点。没有植物的路沿用随机落点。
export function cannonRow(g,y){
  let near=null,far=null
  for(const v of g.units)if(v.type==='p'&&v.y===y&&v.hp>0&&v.born<=g.tick&&v.x>=1&&v.x<=5&&!(v.travel>g.tick)){
    if(near===null||v.x>near)near=v.x
    if(far===null||v.x<far)far=v.x
  }
  return [near??(1+roll(g,5)),far??(1+roll(g,5))]
}
export function cannonVolley(g,u,launch,circusThrow){
  const radius=u.level===4?1:0
  let count=0
  for(let y=Math.max(u.y-radius,0);y<=Math.min(u.y+radius,ROWS-1);y++){
    const aims=cannonRow(g,y)
    for(const x of aims)if(launch(g,u,circusThrow(u.x,x),y))count++
  }
  return count
}
export function armParcel(g,u,duration){
  const x=Math.max(0,Math.min(COLS-1,u.center??Math.round(u.x)))
  u.bomb=true;u.hold=g.tick+duration
  pose(g,u,'pop',duration)
  job(g,'parcelBurst',duration,{uid:u.uid,x,y:u.y,owner:origin(u)})
}
export function parcelBurst(g,a){
  const {x,y,owner}=a
  if(a.uid){
    const u=byId(g,a.uid)
    if(u?.bomb)vanish(g,u)
  }
  const hit={hits:new Set()}
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(v.side==='z'||!attackable(g,v,'all'))continue
    const dx=Math.abs(Math.round(v.x)-x),dy=Math.abs(v.y-y)
    if(dx<=1&&dy<=1)wound(g,v,dx||dy?1800:9000,'z','blast',owner,false,hit)
  }
  emit(g,'blast',x,y,{key:'parcel'})
  emit(g,'firework',x,y,{beat:1})
  emit(g,'firework',x,y,{beat:2})
  if(a.uid&&owner.level===4)job(g,'parcelBurst',Hz,{x:Math.max(0,x-2),y,owner})
}
