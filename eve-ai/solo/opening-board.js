// A BP simulation owns a sampled hand. Build its opening from public
// commitments and normal initial cooldowns, never from the match seed.
import {createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {HAND_SIZE,slots} from '../shared/cards.js'
import {visiblePosition} from './public-view.js'

export function openingBoard(a){
  const handSize=a.handSize??HAND_SIZE
  const g=createMatch('public',{tarot:false,legacyDraft:handSize===6})
  g.start=g.tick=600
  g.phase='battle'
  if(a.spar)g.spar={...a.spar}
  for(const s of ['p','z']){
    g[s].tarot=a[s].tarot
    if(a[s].deck.length!==slots(g,s))return null
    g[s].deck=a[s].deck.slice()
  }
  setupField(g)
  return visiblePosition(g)
}

// Final position of a legal rollout. Repeated leaves in the same decision
// retain order (Strength picks the lead) and share one evaluation.
export function openingTrust(fit,score,root){
  const w=fit?.[root]
  if(!w||!fit.share)return null
  const seen=new Map()
  return function value(g,prior){
    const key=g.p.deck.join('/')+'|'+g.z.deck.join('/')
    if(!seen.has(key)){
      const v=openingBoard(g)
      if(!v)return prior
      seen.set(key,score.leaf(score(v),0))
    }
    // Both values use the same scale as the hand-quality prior so that
    // PUCT exploration and the counter-coverage bonus retain their units.
    const z=prior*w[0]+seen.get(key)*w[1]+w[2]
    return prior+(z-prior)*fit.share
  }
}
