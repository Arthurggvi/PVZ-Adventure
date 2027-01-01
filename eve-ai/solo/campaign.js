// Long-horizon objectives. Only the current public observation is accepted.
// The coach compares sustained policies with identical drafts and opponents.
// An objective narrows the feasible task, never adjusts an action's score.
import {CARDS as C,ROWS,GOAL,TICK_RATE as H,SUDDEN,TARGET_HP,START_FUNDS,others,BASE} from '../shared/cards.js'
import {RULE_VERSION} from '../shared/version.js'
import {checkpoint} from './campaign-model.js'
import {vote,objectives} from './campaign-vote.js'
import {guards,GUARDS,OPENING_END,MIDDLE_END} from '../shared/pace.js'
import {STAR_INTERVAL} from '../shared/chess.js'
import {price} from '../shared/tarot.js'
import {inspect} from './board.js'
import {farm,streamValue,portfolio} from './harvest.js'
import {scout} from './scouting.js'
import {critical} from './rollout.js'
import {filesFor} from './output.js'
import {clamp,sum} from './random.js'

export const periods=[0,OPENING_END*H,MIDDLE_END*H]
export const goals=objectives
export const segment=t=>t<periods[1]?0:t<periods[2]?1:2
const width=STAR_INTERVAL/H
const signed=x=>clamp(x,-1,1)
const lean=(a,b,unit=1)=>(a-b)/(a+b+unit)
const has=(d,s)=>s==='p'?d.line:d.mobile||d.wave

// Match-level facts, no card names or seed. Includes the flow expected to
// survive to the next wave and the damage needed to turn it into a win.
export function outlook(g,s,o=inspect(g)){
  const us=g[s],other=others(s),them=g[other],r=o.rows
  const flow=a=>portfolio(g,a,o,width*2).gross
  const profile=a=>{
    const hand=a.deck.map(k=>scout[k]).filter(Boolean)
    const reach=hand.filter(d=>has(d,a===g.p?'p':'z'))
    return [reach.length,reach.filter(d=>d.setup<=START_FUNDS).length,
      sum(reach,d=>d.impact),sum(hand,d=>d.stop),sum(hand,d=>d.tempo)]
  }
  const own=profile(us),enemy=profile(them)
  const rate=s==='p'?1:-1,doors=r.filter(q=>q.cart!==1)
  const cost=a=>sum(g[a].deck.filter(k=>!C[k].economy),k=>price(g,a,k))/(g[a].deck.length-1||1)
  const strength=r.map(q=>q.fire*width/(TARGET_HP+q.load))
  const pressure=r.map(q=>q.mass/(C.grave.hp+q.fire*width+q.shield))
  const ready=a=>sum(a.deck,k=>+(a.cd[k]<=g.tick+STAR_INTERVAL&&a.money>=price(g,a===us?s:other,k)))
  return [
    lean(us.money,them.money,START_FUNDS),lean(flow(s),flow(other),START_FUNDS),
    lean(us.stat.earned,them.stat.earned,START_FUNDS),lean(cost(s),cost(other),START_FUNDS),
    (guards(g,s)-guards(g,other))/GUARDS,lean(ready(us),ready(them)),
    rate*(g.p.stat.broken/GOAL-doors.length/ROWS),
    rate*(r.filter(q=>q.flag&&q.fire).length-r.filter(q=>q.mobs.length).length)/ROWS,
    rate*lean(sum(strength,v=>v),sum(pressure,v=>v)),rate*lean(Math.max(...strength),Math.max(...pressure)),
    rate*doors.filter(q=>!q.fire&&!q.walls).length/ROWS,
    ...own.map((x,i)=>lean(x,enemy[i])),
    signed((SUDDEN-(g.tick-g.start))/(2*STAR_INTERVAL)),Number(g.sudden||false)]
}
function active(g,b,o){
  if(b.level!==3||b.plan?.train||g.phase!=='battle'||g.spar?.bot===b.side&&g.spar.style&&g.spar.style!=='auto')return
  const phase=segment(g.tick-g.start)
  if(b.course?.phase===phase)return b.course
  const net=checkpoint.rules===RULE_VERSION?checkpoint.weights[b.side+phase]:null
  const goal=b.instruct?.(g,b.side,phase)??(net?vote(net,outlook(g,b.side,o))?.choice:'')
  b.course={phase,goal}
  return b.course
}
export function commandPlan(g,b,o,list){
  if(!list.length)return
  const plan=active(g,b,o)
  if(!plan?.goal||list[0].cmd.kind!=='play'||b.purchase)return
  const s=b.side,p=s==='p',us=g[s],goal=plan.goal
  const {p:win,z:loss}=critical(g,o)
  // Imminent outcomes, move/skill chains and commitments have precedence.
  if(win||loss||us.strike||us.return||us.cast||us.repair>g.tick||
    g[others(s)].cast||b.intent?.riskTime<width/4)return
  const top=list[0].cmd
  if(!price(g,s,top.id)||C[top.id].requires||C[top.id].quick)return
  let best=-Infinity
  const orders=[]
  for(const a of list){
    const {cmd}=a
    if(cmd.kind!=='play')continue
    const {id,x,y}=cmd,d=scout[id],r=o.rows[y]
    if(!r||!d)continue
    let value
    if(goal==='grow'){
      if(g.sudden||!farm(id)||C[id].mushroom&&!us.deck.includes('coffee'))continue
      const horizon=Math.min(width*2,(SUDDEN-g.tick+g.start)/H)
      const stream=streamValue(g,s,o,{key:id,level:us.levels[id]||0,x,y,price:price(g,s,id),horizon})
      if(stream.net<=0)continue
      value=stream.net
    }else if(goal==='cover'){
      if(p){
        if(!r.lead||!(d.line||d.wall||d.trap||d.stop)||r.cart===1&&r.fire*r.eta>r.mass)continue
        value=(1+Number(!r.cart))*(r.need+r.danger)/(1+r.eta/width)
      }else{
        if(!r.flag||!r.fire||!(d.blocker||d.mobile||d.direct||farm(id)))continue
        value=r.fire*width/(r.flag+r.load)
      }
    }else{
      if(!has(d,s)||farm(id))continue
      if(goal==='spread'){
        const multiple=p&&filesFor(id,us.levels[id])>1
        value=0
        if(p)for(const q of o.rows){
          if(q.y!==y&&(!multiple||Math.abs(q.y-y)>1))continue
          if(q.flag||!q.cart)value+=(1+Number(!q.cart)+Number(!!q.lead))/(1+q.fire*width/TARGET_HP)
        }
        else if(r.cart>=0)value=(1+Number(!r.cart))/(1+r.mobs.length+r.fire*width/C.grave.hp)
      }else if(goal==='drive'){
        if(p){
          if(!r.flag)continue
          value=(r.fire+TARGET_HP/width)/(r.flag+r.load)
        }else{
          if(r.cart<0)continue
          value=(1+Number(!r.cart))*(r.mass+C.grave.hp)/(C.grave.hp+r.shield+width*r.fire)
        }
      }
    }
    if(!(value>0)||value<best)continue
    if(value>best){orders.length=0;best=value}
    orders.push(a)
  }
  if(!orders.length||orders.includes(list[0]))return
  // Keep the short-horizon solver in charge of execution and reply search.
  // No scripted coordinate, card, payment or additional action is issued.
  list.length=0
  for(const a of orders)list.push(a)
  plan.orders=(plan.orders||0)+1
}
