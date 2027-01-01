// Estimate the next drop using only the last observed drop and the clock.
// Integrate across a tier change instead of applying the new speed retroactively.
import {incomeRate,CS,CROP_FIRST,CROP_NEXT,skyRange} from '../shared/drops.js'
import {SUDDEN,TICK_RATE as HZ} from '../shared/cards.js'
import {boost,supplySpeed,STEP_TICKS} from '../shared/overtime.js'
export function windowCS(g,u,bot=false,atTick=g.tick){
  const mul=bot||u?incomeRate(g,u?.side||g.spar?.bot):1
  const [lo,hi]=u?(u.cropCount>1?CROP_NEXT:CROP_FIRST):skyRange((bot?g.botSkyCount:g.skyCount)||0)
  const at=u?(u.cropAt??Math.max(g.start,u.born))*CS:((bot?g.botSkyAt:g.skyAt)??g.start*CS)
  const rate=u?boost(g):supplySpeed(g)
  const now=atTick*CS
  let spent=Math.max(0,now-at)*rate
  if(g.sudden){
    const base=(g.start+SUDDEN)*CS
    const inc=(u?1:3)/4
    if(!u&&at<base)spent-=2*(Math.min(base,now)-at)
    for(let i=1;i<=g.overtime;i++){
      const boundary=base+i*STEP_TICKS*CS
      if(at<boundary&&at<now)spent-=(Math.min(boundary,now)-at)*inc
    }
  }
  return [Math.max(0,lo/mul-spent)/rate,Math.max(0,hi/mul-spent)/rate]
}
// Public producer observations only, discarded at the next visible crop.
// The engine clears holdMarks on release. Retain elapsed pauses on a
// per-player view so the bank doesn't jump by 8-12 seconds on that tick.
export function watchCrops(view,brain){
  const marks=view.z.holdMarks
  if(!marks&&!brain.cropStops?.size)return view
  const t=view.tick,ledger=brain.cropStops??=new Map()
  for(const [uid,v] of ledger)if(v.end+90*HZ<t)ledger.delete(uid)
  for(let i=0;i<view.units.length;i++){
    const u=view.units[i]
    if(u.side!=='p'||u.asleep||u.echo||!['sun','twin','sunshroom'].includes(u.key))continue
    const crop=u.cropAt??Math.max(view.start,u.born)
    let v=ledger.get(u.uid)
    if(v&&v.crop!==crop){ledger.delete(u.uid);v=null}
    if(u.stun>t&&marks?.targets.includes(u.uid)&&marks.at>crop&&v?.at!==marks.at){
      const at=marks.at,prior=v?v.total+Math.max(0,Math.min(v.end,at)-v.at):0
      v={crop,at,end:u.stun,total:prior}
      ledger.set(u.uid,v)
    }
    if(!v)continue
    if(!(u.stun>t)&&v.end>t)v.end=t
    const lost=v.total+Math.max(0,Math.min(v.end,t+1)-v.at)
    if(lost)view.units[i]={...u,pauseCrop:crop,pauseTicks:lost}
  }
  return view
}
// The judgement tick itself already paused the current crop. Estimate
// only from the public crop start, marks and restraint. The simulation
// will apply future stops itself, but a cash forecast must include them.
export function harvestCS(g,u,simulate=false){
  const elapsed=u.pauseCrop===(u.cropAt??Math.max(g.start,u.born))&&u.pauseTicks
  if(!elapsed&&!(u.stun>g.tick))return windowCS(g,u)
  const mark=g[u.side==='p'?'z':'p'].holdMarks
  const cut=elapsed?g.tick-elapsed:mark?.targets?.includes(u.uid)?Math.min(mark.at-1,g.tick):g.tick
  const [lo,hi]=windowCS(g,u,false,cut)
  const wait=simulate?0:Math.max(0,(u.stun||0)-g.tick-1)*CS
  return [lo+wait,hi+wait]
}
export function sampleDelay(g,u,seed,bot=false){
  const [lo,hi]=u?harvestCS(g,u,true):windowCS(g,null,bot)
  const n=(Math.imul(u?.uid||901,2654435761)^seed)>>>0
  return Math.max(1,Math.round(lo+(n%4096)/4096*(hi-lo)))
}
