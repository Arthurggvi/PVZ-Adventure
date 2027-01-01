// 公共规则。所有阶段以战斗帧计时，选牌、暂停、载入均不占时。
import {START_FUNDS,TICK_RATE as HZ,SUDDEN} from './cards.js'
export const GUARDS=10, GUARD_INCOME=100, COUNTER_HIT=900
export const HEAVY_COST=150, STEP_SAVING=25, SAVING_PERIOD=30, BANK_START=60
export const OPENING_END=180, MIDDLE_END=420
export const EXTRA_RECOVERY=.75
export const COUNTER_WIND=8, COUNTER_STEP=3
export const GUARD_WAVE=COUNTER_WIND+COUNTER_STEP*9

export const isHeavy=d=>d.cost>=HEAVY_COST&&!d.producer&&!d.economy
export const heavySaving=(d,seconds)=>isHeavy(d)?
  STEP_SAVING*Math.max(0,Math.min(Math.floor(seconds/SAVING_PERIOD),Math.floor(d.cost/(2*STEP_SAVING)))):0
export function storedTime(g,side,at=g.tick){
 if(!g.guard)return 0
 return Math.max(0,(at-Math.max(g[side].heavyAt||0,g.start+BANK_START*HZ))/HZ)
}
export function heavyDiscount(g,side,d,at=g.tick){
 return isHeavy(d)?heavySaving(d,storedTime(g,side,at)):0
}
export function spendHeavy(g,side,d){
 if(g.guard&&isHeavy(d))g[side].heavyAt=g.tick
}
// 把出牌当时的倍率锁进这一轮的 CD。基础经济、升级件和中高费的节奏不变。
export const slows=d=>d.cost<=START_FUNDS&&!d.producer&&!d.economy&&!d.requires&&
 !d.quick&&!d.wall&&!d.trap&&!!(d.line||d.speed)
export function openingRate(g,d){
 if(!g.guard||!slows(d))return 1
 const seconds=(g.tick-g.start)/HZ
 const k=Math.max(0,Math.min(1,(MIDDLE_END-seconds)/(MIDDLE_END-OPENING_END)))
 return 1/(1+EXTRA_RECOVERY*k)
}
export const guards=(g,side)=>!g.sudden&&g.tick-g.start<=SUDDEN?(g.guard?.[side]||0):0
export const reserves=()=>({p:GUARDS,z:GUARDS})
export function spendGuard(g,side){
 if(!guards(g,side))return false
 g.guard[side]--
 const a=g[side]
 a.money+=GUARD_INCOME
 a.stat.earned+=GUARD_INCOME
 return true
}
