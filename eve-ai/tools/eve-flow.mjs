// A correction to the public plant action prior. All card/lane features
// are sampled before a play. The normal survival and finish solver still
// evaluates concrete legal commands after this ordering pass.
import {BASE,CARDS as C,COLS,GOAL,ROWS,TARGET_HP,TICK_RATE as H,START_FUNDS} from '../shared/cards.js'
import {price} from '../shared/tarot.js'
import {FIRST_STAR,STAR_INTERVAL} from '../shared/chess.js'
import {profile} from '../solo/output.js'
export const moveAxes=[
 'firstFarm','laterFarm','protectedFarm','spreadFarm','farmAhead',
 'spendBeforeIncome','rush','focus','newLine','easyTarget','crowded',
 'plug','screen','leadTime','wing','coveredGun','large','lock',
 'cropValue','stall','flank','cheap','timed','counter'
]
const sat=x=>Math.min(1,Math.max(0,x))
const spend=C[BASE.p].cost
const base=profile('pea',0).focus
const start=FIRST_STAR/H, span=STAR_INTERVAL/H
export function shapeAction(g,o,moves,weights){
 if(!weights||weights.length!==moveAxes.length||!moves.length||g.p.stat.broken>=GOAL-1||o.threat<C[BASE.p].cd||g.sudden)return
 const time=sat((start+span*2-o.age)/span)
 if(!time)return
 const team=g.p
 const early=sat(1-o.age/start),next=sat(1-(team.cd[BASE.p]-g.tick)/(H*C[BASE.p].cd))
 const ratio=sat(o.farms/ROWS),burst=sat(1-Math.abs(start-o.age)/span)
 const flat=team.tarot!=='death'&&team.tarot!=='sun'
 for(const m of moves){
   const c=m.cmd,r=o.rows[c.y],k=c.id,d=C[k]
   if(c.kind!=='play'||!r||!d||m.score<35||r.open&&r.eta<=span*.5||m.score>320)continue
   const gun=Number(!!d.line||!!d.requires&&!!C[d.requires]?.line)
   const cost=price(g,'p',k),spendable=team.money-cost
   const eco=Number(!!d.producer&&(!d.mushroom||team.deck.includes('coffee')&&c.x<ROWS/2))
   const block=Number(!gun&&!eco),active=Number(!!r.lead&&!r.trap)
   const shade=active*sat((r.mass-r.guard*Math.min(span,r.eta))/C[BASE.z].hp)
   const fire=sat(r.fire/(2*base))
   const cash=sat((spend-spendable)/spend)
   const fresh=Number(!!r.flag)*sat((TARGET_HP-r.load)/TARGET_HP)
   const empty=Number(r.fire===0&&r.flag>0)
   const p=profile(k,team.levels[k]||0)
   const flank=sat((p?.cross||0)/(base*2)),nuke=sat((p?.covered||0)/(base*2))
   const high=sat((cost-spend)/START_FUNDS)
   const near=active*sat(1-r.eta/span),protect=sat(r.farms/2)
   const values=[
    eco*(1-ratio)*early,eco*ratio,eco*(fire-shade),eco*(1-protect),eco*sat((o.farms-o.graves)/GOAL),
    Number(!eco&&cost>0)*cash*next*early,gun*early,gun*fire,gun*empty,gun*fresh,gun*active,
    block*active,block*fire,gun*shade*(1-near),gun*Math.abs(2*r.y/(ROWS-1)-1),gun*nuke,
    high,gun*sat(p?.control||0),protect*(shade+near)*.5,block*sat(c.x/(COLS-1)),
    flank,Number(flat)*gun*sat(spend/Math.max(1,cost)),burst*gun,block*shade
   ]
   let score=0
   for(let j=0;j<values.length;j++)score+=weights[j]*values[j]
   m.score+=time*Math.max(-2.5*spend,Math.min(2.5*spend,score))
 }
 moves.sort((a,b)=>b.score-a.score)
 while(moves.length&&moves.at(-1).score<35)moves.pop()
}