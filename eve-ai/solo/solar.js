// At the first deal the Sun can fund one shooter with several prior discounts.
// Use the actual two-card setup, reload speed and a legal wake-up slot. Once
// supported, rank complementary fire against the measured five-file probes.
import {CARDS as C,BASE,START_FUNDS,slots,TICK_RATE as H,GOAL} from '../shared/cards.js'
import {SUN_DISCOUNT} from '../shared/tarot.js'
import {FIRST_STAR} from '../shared/chess.js'
import {scout} from './scouting.js'
import {output} from './output.js'
const cadence=C.coffee.cd,round=FIRST_STAR/H
const base=C[BASE.p],typical=output.pea.focus
const clamp=x=>Math.min(1,Math.max(0,x))
export function tempoPair(d){
 if(!d?.mushroom||(!d.line&&!d.producer)||d.requires)return 0
 const reload=Math.max(d.cd,cadence)
 const start=Math.max(C.coffee.initial,d.initial)
 const triggers=Math.max(0,Math.ceil((round-start)/reload))
 const budget=Math.max(0,d.cost+C.coffee.cost-SUN_DISCOUNT)
 return clamp((base.cost-budget+2*SUN_DISCOUNT)/base.cost)*clamp(triggers*cadence/round)
}
function cover(d){
 const v=output[d.id]
 if(d.requires||d.mushroom||d.initial>base.cd||!v?.focus)return [0,0,0,0]
 const free=START_FUNDS+(GOAL+1)*SUN_DISCOUNT
 const access=clamp(free/Math.max(1,d.cost))**3
 const tempo=clamp(2*cadence/Math.max(1,d.cd))
 const aim=d.line?tempo*access:0
 return [
   aim*clamp(v.covered/(2*typical))*clamp(1.1/Math.max(.1,v.delay)),
   aim*clamp(v.control)*clamp(v.covered/typical),
   tempo*access*clamp(v.cross/(GOAL*typical))*clamp(START_FUNDS/Math.max(1,d.cost)),
   aim*clamp(v.covered/typical)*clamp((START_FUNDS-SUN_DISCOUNT)/Math.max(1,d.cost))
 ]
}
export function solar(g,s,moves){
 if(s!=='p'||g.p.tarot!=='sun'||g.draftAction!=='pick'||!SUN_DISCOUNT||moves.length<2||
   g.spar?.bot===s&&g.spar.style!=='auto')return
 const own=g.p,have=own.deck,awake=have.includes('coffee'),room=slots(g,s)-have.length
 const anchor=Math.max(...have.map(k=>tempoPair(C[k])))
 if(!awake&&own.bans.includes('coffee')||!anchor&&!moves.some(m=>tempoPair(C[m.id])>0))return relay(g,moves)
 if(!awake&&room<2&&!anchor)return
 const window=clamp(SUN_DISCOUNT*(have.length+room-2)/C.coffee.cost)
 const coverage=[0,0,0,0]
 for(const k of have){
   const a=cover(C[k])
   for(let i=0;i<a.length;i++)coverage[i]=Math.max(coverage[i],a[i])
 }
 const rates=[1.23,1.03,1,.61]
 const prior=moves[0].score
 const urgency=anchor&&!awake&&room<=2
 for(const m of moves){
   const d=C[m.id]
   let appeal=0
   if(anchor&&!awake&&m.id==='coffee'){
     appeal=urgency?1.75:coverage[0]>.6?1.52:.87
   }else if(!anchor){
     appeal=tempoPair(d)*(d.producer?2.45:2.05)
   }else if(!urgency){
     const strength=cover(d)
     for(let i=0;i<rates.length;i++)appeal=Math.max(appeal,rates[i]*(strength[i]-coverage[i]))
   }
   if(appeal>0){
     const gap=clamp(appeal)*Math.max(0,prior-m.score)
     m.score+=window*(gap*.88+appeal*base.cost*1.85)
   }
 }
 moves.sort((a,b)=>b.score-a.score)
}

// Opponent's Sun creates repeatable zero-cost starts. An unbanned, awake
// income/suppression pair is especially hard to undo after the first picks.
// Consider the actual remaining cards and use the same cadence as our planner.
export function disrupt(g,s,moves){
 // Only spend both first-round bans on cycling when we have a refill
 // engine or multiple skill replies. A scarce reserve needs the usual
 // protection against the ordinary shooter and its upgrades.
 if(g.z.tarot!=='sun'&&g.z.tarot!=='death'&&g.z.tarot!=='star')return
 if(s!=='z'||g.p.tarot!=='sun'||g.draftAction!=='ban'||!SUN_DISCOUNT||moves.length<2||
   g.p.bans.includes('coffee')||g.p.deck.length>1||g.spar?.bot===s&&g.spar.style!=='auto')return
 const prior=moves[0].score
 let altered=false
 for(const m of moves){
   const rate=tempoPair(C[m.id])
   if(!rate)continue
   const cycling=clamp((slots(g,'p')-2)*SUN_DISCOUNT/C.coffee.cost)
   m.score+=cycling*(Math.max(0,prior-m.score)*clamp(1.7*rate)+rate*base.cost*2.65)
   altered=true
 }
 if(altered)moves.sort((a,b)=>b.score-a.score)
}

// If the early wake-up pair was denied, reprice the first-round hand.
// Protect a cheap shooter and its area upgrade before the next bans.
// Match spare slots to burst income, free cycling, slow and adjacent fire.
export function relayRoles(d,owned,removed){
 const q=output[d.id],a=scout[d.id],available=k=>!removed.includes(k)
 const speed=clamp(cadence/Math.max(1,d.cd))
 const launch=d.initial<=base.cd&&d.line&&!d.mushroom&&!d.requires
 const free=d.cost===0&&!d.requires&&d.initial<=round/3
 const direct=launch?clamp((q?.covered||0)/typical)*speed:0
 const host=d.requires&&owned.includes(d.requires)&&d.line
 const offset=host?output[d.requires]?.covered||0:0
 const joint=host?clamp(((q?.covered||0)-offset+(q?.cross||0))/(2*typical)):0
 const unlock=a.upgrades.some(k=>C[k].requires===d.id&&available(k)&&output[k]?.cross>typical)
 return [
  direct*clamp(base.cost/Math.max(1,d.cost))**2*(unlock?1:.52),
  a.farm&&d.quick&&d.initial<round?clamp(START_FUNDS/Math.max(1,d.cost)):0,
  joint*clamp((round-d.initial)/(round/2)),
  free?clamp(2*speed):0,
  direct*clamp(q?.control||0),
  cover(d)[2]
 ]
}
function relay(g,moves){
 const team=g.p,have=team.deck,removed=team.bans
 const gains=[1.9,1.67,1.49,1.32,1.17,1.68],prior=moves[0].score
 const covered=gains.map(()=>0)
 for(const k of have){
   const strength=relayRoles(C[k],have,removed)
   for(let j=0;j<covered.length;j++)covered[j]=Math.max(covered[j],strength[j])
 }
 const fuel=clamp(SUN_DISCOUNT*(slots(g,'p')-2)/C.coffee.cost)
 for(const m of moves){
   const strength=relayRoles(C[m.id],have,removed)
   let add=0
   for(let j=0;j<gains.length;j++)add=Math.max(add,(strength[j]-covered[j])*gains[j])
   if(add>0)m.score+=fuel*(clamp(add)*(prior-m.score)*.93+add*base.cost*1.9)
 }
 moves.sort((a,b)=>b.score-a.score)
}
