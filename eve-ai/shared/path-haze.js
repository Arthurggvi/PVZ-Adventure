// Pause, prediction and replays all use the same battle tick. Keep the flat
// per-card credit separate from the Sun and from all temporary price effects.
import {TICK_RATE as Hz} from './cards.js'
import {stockCut} from './career-time.js'

export const hazeRank=u=>u?.level&&!u.echo&&!u.silenceEnd?u.level:0
function refund(g,key,seconds){
  const cd=g.z.cd
  if(cd[key]>g.tick)cd[key]=Math.max(g.tick,cd[key]-seconds*Hz)
  if(key==='basic'&&g.z.resupply)stockCut(g,g.z,seconds*Hz)
}
export function hazeArmorKill(g,source){
  const rank=hazeRank(source)
  if(rank>=3&&g.z.deck.includes('hazeArmor'))refund(g,'hazeArmor',rank-2)
}
export function lineSupply(g,u){
  if(u.line)return
  const rank=hazeRank(u)
  if(!rank)return
  const credit=g.z.hazeCredit??={}
  for(const key of g.z.deck){
    refund(g,key,rank>=3?rank-1:1)
    const prior=credit[key]||0
    credit[key]=rank===4?Math.min(30,prior+15):Math.max(prior,rank===1?5:10)
  }
}

// Pocket Watch and the White Duke share a lineage. Never replay the entry
// whistle, refill a spent explosive or restart a limited ammunition counter.
export function hazeMemory(u){
  const h=u.haze
  if(!h||!u.level)return {}
  if(u.key==='hazePack'&&h.explosions)return {hazeSpent:[h.explosions,h.lastPack||0]}
  if((u.key==='hazeRifle'||u.key==='hazeMG')&&h.volleys)return {hazeSpent:[h.volleys]}
  return {}
}
export function restoreHaze(v,entry){
  if(v.key==='flag')v.commanded=true
  const h=v.haze
  if(!h||!v.level)return
  const spent=entry.hazeSpent
  if(v.key==='hazeOfficer')h.recruitAt=v.born+(v.level===1?8:5)*Hz
  else if(v.key==='hazePack'){
    h.fuse=true
    if(spent){h.explosions=spent[0];h.lastPack=spent[1]}
  }else if(spent)h.volleys=spent[0]
}
