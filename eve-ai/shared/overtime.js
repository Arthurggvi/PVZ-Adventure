// 决胜只调补给和出牌节奏。攻击、移速、动画、技能施法和升变仍用原来的 20 Hz。
import {openingRate} from './pace.js'
import {CARDS, START_FUNDS, SUDDEN, TICK_RATE as HZ} from './cards.js'
export const STEP_TICKS=30*HZ, MAX_TIER=8
export const boost=g=>g.sudden?1+(g.overtime||0)/4:1
export const supplySpeed=g=>g.sudden?3*boost(g):1
// 决胜的三倍首轮加速留给重型阵容。低费牌仍逐档提速，保留可反应的间隙。
export const firstHaste=d=>d.cost<=START_FUNDS?Math.min(d.suddenDivisor,1.5):d.suddenDivisor
export const handSpeed=(g,d)=>g.sudden?firstHaste(d)*boost(g):openingRate(g,d)
export const boostedFarm=k=>k==='grave'||k==='sun'||k==='sunshroom'||k==='twin'
const shrink=(until,now,ratio)=>until>now?now+Math.ceil((until-now)*ratio):until

// Rebase only the time that remains at each boundary. Never pay a crop twice,
// redraw the next sky interval, or restart a partially elapsed cooldown.
export function accelerate(g,elapsed){
  if(elapsed<=SUDDEN)return
  const tier=Math.min(MAX_TIER,Math.floor((elapsed-SUDDEN)/STEP_TICKS))
  const first=!g.sudden
  if(!first&&tier===(g.overtime||0))return
  const old=boost(g),sky=supplySpeed(g),now=g.tick
  g.sudden=true
  g.overtime=tier
  const ratio=old/boost(g)
  for(const m of [g.p,g.z]){
    if(m.resupply?.interval){
      const q=m.resupply,scale=ratio/(first?firstHaste(CARDS.basic):1)
      q.next=shrink(q.next,now,scale)
      q.interval=Math.ceil(q.interval*scale)
    }
    for(const k of m.deck){
      if(!(m.cd[k]>now))continue
      const scale=ratio/(first?firstHaste(CARDS[k]):1)
      m.cd[k]=shrink(m.cd[k],now,scale)
      if(m.cycle?.[k]>0)m.cycle[k]=Math.ceil(m.cycle[k]*scale)
    }
  }
  if(g.botSkyCS)g.botSkyCS=shrink(g.botSkyCS,now*100/HZ,sky/supplySpeed(g))
  if(g.skyCS)g.skyCS=shrink(g.skyCS,now*100/HZ,sky/supplySpeed(g))
  if(ratio<1)for(const u of g.units){
    if(u.hp>0&&boostedFarm(u.key)&&!u.asleep&&!u.echo&&!u.dukeGrave&&u.cd>now){
      u.cd=shrink(u.cd,now,ratio)
    }
  }
  return first?'sudden':'haste'
}
