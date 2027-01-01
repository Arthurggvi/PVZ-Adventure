// 1.3 corn_volley.gd、corn_battle.gd、corn_visual.gd 的出手、追踪和落雨。
// 只存一条在途记录，六次结算共用同一时钟，断线重连不依赖旧事件。
import {COLS,TICK_RATE as Hz} from './cards.js'
import {hostile,troop} from './aim.js'
import {laneGap} from './lanes.js'
import {byId,emit,wound} from './field.js'
import {roll} from './plant-placement.js'

const spacing=.052,arrival=.72,step=.105,drops=6
export const raidTarget=(g,v)=>troop(v)&&hostile(g,v)&&v.x>=-.5&&v.x<COLS-.5

// 前几粒先无放回抽取。目标不够一轮时，才允许再次选中。
function lock(g,u,targets,index){
  if(index>=targets.length)return targets[roll(g,u,targets.length)]
  const at=index+roll(g,u,targets.length-index)
  const chosen=targets[at]
  targets[at]=targets[index]
  targets[index]=chosen
  return chosen
}

export function launchCorn(g,u,ammo,row,q,damage,send){
  const kernel=ammo==='kernel'
  const targets=kernel&&u.level>=2?g.units.filter(v=>raidTarget(g,v)):[]
  const green=u.level===4
  const count=kernel?(green?7:5):1
  const base=kernel?damage*(green?1.35:1.15):damage
  for(let i=0;i<count;i++){
    const v=targets.length?lock(g,u,targets,i):q
    const strength=base*(i===0?1:i<=4?.15:.25)
    const a=send(v,strength*(targets.length?.2:1),v?.y??row)
    a.volley=i
    a.delay=i*spacing
    if(targets.length){
      a.raid=true
      a.pulse=0
      a.tx=Math.round(v.x)
      a.arc=Math.ceil((a.delay+arrival+step*(drops-1))*Hz)
      delete a.floor
      delete a.nativeArc
    }else{
      // 黄油和普通粒弹保留本行抛射。PvP 空场打碑/靶，不把设施当成空袭锁。
      const dx=(a.tx-u.x)*80+15,dy=(a.y-u.y)*100+49-(a.lift||0)
      a.cornFlight=Math.min(1.32,Math.max(.54,Math.hypot(dx,dy)/600+.33))
      a.arc=Math.ceil((a.delay+a.cornFlight)*Hz)
      a.nativeArc=a.cornFlight*Hz*26/21
    }
  }
}

export function poisonCorn(g,a,v){
  if(!v||a.owner.level<3||v.hp<=0||!troop(v))return
  v.cornPoison=Math.min(5,(v.cornPoison||0)+1)
  v.cornSource=a.owner
  v.cornNext??=g.tick+Hz
}

export function cornRain(g,a){
  const age=(g.tick-a.t)/Hz-a.delay
  if(!a.pulse){
    const v=byId(g,a.aim)
    if(v&&raidTarget(g,v)){
      a.tx=Math.round(v.x)
      a.y=v.y
    }else{
      // 锁定目标在首雨前消失，沿用出手时已经承诺的棋格。
      a.tx=Math.round(a.ix)
      a.y=a.iy
    }
  }
  a.x=age<.17?a.ax:a.tx
  if(age+1e-8<arrival+a.pulse*step)return true
  // 每次雨点重新枚举落点 3×3 的真实敌人。铁桶代伤等可能把多次命中汇到同一实体。
  const hits=new Set()
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(laneGap(v,a.y)>1||Math.abs(Math.round(v.x)-a.tx)>1||!raidTarget(g,v))continue
    const receipt={target:v.uid,hits}
    if(wound(g,v,a.damage,'p','under',a.owner,false,receipt))
      poisonCorn(g,a,receipt.recipient===v.uid?v:byId(g,receipt.recipient))
  }
  emit(g,'cornRain',a.tx,a.y,{key:'kernel',source:a.source,volley:a.volley,pulse:a.pulse,poison:a.owner.level>=3})
  return ++a.pulse<drops
}
