import {CARDS} from '../shared/cards.js'
import {priceError} from '../shared/battle.js'
import {price} from '../shared/tarot.js'
import {byId} from '../shared/field.js'
import {relocates, KNIGHT} from '../shared/chess.js'
import {spotError} from './placement.js'
import {critical} from './rollout.js'

// A relocation is validated again on arrival. Use a spare free plant on
// the announced square, or on an intervening square for a queen or bishop.
export function denyLanding(g,b,o,planned){
  const c=g.z.cast
  if(!c||!relocates(c.sign)||c.start>=g.tick||c.end<=g.tick||b.screenedMove===c.end||
     planned&&planned.kind!=='play')return planned
  const dx=c.x-Math.round(c.ax),dy=c.y-c.ay
  const steps=c.sign===KNIGHT?1:Math.max(Math.abs(dx),Math.abs(dy))
  for(let j=0;j<steps;j++){
    const x=c.x-j*Math.sign(dx),y=c.y-j*Math.sign(dy)
    if(planned&&planned.x===x&&planned.y===y){
      b.screenedMove=c.end
      return planned
    }
  }
  if(planned&&(CARDS[planned.id].cost||price(g,'p',planned.id)))return planned
  // A pending move can outlive its caster. Only commit a new plant while
  // the caster still displays the relocation on the public board.
  const u=byId(g,c.uid)
  if(!u||u.side!=='z'||u.commander||u.fling||!(u.travel>g.tick))return planned
  for(const id of g.p.deck){
    const d=CARDS[id]
    if(d.cost||d.quick||d.requires||d.enemy||price(g,'p',id)||priceError(g,'p',id))continue
    for(let j=0;j<steps;j++){
      const x=c.x-j*Math.sign(dx),y=c.y-j*Math.sign(dy)
      if(spotError(g,'p',id,x,y))continue
      // Keep a terminal search result, including an intentional wait.
      const urgent=critical(g,o)
      if(urgent.p||urgent.z)return planned
      b.screenedMove=c.end
      return {kind:'play',id,x,y}
    }
  }
  return planned
}
