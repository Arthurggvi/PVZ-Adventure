import {hazeMemory,restoreHaze} from './path-haze.js'
import {TICK_RATE as Hz} from './cards.js'

// A revival changes the actor ID, not the limit on spent actions. Copy only
// scalar progress. Never retain a target, a refund, or a mutable actor graph.
const spent=['snowLayers','rehelmet','balloonPops','vaults','skiUsed','chain','firstSnow','firstKnives',
  'iceReplaced','iceDue','boss','offset','encore','recovered','spent','thrown']
const timers=['tackleReady','nextToss','nextIce']
const cycles={hunter:'volley',neondancer:'call',paparazzo:'focus',punch:'fireAt',fusion:'crushReady'}
const carried=['carried','bodyMax','maxHp','baseBody','baseDeath','deathHP']
export function keepsake(g,u){
  const record=hazeMemory(u)
  if(u.level){
    const progress={}
    for(const k of spent)if(u[k]!=null&&typeof u[k]!=='object')progress[k]=u[k]
    for(const k of timers)if(u[k]!=null)progress[k]=Math.max(0,u[k]-g.tick)
    const timer=cycles[u.key]
    if(timer&&u[timer]!=null)progress[timer]=Math.max(0,u[timer]-g.tick)
    if(u.key==='allstar'&&!u.charge){
      progress.charge=0
      progress.tackleReady??=(6-u.level)*Hz
    }
    if(u.key==='hunter'&&u.burst)progress.burst=u.burst
    if(u.key==='neondancer'&&u.called)progress.called=true
    if(u.key==='punch'){progress.misfire=u.misfire;progress.shots=u.shots}
    // 冰队内藏小鬼按 270 的基础生命成长，不能把快照里的 270 还原成单卡的 370。
    if(u.key==='frostimp'&&u.carried)for(const k of carried)if(u[k]!=null)progress[k]=u[k]
    if(Object.keys(progress).length)record.progress=progress
  }
  return record
}
export function resumeLife(v,entry){
  if(entry.progress){
    Object.assign(v,entry.progress)
    for(const k of timers)if(k in entry.progress)v[k]+=v.born
    const timer=cycles[v.key]
    if(timer&&timer in entry.progress)v[timer]+=v.born
    if(v.key==='neondancer'&&v.called){
      v.entrance=false;v.action='idle';v.at=v.end=v.born
    }
  }
  if(v.key==='neonpaper'&&v.lost&&!v.armor&&v.level)v.rushAt=v.born
  if(v.key==='pocketwatch')v.spent=true
  restoreHaze(v,entry)
}
