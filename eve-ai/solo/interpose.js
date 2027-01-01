// A cast is public during its wind-up. Compare a paid screen with a ward or
// evacuation, including cases in which our own piece is already committed.
import {CARDS as C,TICK_RATE as HZ,COLS,others} from '../shared/cards.js'
import {available,starsFor,skillArea,power,bishopHits,knightRing,canBind,relocates,TALENTS,ROOK,BISHOP,KNIGHT,KING} from '../shared/chess.js'
import {price} from '../shared/tarot.js'
import {priceError} from '../shared/battle.js'
import {spotError} from './placement.js'
import {stock} from './features.js'

import {pace} from './board.js'

// Project visible motion only. A committed relocation lands before the
// next judgement if its wind-up is shorter. Recheck in the real simulator.
export function impactCell(g,u,at){
  const c=g[u.side].cast
  const moved=c?.uid===u.uid&&relocates(c.sign)&&c.end<=at
  const x=moved?c.x:u.x,y=moved?c.y:u.y
  const start=Math.max(g.tick,u.stun||0,u.travel||0,u.hold||0,moved?c.end:0)
  const dt=u.side==='z'&&!u.chew?Math.max(0,at-start)/HZ:0
  const px=x-(dt?pace(g,u)*dt:0)
  return {x:Math.max(0,Math.min(COLS-1,Math.round(px))),y}
}
export function castHits(c,px,py){
  if(!c)return false
  const x=Math.max(0,Math.min(COLS-1,Math.round(px)))
  return c.sign===KNIGHT?knightRing(c.x,c.y,x,py):
    c.sign===BISHOP&&bishopHits(Math.round(c.ax),c.ay,c.x,c.y,x,py)
}
export function incomingHold(g,c,u){
  if(!c||c.end<=g.tick||!canBind(g,u,c.end))return false
  const p=impactCell(g,u,c.end)
  return castHits(c,p.x,p.y)
}

// Ordinary damage shields do not block pure crowd control. Only a
// promoted, immune Pumpkin can pre-empt the bishop's restraint.
const immuneShell=(g,c)=>c.sign===ROOK||g.p.levels?.pumpkin>=3
// Do not burn the only cleanse into a visible restraint. King resolves
// before Bishop on a tie, so even a simultaneous ward is one tick early.
// Keep lifesaving swaps, incoming Rook screens and lethal races available.
export function cleanseWindow(g,s,o,list){
  if(!list.length||!available(g,s,KING))return
  const mine=s==='p'?o.plants:o.horde,foe=others(s),other=g[foe],t=g.tick
  const cast=other.cast,wind=TALENTS[KING].wind
  const incoming=(cast?.sign===BISHOP||cast?.sign===KNIGHT)&&cast.end>t
  const fresh=other.tarot==='star'&&available(g,foe,BISHOP)&&t-other.ability<4*HZ
  const remedy=other.holdMarks?.end>t
  if(!incoming&&!fresh&&!remedy)return
  const danger=s==='p'?o.threat<6:g.p.stat.broken>=2&&o.finish<6
  const hit=incoming?mine.filter(u=>incomingHold(g,cast,u)):[]
  const bound=remedy?mine.filter(u=>u.stun>t+wind+8):[]
  for(const a of list){
    const c=a.cmd
    if(c.kind!=='skill'||c.sign!==KING||c.partner)continue
    const center=mine.find(v=>v.uid===c.uid)
    if(!center)continue
    const range=v=>!v.echo&&v.hp>0&&skillArea(KING,center.x,center.y,v.x,v.y)
    let value=0
    for(const v of bound)if(range(v))value+=stock(g,v)*Math.min(1,(v.stun-t-wind)/(6*HZ))
    if(incoming&&cast.end<t+wind)for(const v of hit)if(range(v))value+=stock(g,v)
    if(value>0)a.score+=Math.min(414,1.8*value)
    else if(!danger&&(fresh||hit.length&&cast.end>=t+wind)&&!bound.length)a.score=0
  }
}
const clampWard=(hp,tier)=>Math.min(1,power(KING,tier)/Math.max(hp,1))
const blocks=k=>C[k].wall||k==='puff'||k==='sunshroom'
export function canScreen(g,s){
  if(s!=='p')return false
  const c=g.z.cast
  if(!c||c.end<=g.tick||c.sign!==ROOK&&c.sign!==BISHOP)return false
  return g.p.deck.some(k=>(k==='pumpkin'&&immuneShell(g,c)||c.sign===ROOK&&blocks(k))&&!priceError(g,'p',k))
}
export function screens(g,targets){
  const c=g.z.cast,cmds=[]
  for(const id of g.p.deck){
    if(id!=='pumpkin'&&(c.sign!==ROOK||!blocks(id))||priceError(g,'p',id))continue
    if(id==='pumpkin'){
      if(!immuneShell(g,c))continue
      const q=targets.filter(u=>u.hp>0&&!u.shell&&!u.echo&&!spotError(g,'p',id,u.x,u.y))
      q.sort((a,b)=>stock(g,b)-stock(g,a))
      for(const u of q.slice(0,2))cmds.push({kind:'play',id,x:u.x,y:u.y})
      continue
    }
    // The first legal square in front of the most valuable casualty can
    // intercept the shot and still defend the row after the impact.
    const lane=targets.filter(u=>u.y===c.y&&u.x<=c.x+.34)
    if(!lane.length)continue
    const x0=Math.min(...lane.map(u=>u.x))
    for(let x=Math.min(COLS-1,Math.floor(c.x+.34));x>x0;x--){
      if(spotError(g,'p',id,x,c.y))continue
      cmds.push({kind:'play',id,x,y:c.y})
      break
    }
  }
  return cmds.sort((a,b)=>Math.min(C[b.id].hp,1500)-Math.min(C[a.id].hp,1500)||price(g,'p',a.id)-price(g,'p',b.id))
}

// Anticipate the public refresh, never the concealed face. At most a short
// reserve before a multi-cast. Release it once both attacks are accounted for.
export function preserve(g,o,list,sheet){
  if(g.z.tarot!=='star'||g.sudden||!list.length||o.threat<9||g.p.stat.broken>=2&&o.finish<8)return
  const now=g.tick,enemy=starsFor(g,'z'),until=(enemy.next-now)/HZ
  const danger=g.z.cast?.sign===ROOK||g.z.cast?.sign===BISHOP
  const future=until>=0&&until<=5
  const rook=future||g.z.cast?.sign===ROOK||available(g,'z',ROOK)
  if(!rook&&!danger)return
  if(!future&&!danger&&now-g.z.ability>HZ*5)return
  const guard=available(g,'p',KING)
  const brace=g.p.deck.filter(k=>C[k].wall&&g.p.cd[k]<=now+HZ*Math.max(0,future?until:0))
  const ready=brace.length?Math.min(...brace.map(k=>price(g,'p',k))):0
  const bank=future?sheet.at(until).mean:g.p.money
  for(const a of list){
    const c=a.cmd
    if(c.kind==='skill'&&c.sign===KING&&!c.partner&&guard){
      const u=o.plants.find(v=>v.uid===c.uid)
      if(!u)continue
      let cover=0
      for(const v of o.plants){
        if(v.echo||v.asleep||!skillArea(KING,u.x,u.y,v.x,v.y)||v.shieldEnd>now+4*HZ)continue
        const value=stock(g,v)
        if(v.stun>now)cover+=value*1.3
        else if(rook&&g.z.cast?.sign!==BISHOP)cover+=value*clampWard(v.hp,starsFor(g,'p').tier)
      }
      if(cover>=115)a.score+=Math.min(430,cover*1.23)
      continue
    }
    if(c.kind!=='play'||a.score>315)continue
    const k=c.id,d=C[k],r=o.rows[c.y]
    if(r.open&&r.lead&&r.eta<19||r.flag&&r.fire&&r.finish<9||d.quick||d.requires)continue
    const cost=price(g,'p',k)
    if(ready&&cost&&bank-cost<ready&&rook&&!r.lead&&bank>=ready)a.score*=.13
    // Move to a different lane, or defer, only for *visible* impact tiles.
    // A blanket "hold all 100+ plays" before the deal lost the first burst.
    if(!danger||!cost||d.wall||!d.line&&!d.producer)continue
    const cast=g.z.cast
    if(cast.sign===BISHOP&&castHits(cast,c.x,c.y))a.score=0
    if(cast.sign===ROOK&&cast.y===c.y&&cast.x>=c.x-.34){
      let damage=power(ROOK,cast.tier)
      for(const v of r.p)if(v.x>c.x&&v.x<=cast.x+.34)
        damage-=v.hp+(v.shell||0)+(v.guardHp||0)+(v.iceShell||0)+(v.shieldEnd>cast.end?v.shield:0)
      if(damage>=d.hp)a.score=0
    }
  }
}
