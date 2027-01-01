// A grouped ranker estimates relative strength among complete possible
// endings of this draft. Never give a previous deal's absolute score.
import {slots} from '../shared/cards.js'
import {RULE_VERSION} from '../shared/version.js'
import {predictMove} from './turn-order.js'
import {hands} from './line-model.js'
import {channels,vector} from './line-features.js'

export function rankHands(g,b){
  if(!hands.p.gain||b.side!=='p'||b.plan?.train||g.spar?.bot===b.side||
    hands.rules!==RULE_VERSION||channels.length!==hands.width||
    hands.kind==='nonSun'&&g.p.tarot==='sun')return 0
  if(g.p.deck.length!==slots(g,'p')||g.z.deck.length!==slots(g,'z'))return 0
  const score=predictMove('p',vector(g.p,g.z),hands)
  return hands.p.gain*Math.max(-1,Math.min(1,score/hands.p.scale))
}
