// When the first ban takes away inexpensive stall, prioritize a cheap
// firing lane and new sources of income. This is a soft BP prior. Legal
// picks and the opponent's next reply still go through the search tree.
import {CARDS as C,BASE,START_FUNDS as bank,GOAL,FRONT} from '../shared/cards.js'
import {SUN_DISCOUNT} from '../shared/tarot.js'
import {scout} from './scouting.js'
import {output} from './output.js'
const small=C[BASE.p].cost,life=C[BASE.p].cd
const sat=x=>Math.max(0,Math.min(1,x))
const gun=output.pea.focus
function removed(k){
 const d=C[k]
 return d.cost<=small&&d.initial<=life&&(d.wall||d.line&&output[k]?.control>0)
}
function replacement(id){
 const d=C[id],v=scout[id],o=output[id]
 const ready=d.initial<=life&&!d.requires&&!d.mushroom
 const readyLine=d.line&&ready&&o?.focus
 const cheap=d.cost<=small
 const pressure=sat((o?.focus||0)/(gun*2))
 const many=ready&&o?.cross&&d.cost<bank
 return [
   readyLine&&cheap?sat(o.uncovered/gun)*sat(life/d.cd):0,
   d.producer==='feed'&&!d.cost?1:0,
   d.quick&&v.farm?sat(bank/Math.max(1,d.cost)):0,
   d.trap&&!d.cost&&!d.mushroom?1:0,
   readyLine&&!cheap?pressure*sat(bank/d.cost):0,
   many?sat(o.cross/(GOAL*gun)):0
 ]
}
const importance=[2.6,2.28,2,1.7,1.82,1.16]
function intercept(d){
 // Cheap attacks with a short walk can spread faster than a low-cost
 // shooter reloads. With the second bans protect direct fire from screens.
 const haste=sat(2*life*(d.speed||0)/FRONT)
 const discount=d.cost?SUN_DISCOUNT*(GOAL+1)/d.cost:0
 return d.speed&&d.cost<small?discount*haste*haste:0
}
export function liquidity(g,s,moves){
 if(s!=='p'||g.z.tarot!=='sun'||g.p.tarot==='sun'||!moves.length||g.spar?.bot===s&&g.spar.style!=='auto'||
   !g.p.bans.some(removed))return
 const prior=moves[0].score
 const ban=g.draftAction==='ban',owned=g.p.deck.concat(g.p.reserve||[])
 const levels=importance.map(()=>0)
 if(!ban)for(const k of owned){
   const v=replacement(k)
   for(let i=0;i<v.length;i++)levels[i]=Math.max(levels[i],v[i])
 }
 let changed=false
 for(const m of moves){
   const d=C[m.id]
   let score=0
   if(ban){
     if(g.z.deck.length===1)score=Math.max(0,intercept(d)-.45)*4.5
     else if(d.screen&&d.cost<=bank)score=2.3*sat(small/d.cost)
   }else{
     const v=replacement(m.id)
     for(let i=0;i<v.length;i++)score=Math.max(score,importance[i]*(v[i]-levels[i]))
   }
   if(score>0){
     m.score+=sat(score)*(prior-m.score)*.99+score*small*1.8
     changed=true
   }
 }
 if(changed)moves.sort((a,b)=>b.score-a.score)
}
