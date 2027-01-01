import {CARDS as C,BASE,START_FUNDS,GOAL,TICK_RATE as HZ} from '../shared/cards.js'
import {available,starsFor,power,TALENTS,ROOK,BISHOP,KNIGHT,KING,PAWN,relocates,canBind,bishopHits,mobile,movesFor} from '../shared/chess.js'
import {byId,attackable} from '../shared/field.js'
import {fire,life,pace,bypass,crush,contactTrap} from './board.js'
import {stock} from './features.js'
import {sum} from './random.js'
import {incomingHold,impactCell} from './interpose.js'

const cycle=C[BASE.p].cd
const wind=k=>TALENTS[k].wind

// Keep a king for the existing second alarm, which resolves just after
// restraint. Don't wait through an urgent race or the end of our own deal.
function waitForGuard(g,o,cast){
  if(!available(g,'p',KING)||g.p.strike||o.threat<cycle*.7||
    g.p.stat.broken>=GOAL-1&&o.finish<cycle)return false
  if(g.z.tarot!=='star'||!cast&&g.tick-g.z.ability>4*HZ||starsFor(g,'p').next-g.tick<2*HZ)return false
  if(!o.plants.some(v=>!(v.travel>g.tick)&&mobile(g,v,'p',KING)))return false
  return cast?cast.end>=g.tick+wind(KING)&&o.plants.some(v=>incomingHold(g,cast,v)):available(g,'z',BISHOP)
}

// The engine checks mobility again at release. A tie allows movement
// before restraint. Preserve the other launchers and the strike follow-up.
function screened(g,cast,c){
  if((c.sign!==ROOK&&!relocates(c.sign))||g.tick+wind(c.sign)<=cast.end)return false
  const u=byId(g,c.uid)
  return u&&incomingHold(g,cast,u)
}

function priority(list,c,score){
  const a=list.find(a=>a.cmd.sign===c.sign&&a.cmd.uid===c.uid)
  if(a){a.cmd=c;a.score=Math.max(a.score,score)}
  else list.push({cmd:c,score})
  return true
}

// On a declared landing, consider the future file, even if it is empty
// now. A runner may threaten the open door, or a grave may be moving in
// to block the last shots. A knight arrives with its own shield.
function landing(g,o,list,c){
  if(!available(g,'p',ROOK)&&!available(g,'p',BISHOP))return false
  const u=byId(g,c.uid),r=o.rows[c.y]
  if(!u||!attackable(g,u,'air')||r.cart<0)return false
  const speed=pace(g,u),front=r.p.filter(v=>v.x<=c.x+.34)
  const close=u.charge&&front.some(v=>c.x-v.x<2.2&&!v.echo)
  const attack=r.flag&&r.finish<cycle&&r.guns.some(v=>!(v.stun>g.tick||v.disarmUntil>g.tick))
  const danger=r.open&&speed&&c.x<2*cycle*speed&&!front.some(v=>
    C[v.key].wall&&!crush(u)&&!bypass(u,v)||contactTrap(g,v,u,(c.end-g.tick)/HZ))
  if(!danger&&!close&&!attack)return false
  const {tier,wave}=starsFor(g,'p')
  const score=START_FUNDS*(2+Number(!!danger)+Number(!!close)+Number(!!attack))
  const predicted=k=>c.x-speed*(g.tick+wind(k)-c.end)/HZ
  if(available(g,'p',ROOK)){
    const left=power(ROOK,tier)-life(g,u)-(c.sign===KNIGHT?power(KNIGHT,c.tier):0)
    let gun
    for(const v of front){
      if(v.travel>g.tick||!mobile(g,v,'p',ROOK)||v.x>predicted(ROOK)+.34||incomingHold(g,c,v)&&c.end<g.tick+wind(ROOK))continue
      const cover=sum(r.z,w=>w!==u&&w.x>=v.x-.34&&w.x<=c.x?life(g,w):0)
      if(cover<=left&&(!gun||fire(g,v)<fire(g,gun)))gun=v
    }
    if(gun)return priority(list,{kind:'skill',sign:ROOK,wave,uid:gun.uid},score)
  }
  if(!speed||!available(g,'p',BISHOP)||!canBind(g,u,g.tick+wind(BISHOP)))return false
  // Intercept a committed landing from a legal diagonal. The public
  // destination can differ from the target's position during the cast.
  const at=g.tick+wind(BISHOP)
  if(at<c.end)return false
  const px=predicted(BISHOP),py=c.y
  let best=-Infinity,order
  for(const source of o.plants){
    if(source.travel>g.tick||c.end<at&&incomingHold(g,c,source))continue
    for(const {x,y} of movesFor(g,'p',source,BISHOP)){
      const ray=(a,b)=>bishopHits(source.x,source.y,x,y,a,b)
      if(!ray(px,py))continue
      const bonus=sum(o.horde,v=>{
        if(v===u||!canBind(g,v,at)||!attackable(g,v,'air'))return 0
        const p=impactCell(g,v,at)
        return ray(p.x,p.y)?stock(g,v):0
      })
      const bid=bonus-fire(g,source)*Number(o.rows[source.y].finish<cycle)
      if(bid>best){best=bid;order={kind:'skill',sign:BISHOP,wave,uid:source.uid,x,y}}
    }
  }
  return !!order&&priority(list,order,score)
}

// A cannon clears bodies, never the objective itself. Only change a
// cannon's file if it would miss a winning opening for a live battery.
function finish(g,o,list){
  if(g.p.stat.broken!==GOAL-1||list[0]?.cmd.sign!==ROOK||g.z.cast)return false
  const limit=Math.min(cycle,o.threat)-wind(ROOK)/HZ
  const hit=power(ROOK,starsFor(g,'p').tier),seen=[]
  for(const a of list){
    if(a.cmd.sign!==ROOK)continue
    const src=byId(g,a.cmd.uid),r=o.rows[src.y]
    if(seen[src.y]||!r.flag||!r.load||r.load>hit||!r.fire||src.x>r.first+.3)continue
    seen[src.y]=true
    const rate=sum(r.guns,v=>v.echo||v.stun>g.tick||v.disarmUntil>g.tick||v.x>r.first+.3?0:fire(g,v))
    if(rate*limit<=r.flag)continue
    if(a===list[0])return false
    if(r.load/rate<cycle/2)continue
    a.score=Math.max(a.score,START_FUNDS*5)
    return true
  }
  return false
}

// A fork's follow-up can kill a runner on a different file from its landing.
function strike(g,o,list){
  const damage=300+150*g.p.strike.tier
  let changed=false
  for(const a of list)if(a.cmd.follow==='strike'){
    const u=byId(g,a.cmd.uid)
    if(!u||u.inv>g.tick||u.chariotUntil>g.tick||life(g,u)>damage)continue
    const r=o.rows[u.y]
    if(r.open&&r.lead===u&&!r.trap&&r.eta<cycle*2||
      r.flag&&r.load<=damage&&r.fire*cycle>r.flag||g.z.cast?.uid===u.uid){
      a.score+=START_FUNDS*2
      changed=true
    }
  }
  return changed
}

export function castPlan(g,o,list){
  if(g.p.cast||!g.p.strike&&g.p.ability>g.tick)return
  const c=g.z.cast,wait=waitForGuard(g,o,c)
  if(wait||c?.sign===BISHOP||c?.sign===KNIGHT)for(let j=list.length-1;j>=0;j--){
    const cmd=list[j].cmd
    if(cmd.kind!=='skill'||cmd.follow||cmd.sign===PAWN&&g.p.tarot==='star')continue
    if(wait||screened(g,c,cmd))list.splice(j,1)
  }
  let changed
  if(g.p.strike)changed=strike(g,o,list)
  else if(!wait&&c&&relocates(c.sign))changed=landing(g,o,list,c)
  else changed=finish(g,o,list)
  if(changed)list.sort((a,b)=>b.score-a.score)
}
