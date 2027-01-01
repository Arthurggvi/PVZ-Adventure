// One simultaneous information set, two proposals a side, then fresh
// responses after the casts are visible. No mutation of the displayed game.
import {act,advance} from '../shared/match.js'
import {TICK_RATE as H,SUDDEN} from '../shared/cards.js'
import {STAR_INTERVAL} from '../shared/chess.js'
import {inspect} from '../solo/board.js'
import {critical} from '../solo/rollout.js'
import {options} from '../solo/options.js'
import {arrange} from '../solo/director.js'
import {samplePosition} from '../solo/perception.js'
import {evaluator} from '../solo/field-infer.js'
import {clamp} from '../solo/random.js'
import {RULE_VERSION} from '../shared/version.js'
import {encode,local,shared} from './input.js'
import {visiblePosition} from './observe.js'

const bounds=5
export function scoreField(network){
  if(network.meta.rules!==RULE_VERSION||!network.members.length)throw Error('stale position model')
  const judges=network.members.map(m=>{
    if(m.shared!==shared||m.local!==local)throw Error('incompatible position model')
    return evaluator(m)
  })
  return (g,o,members=null)=>{
    const x=encode(g,o)
    let v=0
    for(const judge of judges){
      const prediction=judge(x)
      v+=prediction
      if(members)members.push(clamp(prediction,-bounds,bounds))
    }
    return clamp(v/judges.length,-bounds,bounds)
  }
}
// Value from the plant seat of a simultaneous zero-sum 1x1 .. 2x2 game.
// Check the pure guarantees and the possible mixed-strategy intersection.
export function matrixValue(pay){
  if(pay.length===1)return Math.min(...pay[0])
  if(pay[0].length===1)return Math.max(pay[0][0],pay[1][0])
  const [[a,b],[c,d]]=pay
  const pure=Math.max(Math.min(a,b),Math.min(c,d))
  const den=a-b-c+d
  if(Math.abs(den)<1e-8)return pure
  const mix=(d-c)/den
  if(mix<=0||mix>=1)return pure
  return Math.max(pure,Math.min(mix*a+(1-mix)*c,mix*b+(1-mix)*d))
}
const candidateKey=k=>k.kind==='skill'?'s'+k.sign+'-'+k.follow:k.id||k.kind
function menu(v,s,o,race){
  const b={side:s,level:3,habit:{}}
  const actions=options(v,s,o,b,true)
  if(actions.length)arrange(v,s,o,b,actions,true)
  if(!actions.length)return [null]
  const best=actions[0].cmd
  const next=actions.find(q=>candidateKey(q.cmd)!==candidateKey(best)||q.cmd.y!==best.y)
  if(next)return [best,next.cmd]
  return race?[best,null]:[best]
}
const order=[['p','z'],['z','p']]
// Re-evaluate publicly visible replies on the sampled position.
function respond(g,s,urgent){
  if(g.phase!=='battle')return
  const view=visiblePosition(g),o=inspect(view)
  const optionsNow=options(view,s,o,{side:s,level:3,habit:{}},true)
  if(!optionsNow.length)return
  if(urgent)arrange(view,s,o,{side:s,level:3,habit:{}},optionsNow,true)
  if(optionsNow[0])act(g,s,optionsNow[0].cmd)
}
function trial(frame,p,z,sequence,horizon,urgent,value){
  const g=JSON.parse(frame),start=g.tick
  for(const s of sequence){
    const c=s==='p'?p:z
    if(c)act(g,s,{...c})
  }
  advance(g,7)
  for(const s of sequence)respond(g,s,urgent)
  advance(g,Math.min(21,horizon-7))
  if(g.phase==='battle'&&g.tick-start<horizon){
    if(urgent||g.z.cast||g.p.cast||g.z.strike||g.p.strike||g.p.return||g.z.return)
      for(const s of sequence)respond(g,s,true)
    advance(g,horizon-(g.tick-start))
  }
  if(g.phase==='over')return g.winner==='p'?bounds:-bounds
  return value(visiblePosition(g))
}
export function investigate(g,value){
  const o=inspect(g),raw=value(g,o),race=critical(g,o)
  const age=g.tick-g.start
  const urgent=!!(race.p||race.z||g.p.cast||g.z.cast||Math.abs(SUDDEN-age)<=4*H)
  const a=menu(g,'p',o,urgent),b=menu(g,'z',o,urgent)
  const load=g.units.length+g.shots.length/2+g.jobs.length/2
  const horizon=urgent?Math.round((load>48?3:4.5)*H):Math.round((load>34?2:3)*H)
  const block=Math.floor(age/STAR_INTERVAL)
  const frames=order.map((_,i)=>samplePosition(g,'w',Math.imul(block+11,i?39177:78403)>>>0))
  let runs=0,low=bounds,high=-bounds
  const scores=frames.map((frame,j)=>{
    const payoff=a.map(p=>b.map(z=>{
      const score=trial(frame,p,z,order[j],horizon,urgent,value)
      low=Math.min(low,score);high=Math.max(high,score);runs++
      return score
    }))
    return matrixValue(payoff)
  })
  const forward=(scores[0]+scores[1])/2
  return {raw,forward,low,high,age:age/H,urgent,runs,horizon}
}
