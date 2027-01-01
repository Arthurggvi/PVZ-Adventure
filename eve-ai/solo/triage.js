import {BASE,CARDS as C,TICK_RATE as H} from '../shared/cards.js'
import {front,price} from '../shared/tarot.js'
import {deathHP,promotedAwake} from '../shared/promotions.js'
import {life,pace,intercept,leaps,crush} from './board.js'
import {spotError} from './placement.js'

const seedling=k=>k==='sunshroom'||k==='puff'
const cycle=C[BASE.p].cd

// Death pays only when the opponent defeats the blocker. Prefer an
// imminent bite over an empty square or a target already under lethal fire.
function offer(g,r,v,k){
  if(v.air||leaps(v)||v.burrow||v.laneShift?.until>g.tick)return
  const {x:from,wait}=intercept(g,v),speed=pace(g,v)
  const x=Math.min(front(g,'p',r.y,k)-1,Math.floor(from+.26))
  if(!speed||x<0||spotError(g,'p',k,x,r.y))return
  if(r.p.some(u=>u.x>x&&u.x<=from+.26&&!C[u.key].trap))return
  const eta=wait+Math.max(0,from-x-.45)/speed
  // The cover time and refund are estimates, never an advance on the bill.
  const chew=crush(v)?0:C[k].hp/(v.lost&&v.key==='paper'?200:100)
  const payment=eta+chew
  if(payment>C[k].cd*1.5)return
  const left=life(g,v)-deathHP(v)-r.guard*payment
  if(left<5&&r.mobs.length===1)return
  const bonus=(r.open?1.4:.8)*(Math.min(r.guard*chew,110)+r.farms*22)+Math.min(24,r.danger*15)
  return {x,y:r.y,score:bonus-payment*18+Math.min(45,left*.14)}
}

// The forward sleeper is expendable. Give the first gun credit through
// contact at the gun's own square, beyond the temporary blocker.
function cover(g,r,c){
  const v=r.lead,d=C[c.id]
  if(!v||!r.farms||!d.line||d.mushroom||d.requires||!d.period||r.first<c.x+1||v.air&&!d.antiAir||
     !r.p.some(u=>u.asleep&&!u.waking&&seedling(u.key)&&u.x>c.x))return 0
  const active=Math.min(r.eta,(r.first-c.x-.46)/Math.max(.1,pace(g,v)))
  const shell=C[v.key].screen&&['corn','cabbage','melon','winter','pepperpult','sap','apple'].includes(c.id)?v.armor||0:0
  const demand=Math.max(1,life(g,v)-deathHP(v)-shell)
  return Math.min(1,active*d.damage*H/d.period/demand)
}

// Report a deliberate choice or removal so a landing response cannot
// redirect the offered sleeper or reintroduce a rejected one.
export function triage(g,o,list){
  if(g.p.tarot!=='death'||!list.length||list[0].cmd.kind!=='play'||o.age>cycle*10||
     g.sudden||o.threat<9||g.p.stat.broken>=2||g.p.deck.includes('coffee'))return
  const free=list.find(({cmd:c})=>c.kind==='play'&&seedling(c.id)&&!price(g,'p',c.id)&&!promotedAwake(c.id,g.p.levels[c.id]))
  let changed=false
  if(o.age<cycle&&!o.rows.some(r=>r.guns.length)){
    for(const a of list){
      if(a.cmd.kind!=='play')continue
      const gain=cover(g,o.rows[a.cmd.y],a.cmd)
      if(gain>0){a.score+=C[BASE.p].cost*4.2*gain;changed=true}
    }
    if(changed)list.sort((a,b)=>b.score-a.score)
  }
  if(!free)return changed
  const k=free.cmd.id
  let best
  for(const r of o.rows){
    if(r.cart<0||r.trap)continue
    for(const v of r.mobs){
      const b=offer(g,r,v,k)
      if(b&&(!best||b.score>best.score))best=b
    }
  }
  if(!best){
    for(let i=list.length-1;i>=0;i--){
      const c=list[i].cmd
      if(c.kind==='play'&&c.id===k)list.splice(i,1)
    }
    return true
  }
  // Reuse an existing candidate whenever it already covers the selected cell.
  const take=list.find(({cmd:c})=>c.kind==='play'&&c.id===k&&c.x===best.x&&c.y===best.y)||free
  take.cmd={...take.cmd,x:best.x,y:best.y}
  take.score=list[0].score+86
  list.sort((a,b)=>b.score-a.score)
  return true
}
