import {attackable,byId} from './field.js'
import {inFlight} from './spring.js'
import {coversLane,laneGap,nearestLane} from './lanes.js'

export const hostile=(g,v,mode='ground')=>v.side==='z'&&attackable(g,v,mode)&&(!inFlight(v)||mode==='air'||mode==='all'||mode==='jump')
// 石像、座钟和菌体虽然固定，仍是僵尸。护栏、冰壳保留原有的物理阻挡。
export const troop=v=>v.side==='z'&&v.key!=='grave'&&v.key!=='barrier'
export const inMist=(u,v)=>laneGap(v,u.y)<=(u.level===4?2:1)&&Math.abs(v.x-u.x)<=(u.level>=2?2.49:1.49)
export const byPokra=(u,v)=>laneGap(v,u.y)<=(u.level>=3?1:0)&&v.x>=u.x-.25&&v.x<=u.x+(u.level>=2?3:2)
export const nearHeat=(u,v)=>laneGap(v,u.y)<=1&&v.x>u.x-.25&&v.x<u.x+(u.level?4.25:2.25)
export function inFan(u,v){
  const dx=v.x-u.x,dy=laneGap(v,u.y)
  return dy<=1&&dx>=(dy?.50:-.25)&&dx<=2.75
}
export const stars=[
  [23,-16,-.3418],[5,-31,-1.5708],[-26,-12,-3.14159],[-5,23,-4.42851],[30,16,-5.41052]
]
export function alignment(i,x,y){
  const [mx,my,angle]=stars[i]
  x-=mx;y-=my
  const distance=Math.hypot(x,y)
  if(!distance)return -Infinity
  const dot=(x*Math.cos(angle)+y*Math.sin(angle))/distance
  return distance<=28||dot>=.574?dot:-Infinity
}

// 只按本次出手的射界判定，不能用其他路、未登场或打不到的僵尸护碑。
const modes={apple:'air',electric:'air',melon:'air',winter:'air',pepperpult:'air',
  snap:'air',seeker:'air',boom:'jump',dandelion:'jump'}
const group=new Set([...Object.keys(modes),'reed','gloom','fume','cactus','pokra'])
// 普通三线的三颗豌豆各自碰撞，转成激光后才共享穿透锁。
// 附加元素和增加发数不会让双发、雪豌豆或一阶豌豆穿过墓碑。
const promotedArea={pea:2,three:1,cabbage:1,corn:2,magic:2,citron:1}
function reaches(u,v){
  switch(u.key){
    case 'seeker':return true
    case 'gloom':return inMist(u,v)
    case 'snap':return nearHeat(u,v)
    case 'pomegranate':return inFan(u,v)
    case 'star':{
      const x=80*(v.x-u.x),y=100*(nearestLane(v,u.y)-u.y)
      for(let i=0;i<stars.length;i++)if(Number.isFinite(alignment(i,x,y)))return true
      return false
    }
    case 'pokra':
      if(u.jab)return byPokra(u,v)
      if(u.level===4)return v.x>=u.x-.25&&laneGap(v,u.y)<=1
      break
    case 'winter':if(u.level>=3)return v.x>=u.x-.25&&laneGap(v,u.y)<=1;break
    case 'fume':if(!(u.level>=2)&&v.x-u.x>350/80)return false;break
    case 'melon':if(u.level)return v.x>=u.x-.25&&laneGap(v,u.y)<=1;break
    case 'boom':if(u.level>=2)return coversLane(v,u.y);break
    case 'magic':if(u.level>=2)return coversLane(v,u.y);break
    case 'corn':if(u.level>=2)return true;break
    case 'apple':case 'electric':case 'three':case 'reed':case 'dandelion':
      return v.x>=u.x-.25&&laneGap(v,u.y)<=1
    case 'fire':return (v.x-u.x)*u.dir>=-.25&&coversLane(v,u.y)
  }
  return v.x>=u.x-.25&&coversLane(v,u.y)
}
export function hasTroops(g,u){
  const mode=modes[u.key]||(u.key==='cabbage'||u.key==='citron'||u.key==='corn'?'air':'ground')
  return g.units.some(v=>troop(v)&&reaches(u,v)&&hostile(g,v,mode))
}

// focus 为 true 表示已锁敌。空场出手只记录原射界，遇到碑靶才复核补兵。
// 同一轮的多路、连射和回程只能由空场转为锁敌，不能因最后一击而转为拆碑。
export function focusFor(g,u){
  if(!group.has(u.key)&&!(u.level>=promotedArea[u.key]))return
  if(u.high||hasTroops(g,u))return true
  const {key,x,y,uid,jab,dir,level}=u
  return {key,x,y,uid,at:g.tick,jab,dir,level}
}
export function locked(g,a,contact=false){
  const f=a.focus
  if(!f||f===true)return !!f
  if(!contact&&!hasTroops(g,f))return false
  a.focus=true
  // 显式同步，快照经 JSON 往返后也不依赖对象引用共享。
  if(f.uid){
    for(const list of [g.jobs,g.shots])for(const b of list)
      if(b.focus?.uid===f.uid&&b.focus.at===f.at)b.focus=true
    if(f.key==='seeker'){
      const u=byId(g,f.uid)
      if(u)u.focus=true
    }
  }
  return true
}
