import {payouts} from './payout.js'
import {scout,matchEdge} from './scouting.js'
import {CARDS as C,others,TICK_RATE as HZ} from '../shared/cards.js'
import {playWindow} from './window.js'
import {windowCS,harvestCS} from './cadence.js'
import {supplySpeed,boost} from '../shared/overtime.js'
import {available,ROOK,BISHOP,QUEEN,KNIGHT} from '../shared/chess.js'
import {AUTO,CS,skyRange,incomeRate,CROP_FIRST,CROP_NEXT} from '../shared/drops.js'
import {clamp,sum} from './random.js'
import {tendency} from './adapt.js'

// money already includes travelling, collected tokens. For unobserved harvests use
// a distribution, never the exact farm clock, next sky drop, or hidden RNG.
export function funds(g,s,dt,sources,plan=true){
  const team=g[s],farms=g.units.filter(u=>u.side===s&&u.hp>0&&(C[u.key].producer||C[u.key].economy)&&u.key!=='sunbean'&&(!u.asleep||u.waking)&&!u.echo&&!u.dukeGrave)
  const until=g.tick+dt*HZ
  const arriving=sum(g.drops,a=>a.side===s&&!a.collecting&&a.fly<=until*CS?a.amount:0)
  let guaranteed=team.money+arriving,mean=guaranteed,ceiling=guaranteed
  for(const u of farms){
    const schedule=payouts[u.key]
    if(schedule){
      for(let i=u.blooms||0;i<schedule.packets.length;i++){
        const {tick,amount}=schedule.packets[i]
        if((u.born+tick)*CS+AUTO>until*CS)continue
        mean+=amount;ceiling+=amount
      }
      continue
    }
    const stop=sources?.get(u.uid)?.alive??Infinity
    const span=Math.min(dt*100-AUTO,stop*100)
    const speed=boost(g)*incomeRate(g,s)
    const wake=u.asleep&&u.waking?Math.max(0,(u.waking-g.tick)*CS):0
    let [low,high]=wake?CROP_FIRST.map(v=>v/speed+wake):plan?harvestCS(g,u):windowCS(g,u)
    // Harvest windows can overlap during a late accelerated double wave.
    // Re-use the public range, not a queued private production time.
    for(let i=0;i<20&&span>=low;i++){
      const mature=u.grown||u.growAt&&u.growAt<=g.tick+(low+high)/(2*CS)
      const amount=u.key==='sunshroom'?Math.round((mature?25:15)*(u.level>=2?1.5:1)):
        u.key==='twin'?50:(u.level>=2?50:25)+Math.min(100,(u.cropBonus||0)+(u.level>=3?i*15:0))
      const odds=high===low?1:clamp((span-low)/(high-low),0,1)
      ceiling+=amount;mean+=odds*amount
      low+=CROP_NEXT[0]/speed
      high+=CROP_NEXT[1]/speed
    }
  }
  const skies=g.sudden?50:25
  const ownSlow=g.spar?.bot===s&&g.spar.income<100
  let [low,high]=windowCS(g,null,ownSlow)
  const span=dt*100-AUTO,rate=supplySpeed(g)*incomeRate(g,s)
  // Sum the chance of each successive payout, bounded by its earliest and
  // latest possible arrival. This matters when three drops fit in one reply.
  for(let i=((ownSlow?g.botSkyCount:g.skyCount)||0)+1;low<=span;i++){
    mean+=skies*(span>=high?1:(span-low)/(high-low))
    ceiling+=skies
    const [early,late]=skyRange(i)
    low+=Math.floor(early/rate)
    high+=Math.floor(late/rate)
  }
  return {guaranteed,mean,ceiling}
}
// Estimate combinations in legal order. Sun discounts reset on the card
// being played. Custom minimum intervals and the card's own recharge are
// separate constraints, and a replacement still needs a host on the board.
export function forecast(g,s,seconds,b,sources){
  const team=g[s],bank=funds(g,s,seconds,sources),turn=playWindow(g,s,seconds)
  const {ready,cash,end,delay}=turn
  const cache=Object.create(null)
  const at=tick=>tick>=end?bank:cache[tick]??=funds(g,s,Math.max(0,tick-g.tick)/HZ,sources)
  const chance=(cost,m=bank)=>cost<=m.guaranteed?1:cost>m.ceiling?0:clamp(.54+(m.mean-cost)/58,.07,.95)
  const single=k=>cash[k]==null?0:chance(cash[k])
  function ordered(a,k){
    const fee=turn.pair(a,k)
    if(!Number.isFinite(fee))return 0
    const last=chance(fee)
    return !last||!delay||cash[a]<=team.money?last:Math.min(last,chance(cash[a],at(end-delay)))
  }
  const both=(a,k)=>Math.max(ordered(a,k),ordered(k,a))
  const max=keys=>Math.max(...keys.map(single),0)
  // A cast is possible before the wake animation completes. Keep the
  // activation clock separate from the player's ability to commit the bean.
  function effective(k,commit=false){
    const d=C[k]
    if(!d||d.side!==s)return 0
    if(!d.mushroom&&!d.requires)return single(k)
    let best=0
    for(const path of turn.options(k)){
      if(!commit&&path.finish>end)continue
      if(!path.steps.length){
        if(path.finish<=end)return 1
        continue
      }
      let tick=end-(commit?0:path.finish-path.steps.at(-1).tick),v=1
      for(let i=path.steps.length-1;i>=0;i--){
        const step=path.steps[i]
        if(step.tick>tick){v=0;break}
        if(step.fee>team.money)v=Math.min(v,chance(step.fee,at(tick)))
        if(v<=best)break
        tick-=step.gap??delay
      }
      best=Math.max(best,v)
      if(best===1)break
    }
    return best
  }
  const pair=(left,right)=>{
    let value=0
    for(const x of left)for(const y of right){
      value=Math.max(value,both(x,y))
      if(value===1)return 1
    }
    return value
  }
  const group=fn=>ready.filter(k=>fn(scout[k],C[k]))
  const tempo=group(v=>v.mobile&&(v.tempo>.38||v.flank||v.crossing<18))
  const breakers=group(v=>v.breach||v.direct)
  const support=group(v=>v.breach||v.shield||v.wave||v.cheap&&v.mobile)
  const fast=max(tempo),breach=max(breakers),push=pair(tempo,support)
  const fire=group((v,d)=>v.line&&!d.mushroom&&!d.requires||v.direct)
  const hold=group((v,d)=>v.wall||v.trap||d.cost===0&&d.mushroom)
  const follow=group((v,d)=>v.wall||v.trap||v.line&&!d.requires||v.burst||v.upgrades.length)
  const freeze=effective('freeze',true)
  let ash=effective('freeze'),guard=0
  const usable={}
  const responses=s==='p'?team.deck:ready
  for(const k of responses){
    const v=scout[k],q=effective(k)
    usable[k]=q
    if(s==='p'&&(v.burst||k==='squash')&&k!=='blover')ash=Math.max(ash,q)
    if(v.wall||v.trap||k==='bite')guard=Math.max(guard,q)
    if(!C[k].cost&&C[k].mushroom)guard=Math.max(guard,single(k))
  }
  guard=Math.max(guard,ash)
  const double=pair(fire,follow)
  const beam=available(g,s,ROOK)||available(g,s,BISHOP)
  const cut=available(g,s,KNIGHT)||available(g,s,QUEEN)||available(g,s,BISHOP)
  const tendencyOf=keys=>b?Math.max(0,...keys.map(id=>single(id)*tendency(g,s,{kind:'play',id},b)))/48:0
  const counters=Object.create(null)
  function rebut(id){
    if(counters[id]!=null)return counters[id]
    let best=0
    for(const k of responses)if(usable[k])best=Math.max(best,matchEdge(k,id)*usable[k])
    return counters[id]=best
  }
  return {bank,ready,single,both,max,effective,rebut,fast,breach,push,guard,ash,double,beam,cut,freeze,
    surge:.74*fast+.58*breach+1.16*push+.42*Number(cut)+.44*Number(beam)+.28*tendencyOf(tempo),
    stand:.7*guard+.75*ash+.98*double+.58*Number(beam)+.25*tendencyOf(hold)}
}
