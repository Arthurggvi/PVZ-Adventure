// Think in future purchases when both fronts stall. A permanent rank
// only pays out on new copies, and a spent chess turn cannot defend now.
import {CARDS as C,TICK_RATE as H,SUDDEN,GOAL,others} from '../shared/cards.js'
import {available,PAWN,starsFor,STAR_INTERVAL} from '../shared/chess.js'
import {seconds,units} from '../shared/promotion-book.js'
import {cooldown} from '../shared/battle.js'
import {tierOf} from '../shared/promotions.js'
import {promotionContext,promotionValue} from './promotion-value.js'

function additions(side,key,level){
 if(side==='p')return 0
 const next=tierOf({key,level:level+1}),old=tierOf({key,level})
 if(!next)return 0
 const body=a=>Math.max(1,a?a.body+a.armor-(a.death??0):C[key].hp-(C[key].deathHP??0))
 const size=body(next)/body(old)-1
 const bite=(next.bite??1)/(old?.bite||1)-1
 return Math.max(0,size)+Math.max(0,bite)+Math.max(0,(next.tenacity??0)-(old?.tenacity||0))
}
export function longRank(g,b,o){
 if(!g.sudden)return
 const side=b.side,team=g[side],began=g.start+SUDDEN,t=g.tick
 // The resource catch-up is real only when goals have held, not on a
 // quick endgame. Track the objective counts and a clean purchase sample.
 const lead=g.p.stat.broken*8+g.z.stat.broken
 const current=b.stalemate
 if(!current||current.lead!==lead){
   b.stalemate={lead,since:Math.max(t,began),usage:{...team.stat.byCard}}
   return
 }
 const ticks=t-current.since
 if(ticks<2*STAR_INTERVAL||!available(g,side,PAWN)||team.strike||team.return||team.repair||
    g[others(side)].cast||g.p.stat.broken>=GOAL-1&&o.finish<6||o.threat<4)return
 const hand=starsFor(g,side)
 if(hand.next<=t)return
 const ctx=promotionContext(g,side,o)
 const horizon=Math.min(ticks/H,seconds.at(-1)+2*STAR_INTERVAL/H)
 let score=0,order
 for(const key of team.deck){
   const d=C[key],lv=team.levels[key]||0
   if(d.economy||d.producer||!units[key]?.steps[lv]||!seconds[lv])continue
   const n=(team.stat.byCard[key]||0)-(current.usage[key]||0)
   if(n<=0)continue
   // The referee already includes all overtime speed and Strength.
   const cycle=Math.max(1,cooldown(g,key))/H
   const wait=Math.max(seconds[lv],((team.cd[key]||0)-t)/H)
   const future=(horizon-wait)*Math.min(1/cycle,n*H/ticks)
   if(future<1)continue
   const expected=promotionValue(g,side,o,ctx,key)
   if(!(expected>0))continue
   const uplift=additions(side,key,lv)
   const value=expected*Math.log1p(future)*(1+uplift)
   if(value>score){order={kind:'skill',sign:PAWN,wave:hand.wave,key};score=value}
 }
 return order
}
