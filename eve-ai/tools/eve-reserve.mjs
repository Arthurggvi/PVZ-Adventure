// Prior for the margin remaining after affordable defense. Values and
// resource windows come from the shared card definitions and public hand.
import {CARDS as C,BASE,GOAL,START_FUNDS as bank,FRONT} from '../shared/cards.js'
import {SUN_DISCOUNT} from '../shared/tarot.js'
import {scout} from '../solo/scouting.js'
import {output} from '../solo/output.js'
const small=C[BASE.p].cost,life=C[BASE.p].cd
const sat=x=>Math.max(0,Math.min(1,x)),bit=v=>Number(!!v)
const gun=output.pea.focus
export const draftAxes=[
 'fastSpread','smallStarts','lightBody','earlyScreen','largeHit','earlyDive','firstFast','cover',
 'gun','feed','income','lock','sustained','spread',
 'slow','counter','shield','earlyBody','bulb','dayPair','instant','multi','safeIncome','host'
]
export const openingPrior=[
  189,0,0,0,0,0,0,207,234,205,180,153,164,104,0,0,0,0,0,0,0,0,0,0
]
const cut=d=>d.cost<=small&&d.initial<=life&&(d.wall||d.line&&output[d.id]?.control>0)
export const squeezed=g=>g.p.bans.some(id=>cut(C[id]))
function zones(id){
 const d=C[id],v=scout[id],o=output[id]
 const ready=d.initial<=life&&!d.requires&&!d.mushroom
 const readyLine=d.line&&ready&&o?.focus
 const cheap=d.cost<=small
 const pressure=sat((o?.focus||0)/(gun*2))
 const many=ready&&o?.cross&&d.cost<bank
 const late=v.setup>bank,cycle=sat(2*life/v.period)
 return [
   readyLine&&cheap?sat(o.uncovered/gun)*sat(life/d.cd):0,
   bit(d.producer==='feed'&&!d.cost), d.quick&&v.farm?sat(d.hp/d.cost):0,
   bit(d.trap&&!d.cost&&!d.mushroom),
   readyLine&&!cheap?pressure*sat(bank/d.cost):0,many?sat(o.cross/(GOAL*gun)):0,
   sat(o?.control||0)*cycle,bit((d.quick||d.trap)&&!v.farm&&!d.mushroom)*sat(bank/Math.max(1,d.cost)),
   bit(v.wall)*sat(d.hp/(2*C.grave.hp))*sat(small/Math.max(1,d.cost)),
   bit(!d.cost&&v.first<2*life)*cycle,bit(d.mushroom&&v.farm),
   bit(d.mushroom&&d.line)*sat(small/v.setup),
   readyLine&&v.first===0&&o.delay<=1&&v.setup<=bank?cycle:0,bit(late)*pressure,
   bit(!d.mushroom&&v.farm&&d.cost<=small&&!d.economy),
   bit(v.upgrades.length)*cycle
 ]
}
const offset=draftAxes.indexOf('gun')
function danger(d,early){
 const haste=sat(2*life*(d.speed||0)/FRONT)
 const discount=d.cost?SUN_DISCOUNT*(GOAL+1)/d.cost:0
 const spread=d.speed&&d.cost<small?discount*haste*haste:0
 const cheap=d.cost<=small,run=d.speed&&d.initial<=2*life
 const t=sat(small/Math.max(1,d.cost)),cycle=sat(life*2/d.cd)
 return [
   early?sat(Math.max(0,spread-.45)*4.5/2.1):0,
   bit(cheap&&d.speed)*cycle*t,bit(d.speed&&d.cost<small)*sat(d.hp/C.grave.hp),
   bit(early&&d.screen)*t,bit(d.speed)*haste*sat(d.hp/(2*C.grave.hp))*t,
   bit(d.enemy&&cheap),bit(run)*haste*t,
   !early&&d.screen&&d.cost<=bank?t:0
 ]
}
export function reserve(g,s,moves,w){
 if(s!=='p'||!moves.length||w?.length!==draftAxes.length||g.spar?.bot===s&&g.spar.style!=='auto')return
 const ban=g.draftAction==='ban',owned=g.p.reserve?.length?g.p.deck.concat(g.p.reserve):g.p.deck
 const prior=moves[0].score
 const levels=Array(draftAxes.length-offset).fill(0)
 if(!ban)for(const k of owned){
   const v=zones(k)
   for(let i=0;i<v.length;i++)levels[i]=Math.max(levels[i],v[i])
 }
 let changed=false
 for(const m of moves){
   const v=ban?danger(C[m.id],g.z.deck.length===1):zones(m.id)
   let top=0,extra=0
   for(let i=0;i<v.length;i++){
     const value=w[i+(ban?0:offset)]*(ban?v[i]:Math.max(0,v[i]-levels[i]))
     extra+=value
     top=Math.max(value,top)
   }
   const margin=Math.max(-130,Math.min(245,top+(extra-top)*.35))
   if(margin){
      m.score+=sat(margin/(small*1.8))*(prior-m.score)*.99+margin
      changed=true
   }
 }
 if(changed)moves.sort((a,b)=>b.score-a.score)
}
