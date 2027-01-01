// Macro actions instead of enumerating every board cell over half a minute.
// Inspired by Puppet Search. Each script controls which real moves are valued,
// never the clock or outcome. Replan against alternative replies on a copy.
import {act,advance} from '../shared/match.js'
import {others,CARDS as C} from '../shared/cards.js'
import {price} from '../shared/tarot.js'
import {samplePosition,perception} from './perception.js'
import {options} from './options.js'
import {inspect} from './board.js'
import {arrange} from './director.js'
import {evaluate} from './rollout.js'
import {modelFor} from './scouting.js'
import {deckValue} from './value.js'

function* look(g,b){
  const s=b.side,opp=others(s),opening=g.phase==='ready'
  const from=Math.max(g.start,g.tick)
  const states=[]
  const deck=deckValue(g.p,g.z)
  const us=modelFor(s,g[s].deck),them=modelFor(opp,g[opp].deck)
  const siege=s==='p'&&us.start>0&&us.damage>=35&&them.breach<3
  const style=g.spar?.bot===s?g.spar.style:null
  const prior={normal:9,press:style==='rush'?156:0,build:style==='guard'?156:0,siege:siege?Math.min(32,us.damage/2):0}
  if(b.script)prior[b.script]+=8
  const scores={}
  const seed=27101+from*111
  const snapshot=samplePosition(g,s,seed)
  const make=(side,script,foe)=>({level:3,side,script,preview:!foe,habit:foe?structuredTally(b.habit):{},book:foe?b.book:null})
  for(const enemyMode of ['normal','press']){
    for(const mode of (siege&&style!=='rush'?['normal','siege','build']:['normal','press','build'])){
      const view=JSON.parse(snapshot)
      if(opening)advance(view,view.start-view.tick)
      // Common sampled futures, independent of the private match generator.
      // Only the opening is a fresh sky interval. A later search starts
      // with a sampled residual; never overwrite an imminent public payout.
      if(opening)view.skyCS=from*5+(enemyMode==='press'?772:648)
      view.rng^=enemyMode==='press'?1277:57
      const ours=make(s,mode,false),them=make(opp,enemyMode,true)
      states.push({view,mode,enemyMode,actors:enemyMode==='press'?[them,ours]:[ours,them]})
    }
  }
  // One branch advances by at most 3 s per yield. Server replays and mobile
  // clients always consume the same number of chunks per logic step.
  const pulses=opening?32:g.units.length>19?8:g.units.length>13?14:21
  for(let i=0;i<pulses;i+=3){
    for(const {view,actors} of states){
      for(let n=i;n<Math.min(i+3,pulses)&&view.phase==='battle';n++){
        for(const a of actors){
          const r=a.side
          if(!view[r].cast&&!view[r].strike&&view[r].ability>view.tick&&
             !view[r].deck.some(k=>view[r].cd[k]<=view.tick&&price(view,r,k)<=view[r].money))continue
          const field=inspect(view)
          const list=options(view,r,field,a,true)
          if(!list.length)continue
          arrange(view,r,field,a,list,r===opp)
          if(list[0])act(view,r,list[0].cmd)
        }
        advance(view,16)
      }
      yield
    }
  }
  for(const {view,mode,enemyMode} of states){
    const v=evaluate(view,s,deck,from)
    const group=scores[mode]??={}
    group[enemyMode]=v
  }
  const hist=b.habit?.tally?.[opp+'.type']||{}
  const n=Object.values(hist).reduce((x,y)=>x+y,0)
  const expect=Math.min(.82,.22+them.tempo*.13)
  const chance=Math.min(.85,((hist.tempo||0)+expect*6)/(n+6)+.16*(g[opp].tarot==='sun'))
  let best=-Infinity,choice='normal'
  for(const [id,{normal,press}] of Object.entries(scores)){
    const score=.72*((1-chance)*normal+chance*press)+.28*Math.min(normal,press)+prior[id]
    if(score>best){choice=id;best=score}
  }
  return choice
}
function structuredTally(h){
  return h?JSON.parse(JSON.stringify(h)):{}
}
// Re-plan on public objective changes and new purchasing windows. Never
// lock a choice for the rest of a long game, or start a new tree per tick.
function fingerprint(g){
  return [g.p.stat.broken,g.carts.join(''),g.p.deck.join('.'),g.z.deck.join('.'),
    Math.floor(g.p.money/150),Math.floor(g.z.money/150),g.sudden?1:0].join('/')
}
export function planTick(g,b){
  if(g.phase!=='ready'&&g.phase!=='battle')return
  if(!b.planner&&(!b.began||g.tick>=b.nextReview)){
    const key=fingerprint(g)
    const due=!b.began||g.tick>=b.reconsider||g.tick>=b.minPlanAt&&key!==b.lastPlan
    b.nextReview=g.tick+10
    if(due){
      const view=perception(g,b.side)
      const complexity=view.units.length+view.shots.length*.5
      const from=Math.max(g.tick,g.start),late=g.sudden||complexity>19
      b.minPlanAt=from+(late?320:150)
      b.reconsider=from+(late?680:complexity>13?470:310)
      b.began=true
      b.lastPlan=key
      // On a saturated board keep the tactical solver active. A long macro
      // projection will be stale by the next opportunity to spend.
      if(complexity<=30&&!(g.sudden&&complexity>21))b.planner=look(view,b)
      else b.script='normal'
    }
  }
  if(!b.planner)return
  const next=b.planner.next()
  if(next.done){
    b.script=next.value
    b.planner=null
    b.visits+=6
  }
}
