// Late conversion. A shovel is a real input. Do not create a free cell
// until a second, paid order fits in a public rehearsal of that exact square.
import {BASE,CARDS as C,START_FUNDS,GOAL,TICK_RATE as H} from '../shared/cards.js'
import {act} from '../shared/match.js'
import {priceError} from '../shared/battle.js'
import {price,front} from '../shared/tarot.js'
import {promotedAwake} from '../shared/promotions.js'
import {spotError} from './placement.js'
import {filesFor,profile} from './output.js'

const beat=C[BASE.p].cd
// A cheap test includes the old plant's shell, upgraded bases, sleeping
// mushrooms, the economy that would be permanently lost, and cart coverage.
function canGiveUp(g,o,r,u,k){
  if(!u||u.hp<=0||u.echo||u.travel>g.tick||u.shell||u.iceShell||u.waking||u.x>=front(g,'p',r.y,k))return false
  const d=C[u.key]
  if(d.quick&&!u.asleep||d.wall||u.ladder||u.x>=r.first-1)return false
  if(u.asleep)return !g.p.deck.includes('coffee')
  if(d.producer){
    // A boosted producer cannot be replaced in overtime. Spend a surplus,
    // keep enough production for another wave even if this shot is stopped.
    if(o.farms<=(u.key==='twin'?3:2))return false
    if(g.p.deck.some(i=>C[i].requires===u.key&&!priceError(g,'p',i))&&!g.sudden)return false
    return true
  }
  return false
}
function gun(g,k){
 const d=C[k],level=g.p.levels[k]||0
 if(d.requires||d.producer||d.quick||!d.line||d.mushroom&&!promotedAwake(k,level)||priceError(g,'p',k))return null
 const q=profile(k,level)
 return q?.uncovered?{rate:q.uncovered/filesFor(k,level),delay:q.delay}:null
}
export function rearrange(g,b,o,actions){
 const team=g.p,now=g.tick,job=b.replant
 if(job){
   delete b.replant
   const c=job.cmd
   if(now<=job.until&&g.targets[c.y]>0&&o.threat>1&&gun(g,c.id)&&!spotError(g,'p',c.id,c.x,c.y))return c
 }
 if(!g.sudden&&team.stat.broken!==GOAL-1||o.threat<beat*.55||o.finish<1.5||
    team.money<START_FUNDS*2||now<b.cleanAfter||actions.some(m=>m.cmd.kind==='skill'))return
 let best=null,score=0
 for(const r of o.rows){
   if(!r.flag||r.toss||r.finish<beat*.6||!g.sudden&&(r.mobs.length||r.solid))continue
   if(r.mobs.length&&r.eta<beat&&!r.cart)continue
   for(const k of team.deck){
     const stats=gun(g,k)
     if(!stats)continue
     const cost=price(g,'p',k)
     if(team.money-cost<START_FUNDS*(g.sudden?2:1))continue
     const columns=front(g,'p',r.y,k)
     let free=false
     for(let x=0;x<columns&&!free;x++)free=!r.cells[x]&&!spotError(g,'p',k,x,r.y)
     if(free)continue
     // Compare the time to break a live flag, including reaction delay.
     const wind=stats.delay+.4
     const stack=r.flag+r.load
     const rate=r.load?profile(k,team.levels[k]||0).focus:stats.rate
     const arrival=wind+Math.max(0,stack-r.fire*wind)/(r.fire+rate)
     const before=r.fire?stack/r.fire:Infinity
     if(!rate||arrival>=before*.87)continue
     for(const u of r.p){
       if(!canGiveUp(g,o,r,u,k))continue
       const value=(1-arrival/before)*(1+beat/arrival)+.45*Number(!!u.asleep)-.03*cost/START_FUNDS-.014*u.x
       if(value<=score)continue
       score=value;best={u,k}
     }
   }
 }
 if(!best)return
 const {u:{x,y,uid},k:id}=best,dig={kind:'dig',x,y},cmd={kind:'play',x,y,id}
 const proof=structuredClone(g)
 if(act(proof,'p',dig)||proof.units.some(v=>v.uid===uid&&v.hp>0)||act(proof,'p',cmd))return
 b.replant={cmd,until:now+H}
 b.cleanAfter=now+beat*H
 return dig
}
