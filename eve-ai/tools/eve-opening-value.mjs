// A fully sampled, legal BP leaf is valued in the exact opening battle.
// Never pass the arbiter's seed or unrevealed reserve to this constructor.
import {createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {slots} from '../shared/cards.js'
import {visiblePosition} from '../solo/public-view.js'
export function openingBoard(a){
  const g=createMatch('public',{tarot:false})
  g.start=g.tick=600
  g.phase='battle'
  for(const s of ['p','z']){
    g[s].tarot=a[s].tarot
    g[s].deck=a[s].deck.slice()
    if(g[s].deck.length!==slots(g,s))return null
  }
  setupField(g)
  return visiblePosition(g)
}
