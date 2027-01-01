// Estimate first-wave readiness when producers can no longer be played.
// Count a host and its upgrade as one board position. A second planting or
// a coffee bean contributes its own cadence and treasury requirement.
import {CARDS as C,BASE,GOAL,START_FUNDS,slots,TICK_RATE as H} from '../shared/cards.js'
import {firstHaste,STEP_TICKS} from '../shared/overtime.js'
import {scout} from './scouting.js'
import {output} from './output.js'
import {clamp} from './random.js'
const sat=v=>clamp(v,0,1)
const interval=STEP_TICKS/H,empty=BASE.p,gun=output.pea.focus
const price=C[empty].cost
const cycle=d=>d.cd/firstHaste(d)
function spec(k,hand){
 const d=C[k],v=scout[k],f=output[k]
 if(!v||d.economy||d.producer||d.mushroom&&!hand.includes('coffee')||d.requires&&!hand.includes(d.requires))return
 const cooldown=Math.max(cycle(d),d.mushroom?cycle(C.coffee):0,d.requires?cycle(C[d.requires]):0)
 const base=d.requires?output[d.requires]:null
 const focus=Math.max(0,(f?.covered||0)-(base?.covered||0))
 const rate=focus/Math.max(gun,d.cost*gun/price)
 const available=sat(interval/(2*cooldown)) * sat((interval-(f?.delay||v.delay))/interval)
 const direct=+!!(v.line&&focus&&!d.requires)
 const shots=sat((focus/gun)*cycle(C.pea)/cooldown)
 const ready=available*sat((2*START_FUNDS+price)/(price+v.setup))
 return {v,d,direct,shots,focus,rate,ready}
}

export function readiness(g,s,moves){
 if(s!=='p'||g.draftAction!=='pick'||moves.length<2||g.spar?.bot===s&&g.spar.style!=='auto')return
 const team=g[s],hand=team.deck,free=slots(g,s)-hand.length
 if(team.tarot==='tower'||free>GOAL||free<1)return
 const active=hand.map(id=>spec(id,hand)).filter(Boolean)
 const guns=active.filter(o=>o.direct),need=GOAL-guns.length
 if(!guns.length)return
 const absent=hand.filter(id=>C[id].producer||C[id].economy).length
 const foes=g.z.deck.map(k=>scout[k]).filter(w=>w?.mobile)
 const danger=foes.filter(w=>w.hp>gun*w.crossing*GOAL||w.flank)
 const stress=sat(danger.length/Math.max(1,foes.length))
 const exposure=sat((absent-1)/Math.max(1,free)+stress/free)
 const safety=(o,w)=>sat((o.v.edge[w.id]||0)+o.focus*w.crossing/w.hp/2)*o.ready
 const gaps=danger.map(w=>[w,1-Math.max(...active.map(o=>safety(o,w)))])
 const scale=21,peak=moves[0].score
 for(const m of moves){
   if(m.score < -120)continue
   const v=spec(m.id,hand)
   if(!v){
     if(absent>1&&(C[m.id].producer||C[m.id].economy)&&need>0)m.score-=scale*exposure*3
     continue
   }
   const q=clamp(need/free,0,1)
   const best=gaps.reduce((value,[w,gap])=>Math.max(value,gap*safety(v,w)),0)
   // Redundancy matters if the preceding gun is still on cooldown.
   const next=v.direct*(v.shots+.6*sat(v.rate))*.625*v.ready
   const gain=exposure*sat(next*q+best)
   if(!gain)continue
   m.score+=gain*(Math.max(0,peak-m.score)+3*scale)
   m.coverage=(m.coverage||0)+gain
 }
 moves.sort((a,b)=>b.score-a.score)
}
