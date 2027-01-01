// Diagnose repeated waves which are dying to area damage. Use the actual
// deployment queue, measured weapon coverage and the promoted hand.
import {CARDS as C,TICK_RATE as HZ,START_FUNDS,FRONT,ROWS,GOAL,BASE} from '../shared/cards.js'
import {RADIO} from '../shared/haze-stance.js'
import {priceError} from '../shared/battle.js'
import {available,PAWN,ROOK,BISHOP,KING,KNIGHT,bishopHits,knightRing} from '../shared/chess.js'
import {front,price} from '../shared/tarot.js'
import {roomLeft} from '../shared/field.js'
import {banners,planFor} from '../shared/waves.js'
import {seconds} from '../shared/promotion-book.js'
import {ruleOf} from '../shared/promotions.js'
import {spotError} from './placement.js'
import {scout,matchEdge} from './scouting.js'
import {funds} from './finance.js'
import {profile} from './output.js'
import {sum,clamp} from './random.js'

const wave=planFor('flag',FRONT).ranks.length
const force=C[BASE.z].cost
const stride=C.basic.speed
const sat=x=>clamp(x,0,1)
function spread(g,u,dy){
  if(!u.hp||u.asleep||dy>1||u.stun>g.tick+HZ||u.disarmUntil>g.tick+HZ)return 0
  const d=profile(u.key,u.level)
  if(!d?.focus)return 0
  const mass=Math.max(0,d.pack-d.focus)
  return dy?Math.max(d.flank,d.cross/(ROWS-1)):Math.max(d.overlap,mass/ROWS)
}
function file(g,o,r){
  const fire=sum(o.plants,u=>spread(g,u,Math.abs(u.y-r.y)))
  const exposed=r.open?2:r.cart===1?.4:-2
  const bodies=sat(r.cover/C.grave.hp)
  const advance=r.lead?sat((FRONT-r.first)/FRONT):0
  const cost=sat(r.shield/C.nut.hp)+(r.fire+fire)/(C.basic.hp*stride)
  return exposed+.6*advance+.3*bodies-cost
}
function cohortValue(g,o,key,level,extra){
  const prior=ruleOf({key,level:level-1})
  const delta=Math.max(0,(extra.block||0)-(prior?.block||0))
  const delay=seconds[level-1]
  const cost=price(g,'z',key)
  if(!delay||!cost||cost>g.z.money||g.z.cd[key]>g.tick+delay*HZ+HZ*wave)return 0
  // Value the actual wave and survivors. A hit reduced by 10 matters much
  // more against many small packets than against a single blast.
  let pressure=0,stopped=0,allies=scout[key].wave
  for(const r of o.rows){
    let local=0
    for(const u of r.p){
      if(u.asleep||u.hp<=0||u.stun>g.tick+HZ*delay)continue
      const f=profile(u.key,u.level)
      const hit=C[u.key].damage||f?.burst
      if(!hit||!f?.focus)continue
      local+=f.focus
      pressure+=f.focus
      stopped+=f.focus*sat(delta/hit)
    }
    if(r.mobs.length)allies+=sat(1-Math.max(local,r.fire)*delay/Math.max(1,r.mass))*r.mobs.length
  }
  const share=pressure?stopped/pressure:0
  const aura=r=>r?.bite_multiplier?(r.bite_multiplier-1)*r.bite_duration/r.interval:0
  const bite=Math.max(0,aura(extra)-aura(prior))
  const shield=extra.spawn_immunity?Math.min(1,extra.spawn_immunity*stride*(extra.spawn_speed||1)):0
  return force*Math.min(2*wave,allies)*sat(share+bite+shield)
}
function upgrade(g,o,list,blocked){
  if(!available(g,'z',PAWN))return
  // stars() has already considered every legal card, measured rank deltas
  // and the rank-specific training time. Add only the spillover to nearby allies.
  for(const a of list){
    if(a.cmd.kind!=='skill'||a.cmd.sign!==PAWN)continue
    const key=a.cmd.key,v=scout[key]
    if(!v)continue
    const level=(g.z.levels[key]||0)+1
    const extra=ruleOf({key,level})
    const influence=!!(extra?.block||extra?.spawn_immunity||extra?.bite_multiplier)
    const uses=g.z.stat.byCard[key]||0
    const repeat=sat(uses/Math.max(1,(g.tick-g.start)/(HZ*Math.max(1,v.period))))
    const share=influence?sat(v.wave/wave):0
    const allies=influence&&v.wave?cohortValue(g,o,key,level,extra):0
    a.score+=(blocked?1:.55)*repeat*(force*(share+v.impact*.5)+allies)
  }
}
// After the first overtime acceleration a surplus can pay for a second
// offensive rotation and a counter, with room for incoming reinforcements. A volley
// can happen with artillery as well as with a queued banner wave.
export function funded(g){
  if(!g.sudden||g.z.money<START_FUNDS||roomLeft(g)<=4*wave+ROWS)return false
  let reserve=0,cost=0,runners=0
  for(const k of g.z.deck){
    const v=scout[k]
    if(!v||v.farm)continue
    const n=price(g,'z',k)
    reserve=Math.max(n,reserve)
    if(v.mobile&&!C[k].edge&&!C[k].boss&&!v.direct){
      cost+=n
      runners++
    }
  }
  return runners>0&&g.z.money>=2*cost+Math.max(START_FUNDS,reserve)
}

// Once four full waves could fill the remaining capacity, let the engaged
// front make contact. The player's hand, pending banners, skills and the
// counterattack after a mower all need headroom. Preserve an open finish.
export function fullFront(g,o,list){
  if(!g.sudden||roomLeft(g)>4*wave+ROWS)return
  for(let i=list.length-1;i>=0;i--){
    const c=list[i].cmd
    if(c.kind!=='play'||C[c.id].enemy)continue
    const r=o.rows[c.y]
    if(!r||r.mobs.length>=wave||r.cart!==0&&r.mobs.length>=ROWS)list.splice(i,1)
  }
}
function controls(g,c,units){
  if(c.sign===KNIGHT)return units.some(u=>knightRing(c.x,c.y,u.x,u.y))
  if(c.sign!==BISHOP)return false
  const a=g.units.find(u=>u.uid===c.uid)
  return a&&units.some(u=>bishopHits(a.x,a.y,c.x,c.y,u.x,u.y))
}
export function siege(g,o,b,list){
  if(b.side!=='z'||b.level!==3)return
  if(pressureLane(g,o,b,list))return
  if(!o.horde.length)return
  const a=g.z,plays=a.stat.byCard
  const waves=(plays.flag||0)+(plays.hazeFlag||0)
  const surplus=funded(g)
  if(!waves&&!surplus||g.p.stat.broken>=2&&o.finish<12||o.threat<9)return
  if(!b.front||b.front.carts!==a.stat.broken){
    b.front={carts:a.stat.broken,t:g.tick,n:waves}
  }
  if(waves<2&&!surplus)return
  const repeated=waves-b.front.n,window=(g.tick-b.front.t)/HZ
  const moving=sum(o.rows,r=>r.mobs.length)
  const waiting=sum(g.jobs,a=>Number(a.kind==='march'))
  const crowded=moving+waiting>=3*wave
  const stalled=(surplus||repeated>=3&&window>=1/(stride*.5)||crowded&&waves>=3)&&
    !o.rows.some(r=>r.open&&r.lead&&r.first<2.4)
  if(!stalled&&!o.plants.some(u=>spread(g,u,0)>0))return
  upgrade(g,o,list,stalled)
  if(!stalled)return
  let y=b.front.y
  if(y==null||g.tick>=b.front.until||o.rows[y].cart<0){
    const scores=o.rows.map(r=>file(g,o,r))
    y=scores.indexOf(Math.max(...scores))
    if(o.rows[y].cart<0)return
    b.front.y=y
    b.front.until=g.tick+Math.round(HZ/stride)
  }
  const row=o.rows[y],reserve=crowded||roomLeft(g)<2*wave
  const immunity=k=>ruleOf({key:k,level:a.levels[k]})?.spawn_immunity&&row.lead&&row.first<FRONT
  for(const m of list){
    const c=m.cmd,k=c.id
    if(c.kind==='skill'){
      if(c.sign===KING&&!row.mobs.some(u=>u.x<FRONT))m.score=Math.min(m.score,START_FUNDS+force)
      if(c.sign===ROOK&&g.units.some(u=>u.uid===c.uid&&u.y===y))m.score+=force*2
      if(c.sign===BISHOP&&controls(g,c,row.guns))m.score+=force*sat(row.guns.length/2)
    }
    if(c.kind!=='play')continue
    if(banners(k)){
      if(c.y===y&&immunity(k))m.score+=2*force
      else if(reserve)m.score*=.22
      continue
    }
    const v=scout[k]
    if(!v||v.farm)continue
    const reach=Math.max(v.flank,v.breach,v.direct?1:0)
    if(reach)m.score+=reach*force*(c.y===y?2:.7)
  }
  // Fill exposed lanes with a fast, affordable body. Never inject a
  // targeted spell, wave or boss requiring a different placement rule.
  for(const k of a.deck){
    const v=scout[k]
    if(!v?.mobile||C[k].edge||C[k].boss||v.farm||v.direct||priceError(g,'z',k))continue
    const x=front(g,'z',y,k)
    if(spotError(g,'z',k,x,y))continue
    const time=Math.max(.1,(x-Math.max(0,row.reach))/C[k].speed)
    const hp=v.hp+Math.min(row.cover,v.hp)
    const survive=sat(1-time*(v.air?row.air:row.fire)/Math.max(1,hp))
    const answer=row.p.length?sum(row.p,u=>matchEdge(k,u.key))/row.p.length:0
    const spare=sat((a.money-price(g,'z',k))/START_FUNDS)
    const value=survive*(.6*v.tempo+.4*v.impact)+answer*.5+spare*.25
    if(value<=0)continue
    const score=START_FUNDS+force*(value+(reserve?.85:0))
    const found=list.find(m=>m.cmd.id===k&&m.cmd.x===x&&m.cmd.y===y)
    if(found)found.score=Math.max(score,found.score+value*force)
    else list.push({score,cmd:{kind:'play',id:k,x,y}})
  }
}

// Late anti-stall. A player under constant pressure will never accumulate
// two whole decks. Count paid deployments since the last mower instead.
// Every choice below still goes through the ordinary board and card checks.
function pressureLane(g,o,b,list){
  if(!g.sudden)return false
  const a=g.z,t=g.tick
  // A gun setting up behind the others does not push the front.
  const deploy=k=>C[k].speed&&!C[k].enemy&&!C[k].economy&&!C[k].boss&&!banners(k)&&!(C[k].haze&&C[k].job===RADIO)
  const troops=a.deck.filter(deploy)
  if(!troops.length)return false
  let cut=b.breach
  if(!cut||cut.carts!==a.stat.broken){
    cut=b.breach={carts:a.stat.broken,since:t,paid:a.stat.spent,plays:a.stat.plays}
  }
  const crossed=o.rows.some(r=>r.open&&r.lead&&r.first<=2.4)
  if(crossed||g.p.stat.broken>=GOAL-1&&o.finish<12||a.strike||a.return||roomLeft(g)<=4*wave+ROWS)return false
  const span=FRONT/stride
  const cost=sum(troops,k=>C[k].cost)
  const stalled=t-cut.since>=span*HZ&&a.stat.spent-cut.paid>=cost&&a.stat.plays-cut.plays>=troops.length
  if(!cut.committed&&!stalled&&!o.holes)return false
  cut.committed=true
  // Retain the file through the approach. One momentary change in the
  // visible first defender should not split the support away from its tank.
  if(cut.y==null||t>=cut.until||o.rows[cut.y].cart<0){
    const scores=o.rows.map(r=>{
      if(r.cart<0)return -Infinity
      const option=r.open?8:0
      const shield=r.p.reduce((n,u)=>n+(u.hp+(u.shell||0))/C.nut.hp,0)
      const fire=r.fire+sum(o.plants,u=>spread(g,u,Math.abs(u.y-r.y)))
      const free=r.lead?sat((FRONT-r.first)/FRONT):0
      return option+free+sat(r.mass/C.grave.hp)*.6-shield-fire/(C.basic.hp*stride)
    })
    const y=scores.indexOf(Math.max(...scores))
    if(o.rows[y].cart<0)return false
    cut.y=y
    cut.until=t+Math.round(HZ*span)
  }
  const y=cut.y,r=o.rows[y]
  const aoe=g.p.deck.some(k=>(C[k].quick||C[k].trap)&&!priceError(g,'p',k)&&scout[k]?.burst)
  const heavy=k=>!!(C[k].heavy||C[k].vehicle||scout[k]?.breach&&C[k].cost>=START_FUNDS)
  const armour=troops.filter(heavy)
  const near=armour.filter(k=>(a.cd[k]||0)<=t+4*HZ)
  const target=near.length?Math.max(...near.map(k=>price(g,'z',k))):0
  const short=target>a.money&&!r.open&&(!r.mobs.length||r.mobs.length<3&&r.lead?.x>FRONT)
  const hold=short&&funds(g,'z',5).mean>=target
  // Stack only while there is no credible area answer. Let the first
  // packet draw a ready counter before sending the rest.
  const crowded=aoe&&r.mobs.length>=3
  for(const m of list){
    const c=m.cmd
    if(c.kind==='skill'){
      if(c.follow||c.sign===PAWN)continue
      if((c.sign===ROOK||c.sign===KING)&&g.units.some(u=>u.uid===c.uid&&u.y===y))m.score+=2*force
      else if(controls(g,c,r.p))m.score+=2*force
      else if(c.y===y&&c.x<FRONT)m.score+=3*force
      continue
    }
    if(c.kind!=='play'||!deploy(c.id))continue
    const lane=o.rows[c.y]
    if(c.y!==y&&lane.flag&&lane.finish<6&&lane.fire>0&&g.p.stat.broken>=GOAL-2)continue
    if(hold&&!heavy(c.id)&&price(g,'z',c.id)>0)m.score=0
    else if(c.y!==y&&!crowded)m.score*=.45
  }
  if(crowded)return true
  for(const k of troops){
    const x=front(g,'z',y,k)
    if(priceError(g,'z',k)||spotError(g,'z',k,x,y))continue
    if(hold&&!heavy(k)&&price(g,'z',k)>0)continue
    const q=scout[k]
    const match=!!(heavy(k)&&r.p.length)
    const spear=match&&!r.mobs.some(u=>heavy(u.key))
    const impact=match?1+q.impact+Number(spear):q.tempo+q.capacity
    const score=START_FUNDS+force*(2+impact)
    const m=list.find(m=>m.cmd.id===k&&m.cmd.y===y)
    if(m)m.score=Math.max(score,m.score+force*(2+impact))
    else list.push({score,cmd:{kind:'play',id:k,x,y}})
  }
  return true
}
