// Terminal defence is a sequence of legal purchases. Give an incoming
// clear and a second block a chance to coexist. Never reserve a hypothetical
// future sky drop or a roll the player hasn't seen.
import {CARDS as C,TICK_RATE as HZ} from '../shared/cards.js'
import {price} from '../shared/tarot.js'
import {CS} from '../shared/drops.js'
import {rankStops} from './intercept.js'
import {spotError} from './placement.js'
import {playWindow} from './window.js'
import {options} from './options.js'
import {scout} from './scouting.js'
import {pace,intercept,leaps,crush} from './board.js'

function incoming(g,until){
  let total=g.p.money
  for(const d of g.drops)if(d.side==='p'&&!d.collecting&&d.fly<=(g.tick+until*HZ)*CS)total+=d.amount
  return total
}
const finalCell=(g,r)=>{
  const u=r.lead
  if(!u||r.wallAhead||r.trap&&!r.toss||r.cells[0]||r.contact>=.86||r.contact<-.18)return null
  if(!r.toss&&(crush(u)||u.air||u.hover||leaps(u)))return null
  const wait=r.toss?.arrive??intercept(g,u).wait
  const speed=r.toss?C.imp.speed:Math.max(.1,pace(g,u))
  return wait+Math.max(0,r.contact+.1)/speed
}
function wall(g,turn,r,by,available){
  let best
  for(const k of turn.ready){
    const d=C[k],due=(turn.earliest[k]-g.tick)/HZ
    if(!d.wall||due>by||turn.cash[k]>available||d.requires)continue
    if(spotError(g,'p',k,0,r.y))continue
    if(!best||d.hp>best.hp)best={id:k,hp:d.hp,cost:turn.cash[k],due}
  }
  return best
}
function protectedPlay(c,lanes){
  if(c.kind!=='play')return true
  const d=C[c.id],row=lanes.find(r=>r.y===c.y)
  if(scout[c.id].burst||d.trap)return true
  if(!row)return false
  return c.x<=row.contact+.26||d.antiAir&&row.lead?.air
}
export function defendDoor(g,o,b,list){
  rankStops(g,o,list)
  if(!list.length||!o.holes||o.threat>10)return
  const lanes=o.rows.filter(r=>r.open&&r.lead&&r.danger>.25&&r.eta<=10)
  if(!lanes.length)return
  const horizon=Math.min(7,o.threat),turn=playWindow(g,'p',horizon)
  let reserve=0,priority=false
  for(const r of lanes){
    const slack=finalCell(g,r)
    if(slack==null)continue
    const by=Math.min(horizon,Math.max(0,slack-.35))
    const shield=wall(g,turn,r,by,incoming(g,by))
    if(!shield)continue
    priority=true
    // A weak body would occupy the last legal square until after impact.
    // Give up that square only when the stronger wall can fit before contact.
    for(const a of list){
      const c=a.cmd
      if(c.kind!=='play'||c.y!==r.y||c.x!==0)continue
      const d=C[c.id]
      if(c.id===shield.id)a.score+=Math.min(200,shield.hp/20)
      else if(!d.quick&&!d.trap&&d.hp*2<shield.hp)a.score=-Infinity
    }
    reserve=Math.max(reserve,shield.cost)
  }
  const cash=incoming(g,Math.min(horizon,1.5))
  if(cash>g.p.money){
    const view={...g,p:{...g.p,money:cash}}
    // Score the almost funded, currently legal saves with the same generator
    // and geometry as real orders. No RNG or speculative opponent command.
    const reply=options(view,'p',o,b,true).find(a=>{
      const c=a.cmd,v=scout[c.id]
      return c.kind==='play'&&v&&(v.burst||v.trap||v.wall)&&turn.cash[c.id]>g.p.money&&
        lanes.some(r=>r.y===c.y)
    })
    if(reply){
      const k=reply.cmd.id
      let chain=turn.cash[k]
      if(scout[k].burst){
        for(const r of lanes){
          if(r.mass<=r.guard*r.eta||r.mobs.length<=1&&lanes.length===1)continue
          const block=wall(g,turn,r,Math.min(horizon,r.eta),cash)
          if(!block)continue
          const combo=turn.quote([k,block.id])
          if(combo&&combo.fee<=cash){chain=combo.fee;break}
        }
      }
      reserve=Math.max(reserve,chain)
    }
  }
  if(!reserve&&!priority)return
  for(let i=list.length-1;i>=0;i--){
    const {cmd:c,score}=list[i]
    if(!Number.isFinite(score)){
      list.splice(i,1)
      continue
    }
    if(protectedPlay(c,lanes))continue
    const fee=price(g,'p',c.id)
    if(!fee||cash-fee>=reserve)continue
    const r=o.rows[c.y]
    if(r.flag&&r.finish+1<o.threat)continue
    list.splice(i,1)
  }
  list.sort((a,b)=>b.score-a.score)
}
