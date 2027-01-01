// The fitter and search use the SAME pre-move view. No future bans, reserve
// of the opposing World player, or unselected tarot offers are feature inputs.
import {others,slots} from '../shared/cards.js'
import {banCount} from '../shared/draft.js'
export function draftKeys(g,actor){
  const ban=g.draftAction==='ban',target=ban?others(actor):actor
  const h=g[target],k=g[others(target)],own=h.tarot,opp=k.tarot
  const n=h.deck.length-1+(ban?0:(h.reserve?.length||0))
  const stage=ban?Number(h.bans.length>=banCount(g,target,1)):n===0?0:n<slots(g,target)-4?1:2
  const keys=['*','@'+stage,'+'+own,'-'+opp,'~'+own+'/'+opp]
  // Couple repeated choices to the cards that are actually visible.
  for(let i=1;i<h.deck.length;i++)keys.push('='+h.deck[i])
  for(let i=1;i<k.deck.length;i++)keys.push('!'+k.deck[i])
  if(!ban)for(const id of h.reserve||[])keys.push('='+id)
  for(const id of h.bans)keys.push('/'+id)
  return keys
}
export const policyChannel=(actor,ban)=>actor+(ban?'b':'p')
