// Preserve a small search budget for lines missing in the imitation data.
// One early and one late projection; both use public draft information.
// Relative coverage is measured against the best card already in the hand.
import {BASE,CARDS as C,START_FUNDS,GOAL,TARGET_HP} from '../shared/cards.js'
import {refinePicks} from './pick-order.js'
import {conversion} from './conversion.js'
import {composition} from './composition.js'
import {scout} from './scouting.js'
import {output} from './output.js'
import {reach} from './afford.js'
import {clamp} from './random.js'

const sat=x=>clamp(x,0,1)
const base=output.pea.focus
const castTime=C[BASE.p].cd
// Coverage across isolated targets, a blocked file, three files, a packed
// advance and an emergency. Count only one opening hit of a slow weapon.
function battery(v,shape){
  const a=output[v.id],d=C[v.id]
  if(!a?.focus||!d.line)return null
  const budget=castTime*GOAL
  const retain=Math.min(1,shape.hp/Math.max(1,a.burst))
  const available=1/(1+(v.first+Math.max(0,v.period-budget))/Math.max(1,budget*3))
  const effective=available*(1+.4*a.control)
  const exposed=Math.min(a.uncovered,TARGET_HP*GOAL/budget)
  const single=a.focus*(1-shape.weight)+a.covered*shape.weight
  const spread=shape.width*a.files+(1-shape.width)*single
  const time=sat(1-a.delay/budget)
  return [effective*exposed*time,effective*single*retain*time,
    effective*spread*retain*time,effective*a.pack*retain*time,
    effective*a.focus*sat(1-a.delay/castTime)]
}
function bridge(x,v){
  if(v.setup<=START_FUNDS)return 1
  const seen=reach(x.table,C[v.id],true)
  const demand=v.setup+C[BASE[x.s]].cost*Math.min(2,x.them.tempo)
  // The population curve reflects the old agents' spending preferences.
  // It must not rule out an unseen purchase a protected economy can fund.
  const viable=sat((x.ceiling-demand)/Math.max(1,demand))
  const runway=sat(x.us.tempo/(1+x.them.tempo))
  return seen+(1-seen)*viable*runway*((x.us.farm||x.style==='guard')?.8:.5)
}
function frontier(x){
  const batteryMap=new Map(),shape=x.finish?.shape
  const maxima=[0,0,0,0,0]
  if(shape)for(const id of x.hand){
    const f=battery(scout[id],shape)
    if(!f||C[id].mushroom&&!x.hand.includes('coffee'))continue
    batteryMap.set(id,f)
    for(let j=0;j<f.length;j++)maxima[j]=Math.max(maxima[j],f[j])
  }
  return v=>{
    const d=C[v.id]
    if(d.requires&&!x.hand.includes(d.requires)||d.mushroom&&!x.hand.includes('coffee'))return 0
    const access=bridge(x,v)
    let counter=0
    for(const k of x.foe)if(!C[k].economy)
      counter=Math.max(counter,(v.edge[k]||0)-x.answers[k])
    const f=shape&&battery(v,shape)
    if(!f)return counter*access
    const host=batteryMap.get(d.requires)
    const delta=f.map((z,j)=>sat((z-Math.max(maxima[j],host?.[j]||0))/(base+maxima[j]*.5)))
    const early=delta[4],siege=delta[0],lane=delta[1]
    const area=delta[2]*shape.width+delta[3]*shape.crowd
    const payoff=siege*.52+lane*.5+area*.6+early*.45
    const haste=sat(x.them.tempo/(1+x.us.tempo))
    return access*(payoff*(1-haste*(d.initial>castTime?.65:.18))+.58*counter)
  }
}
// The extra edge must pass all regular legality checks and the full rollout
// before it can be selected. No reserved card, slot or minimum price.
export function explore(g,s,moves,limit){
  if(g.draftAction!=='pick'||moves.length<=limit||limit<3)return
  const x=composition(g,s,true)
  if(x.style==='rush'||x.space>4||!x.us.start||x.us.reach<2)return
  conversion(x,moves,21)
  if(x.space>3){moves.sort((a,b)=>b.score-a.score);return}
  const grade=frontier(x),temp=21,prior=moves[0].score
  let best,bonus=0
  for(const move of moves){
    if(move.score<-120)continue
    const delta=grade(scout[move.id])
    if(delta<=0)continue
    // A learned preference is a prior. Reduce its confidence when a new
    // card can cover a demonstrably different threat.
    const logGap=Math.max(0,(prior-move.score)/temp)
    const surprise=sat(delta)
    const v=scout[move.id]
    if(x.finish&&v.line){
      // Closed-loop teachers often never purchased an expensive weapon. A
      // funded, complementary firing pattern therefore has a noisy logit.
      // Credit it in the simulated portfolio too, scaled by recovery time.
      const safety=sat((x.us.core+x.us.answers)/(x.them.breach+x.them.tempo+1))
      const ability=bridge(x,v)
      const risk=Math.max(0,...x.foe.map(k=>-(v.edge[k]||0)))
      move.coverage=(move.coverage||0)+surprise*ability*(.5+.5*safety)*(1-.6*risk)
    }
    move.score+=temp*surprise*(.6+Math.min(logGap,4)*.69)
    if(delta>bonus){best=move;bonus=delta}
  }
  refinePicks(g,s,x,moves,temp)
  moves.sort((a,b)=>b.score-a.score)
  if(best&&moves.indexOf(best)>=limit){
    const i=moves.indexOf(best)
    moves[i]=moves[limit-1]
    moves[limit-1]=best
  }
}
