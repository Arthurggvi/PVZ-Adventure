import {CARDS as C,slots,TICK_RATE as H,GOAL,FRONT} from '../shared/cards.js'
import {RULE_VERSION} from '../shared/version.js'
import {front,price} from '../shared/tarot.js'
import {priceError} from '../shared/battle.js'
import {scout} from './scouting.js'
import {funds} from './finance.js'
import {spotError} from './placement.js'
import {fire,life} from './board.js'

// shared/field.js mitigates up to 50 per ordinary hit while the paper survives.
// Recheck the threshold and the timing assumptions whenever the rules change.
const key='neonpaper',barrier=50
function fit(g){
  // Keep cash free for interventions when the tarot offers neither credit nor rebates.
  if(g.z.tarot!=='sun'&&g.z.tarot!=='death')return 0
  if(g.p.tarot!=='sun'||g.spar&&g.spar.style!=='auto'||RULE_VERSION!=='0decdf7c3c0704d3')return 0
  let dps=0,shooters=0
  for(const k of g.p.deck){
    const d=C[k]
    if(d.economy||d.producer)continue
    if(!d.damage||d.damage>barrier||d.quick||d.trap)return 0
    if(d.line){shooters++;dps+=d.damage*H/d.period}
  }
  if(shooters<2)return 0
  const travel=FRONT/C[key].speed
  return Math.min(1,dps*travel/C[key].hp)
}

// The last public pick can expose a predominantly low-damage hand.
// Adjust one prior before truncation and let the ordinary search decide.
export function paperDraft(g,moves){
  if(g.draftAction!=='pick'||g.z.deck.length!==slots(g,'z')-1)return
  const q=moves.find(m=>m.id===key)
  if(!q)return
  const rate=fit(g)
  if(!rate)return
  q.score+=rate*(Math.max(0,moves[0].score-q.score)+C[key].cost/(GOAL+1))
  moves.sort((a,b)=>b.score-a.score)
}

// Recheck the final hand. An opposing last-pick counter cancels this plan.
export function paperTurn(g,o,cmd){
  if(cmd?.kind==='play'&&g.z.tarot==='death'&&g.p.deck.includes('squash'))return afterSquash(g,o,cmd)
  if(cmd?.kind!=='play'||g.sudden||!g.z.deck.includes(key)||!fit(g)||cmd.id===key)return cmd
  const c=C[cmd.id],fee=price(g,'z',cmd.id)
  if(!fee||c.economy&&o.graves<GOAL+2)return cmd
  const lane=o.rows[cmd.y],risky=lane?.flag&&lane.finish<5
  if(g.p.stat.broken>=GOAL-1&&risky)return cmd
  const urgent=o.rows.some(r=>r.flag&&r.fire&&(r.finish<4||r.open&&r.finish<7))
  const need=price(g,'z',key)
  if(!priceError(g,'z',key)){
    // Protect an exposed target or push a lane whose mower has already run.
    let best=0,where=null
    for(const r of o.rows){
      if(r.cart<0||r.mobs.some(u=>u.key===key&&u.armor>0))continue
      if(!r.open&&(!r.flag||r.fire<=0||r.finish<1.5))continue
      const x=front(g,'z',r.y,key)
      if(spotError(g,'z',key,x,r.y))continue
      const def=r.flag?r.fire/(1+r.load/C.grave.hp):0
      const value=def+(r.open?C.grave.cost/(1+r.p.length):0)
      if(value>best){best=value;where={kind:'play',id:key,x,y:r.y}}
    }
    if(where&&best>=C.pea.damage/2&&(c.enemy||c.hp<C.grave.hp||!risky&&o.finish>=4))return where
    return cmd
  }
  if(g.z.stat.byCard[key]||urgent||risky)return cmd
  const grace=C.pea.cd
  if((g.z.cd[key]-g.tick)/H>grace||o.age>C.bloom.initial+grace)return cmd
  if(g.z.money>=need||o.graves<GOAL)return cmd
  // Reconsider only the first purchase, using public income over one reload.
  if(funds(g,'z',grace).mean>=need&&(!c.economy||o.graves>GOAL+1)&&fee>C.basic.cost)return null
  return cmd
}

// In a Death opening, a paid Squash can leave time to reach one exposed gun.
// Recheck the visible cooldown and the actual file on each normal order.
function afterSquash(g,o,cmd){
  if(g.sudden||g.spar||g.p.tarot!=='sun'||RULE_VERSION!=='0decdf7c3c0704d3')return cmd
  if(!g.z.deck.includes(key)||!g.p.stat.byCard.squash||C[cmd.id].economy)return cmd
  const window=(g.p.cd.squash-g.tick)/H
  if(!(window>=C.pea.cd))return cmd
  let shooters=0
  for(const id of g.p.deck){
    const d=C[id]
    if(id==='squash'||d.economy||d.producer)continue
    if(!d.damage||d.damage>barrier||d.quick||d.trap)return cmd
    if(d.line)shooters++
  }
  const lane=o.rows[cmd.y]
  if(shooters<2||lane?.flag&&lane.finish<5||o.finish<4)return cmd
  const need=price(g,'z',key),fee=price(g,'z',cmd.id)
  if(cmd.id!==key&&fee<=C.basic.cost&&need>fee)return cmd
  const ready=!priceError(g,'z',key)
  if(!ready&&(g.z.money>=need||o.graves<GOAL||(g.z.cd[key]-g.tick)/H>C.pea.cd))return cmd
  let best=null,score=0
  for(const r of o.rows){
    if(r.cart<0||!r.flag||r.finish<1.5||!r.fire||r.p.some(v=>v.key==='squash'))continue
    if(r.mobs.some(v=>v.key===key&&v.armor>0))continue
    const x=front(g,'z',r.y,key)
    if(spotError(g,'z',key,x,r.y))continue
    let first
    for(const u of r.guns)if(u.y===r.y&&u.x<x&&(!first||u.x>first.x))first=u
    if(!first)continue
    const hp=r.p.reduce((n,u)=>n+(u.x>=first.x?life(g,u):0),0)
    // 30 ticks to emerge, .49 squares of bite reach and about 100 damage per second.
    const eta=30/H+Math.max(0,x-first.x-.49)/C[key].speed+hp/100
    if(eta>window)continue
    const value=r.fire/(1+r.load/C.grave.hp)+fire(g,first)*(window-eta)/window
    if(value>score){score=value;best={x,y:r.y,eta}}
  }
  if(!best)return cmd
  if(ready){
    if(cmd.id===key&&cmd.y===best.y)return cmd
    return {kind:'play',id:key,x:best.x,y:best.y}
  }
  const grace=Math.min(C.pea.cd,window-best.eta)
  if(grace<=0||g.z.cd[key]>g.tick+grace*H||o.rows[best.y].finish<grace+1.5)return cmd
  if(funds(g,'z',grace).mean>=need)return null
  return cmd
}

// At the last public pick, measure whether any of the committed attacks
// can get through the retained newspaper. Price an answer by setup, natural
// activation, return time and its observed result against this screen.
function answer(g,id){
 const unit=C[id],q=scout[id],foe=C[key]
 if(!q||unit.mushroom&&!g.p.deck.includes('coffee')||!(unit.trap||unit.quick))return 0
 const effect=q.edge?.[key]||0
 if(effect<.5)return 0
 const ready=q.first+(id==='mine'?15:0)
 const speed=Math.min(1,(foe.initial+C.pea.cd)/Math.max(1,ready))
 const cycle=Math.min(1,foe.cd/Math.max(1,q.period))
 const fit=Math.min(1,foe.cost/Math.max(1,q.setup))
 return effect*speed*cycle*fit
}
export function counterDraft(g,moves){
 if(g.draftAction!=='pick'||g.p.deck.length!==slots(g,'p')-1||!g.z.deck.includes(key)||!moves.length||
    g.spar?.bot==='p'&&g.spar.style!=='auto'||g.p.tarot==='tower'||RULE_VERSION!=='0decdf7c3c0704d3')return
 if(g.p.deck.some(k=>answer(g,k)||C[k].damage>barrier))return
 const capped=g.p.deck.filter(k=>C[k].damage>0&&C[k].damage<=barrier&&(!C[k].mushroom||g.p.deck.includes('coffee')))
 if(capped.length<2)return
 const prior=moves[0].score
 let changed=false
 for(const m of moves){
   const power=answer(g,m.id)
   if(!power)continue
   m.score+=Math.min(1,power*1.6)*(prior-m.score)+power*C[key].cost*.8
   changed=true
 }
 if(changed)moves.sort((a,b)=>b.score-a.score)
}
