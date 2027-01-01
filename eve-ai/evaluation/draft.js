// Forecast legal completions of the public draft. No match RNG, personal
// data, pick timers or access to the actual future hands. The player and
// observer value completed hands at the same opening as the battlefield.
import {act,createMatch,advance} from '../shared/match.js'
import {slots} from '../shared/cards.js'
import {banCount,banRound} from '../shared/draft.js'
import {opening} from '../solo/opening.js'
import {guideDraft} from '../solo/mentor.js'
import {stream} from '../solo/random.js'
import {visiblePosition} from '../solo/public-view.js'
import {draftView} from './draft-view.js'
import {logistic} from './calibration.js'

export const DRAFT_SAMPLES=24
const sides=['p','z']
function draw(g,s,i){
  const seat=g[s],ban=g.draftAction==='ban',foe=g[s==='p'?'z':'p']
  const n=ban?foe.bans.length:seat.deck.length+seat.reserve.length
  // Common random numbers: adding a ban should not reshuffle every
  // subsequent comparison. Vary decisiveness and response depth.
  const roll=stream('bp/'+i+'/'+s+'/'+g.draftAction+'/'+n)
  const style=i%6,level=style===0?1:style<3?2:3
  const list=opening(g,s,level,roll,null,style>=4?5:3,null,level===3?6:9)
  if(!list.length)throw Error('no legal continuation')
  if(level===3)guideDraft(g,s,list,3,false)
  const temperature=(ban?26:21)*(style===5?.46:style===0?1.65:1)
  let mass=0
  for(const a of list)mass+=a.w=Math.exp((a.score-list[0].score)/temperature)
  let t=roll()*mass
  for(const a of list)if((t-=a.w)<0)return a.id
  return list[0].id
}
export function complete(v,i){
  const g=createMatch('public',{tarot:false,legacyDraft:v.handSize===6})
  g.tick=520
  g.handSize=v.handSize
  g.bansPerRound=v.bansPerRound
  if(v.spar)g.spar={...v.spar}
  for(const s of sides){
    g[s].deck=v[s].deck.slice()
    g[s].bans=v[s].bans.slice()
    g[s].tarot=v[s].tarot
  }
  if(v.phase==='tarot'){
    g.turn=banCount(g,'p',1)?'z':'p'
    g.draftAction='ban'
  }else{
    g.turn=v.turn
    g.draftAction=v.draftAction
  }
  const limit=slots(g,'p')+slots(g,'z')+banCount(g,'p')+banCount(g,'z')
  for(let j=0;j<limit&&g.phase==='draft';j++){
    const s=g.turn||(g.p.tarot==='world'&&g.p.reserve.length<3?'p':'z')
    const id=draw(g,s,i),kind=g.draftAction==='ban'?'ban':'pick'
    const error=act(g,s,{kind,id})
    if(error)throw Error('illegal continuation '+error)
  }
  if(g.phase!=='ready')throw Error('incomplete draft')
  advance(g,g.start-g.tick)
  return visiblePosition(g)
}

// Get observable phase and fraction of remaining decisions. A hidden World
// reservation does not consume a decision here until its cards are shown.
export function draftStage(v){
  if(v.phase==='tarot')return v.p.tarot&&v.z.tarot?'reveal':'sealed'
  if(v.phase==='ready')return 'locked'
  if(v.draftAction==='world')return 'world'
  return v.draftAction+banRound(v)
}
export function draftTree(input,value,count=DRAFT_SAMPLES){
  const v=draftView(input),stage=draftStage(v)
  if(stage==='sealed')return {stage,progress:0,leaves:[]}
  if(stage==='locked')throw Error('use the actual opening for a locked draft')
  const total=slots(v,'p')+slots(v,'z')+banCount(v,'p')+banCount(v,'z')-2
  const progress=(v.p.deck.length+v.z.deck.length+v.p.bans.length+v.z.bans.length-2)/total
  const leaves=[]
  for(let i=0;i<count;i++)leaves.push(value(complete(v,i)))
  return {stage,progress,leaves}
}
const logit=p=>Math.log(p/(1-p))
export function draftSignals(tree,score){
  if(!tree.leaves.length)return {x:[],raw:0,spread:0}
  const p=tree.leaves.map(q=>logistic(score.leaf(q,0)))
  const mean=p.reduce((a,b)=>a+b,0)/p.length
  const spread=Math.sqrt(p.reduce((a,b)=>a+(mean-b)**2,0)/p.length)
  const raw=logit(Math.max(.01,Math.min(.99,mean)))
  const early=1-tree.progress,late=tree.progress
  return {x:[early,late,raw*early,raw*late],raw,spread}
}
export function draftEstimate(signal,cal){
  if(!signal.x.length)return cal?.base??.5
  const d=cal?.correction
  return logistic(signal.raw+(d?d.reduce((n,w,i)=>n+w*signal.x[i],0):0))
}
export function draftRating(input,score,cal){
  const tree=draftTree(input,score)
  const signals=draftSignals(tree,score)
  const p=Math.min(99,Math.max(1,Math.round(100*draftEstimate(signals,cal))))
  if(!Number.isFinite(p))throw Error('invalid draft chance')
  return {p,z:100-p,stage:tree.stage,samples:tree.leaves.length}
}
