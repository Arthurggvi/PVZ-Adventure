import {TICK_RATE as HZ} from './cards.js'
import {attackable,canFreeze,emit,freeze,slow,vanish,wound} from './field.js'
import {chill} from './promotion-status.js'
import {laneGap} from './lanes.js'

// 冰区与冰道分开保存。冰区不占地，不禁止种植，不因施法者离场而消失。
function inside(p,v){
  return laneGap(v,p.y)<=p.dy&&Math.abs(Math.round(v.x)-p.x)<=1
}
export function burstLettuce(g,u,eligible){
  const level=u.level,dt=(level===4?12:10)*HZ
  const p={x:u.x,y:u.y,dy:level===4?1:0,level,born:g.tick,end:g.tick+(level===4?12:8)*HZ,seen:{}}
  let aim
  for(const v of g.units){
    if(!inside(p,v)||level===1&&Math.round(v.x)!==u.x||!eligible(g,v))continue
    aim??=v.uid
    freeze(g,v,dt)
    p.seen[v.uid]=true
  }
  if(!aim)return
  if(level>=3)(g.frostPlots??=[]).push(p)
  emit(g,'iceberg',u.x,u.y,{key:u.key,uid:u.uid,aim,level})
  vanish(g,u)
}
export function winterHit(g,a,v){
  if(v.side!=='z'||v.hp<=0)return
  slow(g,v,3*HZ)
  if(a.owner?.key!=='winter'||!a.owner.level||a.loki||!canFreeze(v))return
  // 共用冒险版十点冻结计数。先结算阈值，再以更长的控制覆盖较短的定身。
  chill(g,v,a.owner,a.owner.level)
  if(a.owner.level===4)freeze(g,v,2*HZ)
}
export function mist(g,a,splash){
  const level=a.owner.level
  ;(g.frostPlots??=[]).push({x:Math.round(a.x),y:Math.round(a.y),dy:1,born:g.tick,
    end:g.tick+(level===4?10:6)*HZ,owner:a.owner,damage:level>=2?splash:0})
}

// 每个受击者一条冰雾时钟。即使多个落点的整秒相位不同，也不能在一秒内多次结算。
export function frostPlots(g,eligible){
  const list=g.frostPlots,t=g.tick
  let hits
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(v.type!=='z'||v.side!=='z'||v.key==='grave'||v.key==='barrier'||!attackable(g,v,'air'))continue
    let best,damage=0,pulse=false
    for(const p of list){
      if(t>p.end||!inside(p,v))continue
      if(p.seen){
        if(t===p.end||p.seen[v.uid]||!eligible(g,v))continue
        freeze(g,v,5*HZ)
        p.seen[v.uid]=true
        continue
      }
      if(!best||p.damage>damage){best=p;damage=p.damage}
      if(p.damage&&t>p.born&&(t-p.born)%HZ===0)pulse=true
    }
    if(!best)continue
    slow(g,v,3*HZ)
    if(!pulse||v.mistNext>t)continue
    v.mistNext=t+HZ
    const receipt=g.tierAuras?{target:v.uid,hits:hits??=new Set()}:undefined
    wound(g,v,damage,'p','pierce',best.owner,false,receipt)
  }
  for(let i=list.length-1;i>=0;i--)if(list[i].end<=t)list.splice(i,1)
  if(!list.length)delete g.frostPlots
}
