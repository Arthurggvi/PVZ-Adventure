// AdventureControlResilience. Timers use combat ticks, displacement uses board cells.
// Multiple overlapping stuns debit one ledger. Keep the zero-rank duel timing intact.
import { tierOf } from './promotions.js'
import { purifying } from './promotion-light.js'
import { TICK_RATE as Hz } from './cards.js'
export function hardTime(g,v,duration){
  const p=tierOf(v)
  if(!p?.tenacity||v.side!=='z')return duration
  if(v.guardUntilCC>g.tick)return 0
  const remaining=v.hardLeft??Math.round(p.hard_capacity*Hz)
  v.hardLeft=remaining
  v.hardAt=g.tick
  return Math.min(Math.floor(remaining+1e-6),Math.max(1,Math.round(duration*(1-.5*p.tenacity))))
}
export function controlLedger(g,u){
  const p=tierOf(u)
  if(!p?.tenacity||u.side!=='z')return
  if(u.hardLeft!=null){
    if(u.hardAt===g.tick)return
    if(u.stun>=g.tick||u.hardAt===g.tick-1){
      u.hardLeft=Math.max(0,u.hardLeft-1)
      if(!u.hardLeft)u.guardUntilCC=g.tick+Hz
    }else{
      u.hardLeft+=p.hard_coverage/(1-p.hard_coverage)
      if(u.hardLeft>=p.hard_capacity*Hz)delete u.hardLeft
    }
  }
  if(u.pushLeft!=null){
    if(!u.shift&&!(u.travel>g.tick||u.fearUntil>g.tick||u.stun>g.tick)&&u.pushX>u.x)
      u.pushLeft=Math.min(p.push_cells,u.pushLeft+(u.pushX-u.x)*p.push_recovery)
    u.pushX=u.x
  }
}
export function pushAllowance(v,dx){
  const p=tierOf(v)
  if(!p?.tenacity||v.side!=='z')return dx
  const available=v.pushLeft??p.push_cells
  const allowed=Math.min(available,Math.abs(dx)*(1-.5*p.tenacity))
  v.pushLeft=available-allowed;v.pushX=v.x
  return Math.sign(dx)*allowed
}
// Cancel only actions which have not released yet. Travel, recovery, clocks,
// resource production and ordnance already in flight retain their timelines.
export function disarmActions(g,v,end){
  if(v.type==='p'&&purifying(g,v)){
    const old=v.suppressed??={}
    old.disarmUntil=Math.max(old.disarmUntil||0,end)
    return
  }
  const t=g.tick
  v.disarmUntil=Math.max(v.disarmUntil||0,end)
  let interrupted=!!v.biting
  for(let i=g.jobs.length-1;i>=0;i--){
    const a=g.jobs[i]
    if(a.uid!==v.uid||!a.zombie&&a.kind!=='plantShot'&&a.kind!=='bite'&&a.kind!=='caltrop')continue
    if(a.kind==='box')v.bomb=false
    g.jobs.splice(i,1)
    interrupted=true
  }
  if(v.key==='punch'&&v.lock!==undefined){delete v.lock;interrupted=true}
  if(!interrupted)return
  if(v.biting){v.biting=0;v.bite=0;delete v.bitePause;delete v.tierPrey}
  if(v.hold>t)v.hold=t
  v.action='idle';v.at=v.end=t
}
export function slowRate(u,raw){
  const resist=tierOf(u)?.tenacity
  return resist&&raw<1?1-Math.min(.9,1-raw)*(1-resist):raw
}
