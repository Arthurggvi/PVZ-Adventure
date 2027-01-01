// Draft comparisons have full-game labels, but apply only to the final
// three open slots. Support comes from out-of-fold predictions per side.
import {RULE_VERSION} from '../shared/version.js'
import {predictMove} from './turn-order.js'
import {draftRanker} from './pick-model.js'
import {pickVector} from './pick-features.js'
import {clamp} from './random.js'

export function refinePicks(g,s,x,moves,temp){
  const h=draftRanker[s]
  if(draftRanker.rules!==RULE_VERSION||!h.support||x.ban||x.space<1||x.space>3||moves.length<2)return
  const max=Math.max(...moves.map(m=>m.score))
  const near=moves.filter(m=>m.score>=max-4*temp)
  if(near.length<2)return
  const values=near.map(m=>predictMove(s,pickVector(g,s,x,m.id),draftRanker)/h.scale)
  const mean=values.reduce((a,b)=>a+b,0)/near.length
  const limit=temp*Math.min(.5,h.support/1000)
  for(let i=0;i<near.length;i++)near[i].score+=clamp(values[i]-mean,-1,1)*limit
}
