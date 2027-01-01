import {TICK_RATE} from '../shared/cards.js'

// Only local practice can opt into these quotas. Keep the default game and
// its wire format identical to a verified rated-strength opponent.
export const STANDARD=Object.freeze({bans:4,aiBans:4,delay:0,income:100,style:'auto'})
export const styles={auto:'应变',rush:'快攻',guard:'防守'}
const int=(v,lo,hi,fallback)=>Number.isFinite(v)?Math.max(lo,Math.min(hi,Math.round(v))):fallback
export function normalize(v){
  return {
    bans:int(v?.bans,4,12,4),
    aiBans:v?.aiBans===0?0:4,
    delay:int(v?.delay,0,3*TICK_RATE,0),
    income:int(v?.income,25,100,100),
    style:Object.hasOwn(styles,v?.style)?v.style:'auto'
  }
}
export const fullPower=v=>v.bans===4&&v.aiBans===4&&!v.delay&&v.income===100
export const normal=v=>fullPower(v)&&v.style==='auto'
export function constraints(level,side,tuning){
  if(level!==3)return null
  const v=normalize(tuning)
  return normal(v)?null:{...v,bot:side}
}
