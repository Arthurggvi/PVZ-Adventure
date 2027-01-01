// A balloon over a spent mower is a deadline, not merely a large health bar.
// Subtract the cast time, not just the time to afford a card. A fan has an
// earlier deadline: after x < 5 it delays the balloon but no longer ejects it.
import {TICK_RATE as HZ,COLS} from '../shared/cards.js'
import {price,SUN_DISCOUNT} from '../shared/tarot.js'
import {spotError} from './placement.js'
import {pace,life,intercept} from './board.js'
import {funds} from './finance.js'

export function airCover(g,o,list){
  const side='p',p=g.p
  if(!o.holes||p.repair>g.tick)return
  const crises=[]
  for(const r of o.rows)if(r.open){
    for(const u of r.mobs){
      if(!u.air||u.jump||u.reverse)continue
      const {x,wait}=intercept(g,u)
      const speed=Math.max(.15,pace(g,u))
      const eta=wait+(x+.81)/speed
      // A tall-nut in the actual path pops only the ordinary balloon.
      if(u.key==='balloon'&&r.p.some(v=>v.key==='tall'&&v.x<=x+.25&&!v.ladder&&v.hp>0))continue
      if(r.p.some(v=>v.key==='pepper'&&v.cd>g.tick))continue
      if(eta>25||eta<.45||life(g,u)<Math.max(0,eta-4)*r.air*.7&&u.key==='balloon')continue
      crises.push({r,u,x,speed,eta,wait})
    }
  }
  if(!crises.length)return
  crises.sort((a,b)=>a.eta-b.eta)
  const {r,u,x,speed,eta,wait}=crises[0]
  if(p.stat.broken>=2&&o.finish+2<eta&&eta>5)return
  const plans=[]
  function propose(k,last,rank){
    if(!(last>0)||!p.deck.includes(k)||p.cd[k]>g.tick+last*HZ)return
    if(k==='tall'&&![0,1,2,3,4,5].some(file=>file<x+.18&&!spotError(g,'p',k,file,r.y)))return
    const cash=price(g,side,k),bank=funds(g,side,last)
    if(bank.ceiling<cash||bank.mean+14<cash)return
    // Reserve the portion future *likely* income cannot cover. In-flight
    // tokens are guaranteed; speculative crops do not count at full value.
    const expected=bank.guaranteed+(bank.mean-bank.guaranteed)*.76
    const hold=Math.max(0,cash+p.money-expected)
    plans.push({k,last,cash,hold,rank:rank-cash*.12-Math.max(0,cash-bank.mean)})
  }
  propose('blover',wait+(x-(COLS-4))/speed-.57,crises.length>1?141:111)
  if(u.key==='balloon')propose('tall',wait+x/speed-.42,r.mobs.length>1?109:92)
  propose('pepper',eta-1.37,r.mobs.length>1?117:86)
  plans.sort((a,b)=>b.rank-a.rank)
  const plan=plans[0]
  if(!plan)return
  for(const a of list){
    const c=a.cmd,id=c.id
    if(c.kind!=='play')continue
    if(id===plan.k&&(id==='blover'||c.y===r.y)){
      // Clear before the deadline. Do not expose the only pepper to an
      // answering shield fifteen seconds before the entry.
      a.score+=(id==='blover'||id==='tall'||plan.last<5?178:28)
      continue
    }
    const cost=price(g,side,id)
    if(!cost)continue
    const lane=o.rows[c.y]
    if(lane!==r&&lane?.open&&lane.lead&&lane.eta<eta)continue
    if(c.y===r.y&&['tall','pepper','cherry','blover','freeze'].includes(id))continue
    if(id==='bloom'&&plan.last>3)continue
    if(p.stat.broken===2&&lane?.flag&&lane.finish<eta-1)continue
    const discount=p.tarot==='sun'?SUN_DISCOUNT:0
    if(p.money-cost+discount<plan.hold||id===plan.k){
      // A hit can accelerate the projectile race. Leave that option in the
      // real simulator when less than one volley separates the two goals.
      if(o.finish<=eta+1&&p.stat.broken===2)a.score-=65
      else a.score=0
    }
  }
  return plan
}
