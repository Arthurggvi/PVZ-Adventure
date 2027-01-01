// The teacher supplies priors on already legal alternatives. It cannot
// make a play, bypass a counter, or see either participant's private offer.
import {teacher} from './teacher.js'
import {others} from '../shared/cards.js'
import {RULE_VERSION} from '../shared/version.js'

function place(book,s,g,phase,options,scale,draft){
  if(teacher.rules!==RULE_VERSION)return
  const all=book[s],stage=book[s+phase]
  const ours=book[s+'+'+g[s].tarot],theirs=book[s+'-'+g[others(s)].tarot]
  for(const a of options){
    let k
    if(draft)k=a.id
    else{
      const c=a.cmd
      if(c.kind!=='play')continue // preserve forced checks, repairs and skill windows
      k=c.id
    }
    const residual=(all?.[k]||0)+(stage?.[k]||0)+(ours?.[k]||0)+(theirs?.[k]||0)
    if(residual)a.score+=scale*Math.max(-39,Math.min(39,residual))
  }
  options.sort((a,b)=>b.score-a.score)
}
export function guideDraft(g,s,options,depth,own){
  if(own&&depth>3)return
  const a=g[s],ban=g.draftAction==='ban'
  const stage=ban?'b'+Number(g[others(s)].bans.length>=2):
    'p'+Number(a.deck.length-1+(a.reserve?.length||0)>=(a.tarot==='world'?6:3))
  // Leaf rollouts do not get a full search. Let the compressed policy
  // do more there, less at the root where we actually evaluate each edge.
  place(teacher.bp,s,g,stage,options,own?.38:.66,true)
}
export function guideRollout(g,s,list,urgent,opposing){
  if(list.length<2)return
  const t=g.tick-g.start
  place(teacher.play,s,g,urgent?'c':t<700?'e':t<1500?'m':'l',list,urgent?.19:opposing?.53:.44,false)
}
