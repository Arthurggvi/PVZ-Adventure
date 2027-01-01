import {CARDS as C,others,TICK_RATE as HZ} from '../shared/cards.js'
import {movesFor,relocates,TALENTS,available,mobile,canSwap,skillArea,starsFor,skillPrice,canBind,bishopHits,knightRing,ROOK,BISHOP,KING,KNIGHT,QUEEN} from '../shared/chess.js'
import {byId,attackable} from '../shared/field.js'
import {act,advance} from '../shared/match.js'
import {priceError} from '../shared/battle.js'
import {spotError} from './placement.js'
import {doorway} from '../shared/mowers.js'
import {coversLane,laneGap} from '../shared/lanes.js'
import {front,price} from '../shared/tarot.js'
import {samplePosition} from './perception.js'
import {stock} from './features.js'
import {canScreen,screens,impactCell,castHits} from './interpose.js'
import {pace,life} from './board.js'
import {sum,clamp} from './random.js'

const bombs=new Set(['cherry','pepper','doom','freeze'])
const charges=new Set(['box','squashAim','squashHit'])
// Check on every logic boundary, including ticks between normal planning windows.
// The trigger is a visible windup. Counterplay always spends the real current
// skill or card and is subject to its own windup, stun and landing-space checks.
export function alarm(g,s){
  const t=g.tick,cast=g[others(s)].cast
  if(cast&&(cast.sign===ROOK||cast.sign===BISHOP||cast.sign===KNIGHT)&&cast.end>t)return cast.end
  if(s==='z')for(const a of g.units){
    if(a.side==='p'&&a.hp>0&&!a.asleep&&bombs.has(a.key)&&a.cd>t&&a.cd-t<=20)return a.cd
  }
  for(const a of g.jobs){
    if(!charges.has(a.kind)||a.t<=t)continue
    const u=byId(g,a.uid)
    if(u&&u.side!==s&&u.born<=t&&!(u.visibleAt>t)){
      const contact=a.t+(a.kind==='squashAim'?13:0)
      if(contact-t<=27)return contact
    }
  }
  return 0
}
// Trigger a second, single public response when the ward will resolve
// one tick after the restraint. A tie resolves in the opposite order.
export function afterVerdict(g,side,end){
  const c=g[others(side)].cast
  return (c?.sign===BISHOP||c?.sign===KNIGHT)&&c.end===end&&end>g.tick&&end-g.tick<TALENTS[KING].wind&&available(g,side,KING)
}
// The rook and pepper are row-local. During a mass summon project only
// that row, adjacent splash, cross-lane machines, and active aura sources.
// The actual ward, damage and immunity still run through the shared engine.
function responseArea(g,s,end){
  if(g.units.length<40||!available(g,s,KING))return g
  const hit=g[others(s)].cast
  const row=hit?.sign===ROOK&&hit.end===end?hit.y:
    s==='z'?g.units.find(u=>u.key==='pepper'&&!u.asleep&&u.cd===end&&!u.level)?.y:undefined
  if(row===undefined)return g
  const active=u=>coversLane(u,row)||u.laneShift||u.commander||
    u.key==='hazeFlag'&&u.guardUntil>g.tick||
    u.level&&['flag','catapult','bucket','sun','grave','umbrella','plantern','restorer','regulator'].includes(u.key)||
    u.level&&u.key==='clockbucket'&&laneGap(u,row)===1||
    u.level===4&&u.key==='gloom'&&laneGap(u,row)===2||
    u.side==='p'&&laneGap(u,row)===1&&['snap','three','apple','melon','winter','gloom','cherry','pepperpult'].includes(u.key)
  return {...g,units:g.units.filter(active),jobs:g.jobs.filter(a=>a.kind!=='march'||a.y===row),
    shots:g.shots.filter(a=>Math.abs(a.y-row)<=1)}
}
export function counter(g,b,end){
  const side=b.side,m=g[side],dt=end-g.tick
  const screen=canScreen(g,side)
  if(dt<1||dt>30||!screen&&(m.cast||m.ability>g.tick&&!m.return))return
  const star=starsFor(g,side),wave=star.wave
  const wide=g
  g=responseArea(wide,side,end)
  const before=samplePosition(g,side,1123+g.tick),after=JSON.parse(before)
  const delayed=afterVerdict(g,side,end)
  const horizon=delayed?Math.max(dt+2,TALENTS[KING].wind):dt+2
  advance(after,horizon)
  const pieces=g.units.filter(u=>u.side===side&&u.hp>0&&u.born<=g.tick&&!u.echo)
  const harm=u=>{
    const a=byId(after,u.uid)
    return !a||a.side!==side||a.stun>after.tick+6||a.hp<u.hp-75
  }
  const targets=pieces.filter(harm)
  if(!targets.length)return
  const cmds=screen?screens(g,targets):[]
  if(m.return&&targets.some(u=>u.uid===m.return.uid))cmds.push({kind:'skill',follow:'return',at:m.return.at})
  const submit=(sign,u,attrs={})=>cmds.push({kind:'skill',sign,uid:u.uid,wave,...attrs})
  if(delayed||available(g,side,KING)&&dt>=TALENTS[KING].wind){
    for(const a of pieces){
      if(!mobile(g,a,side,KING)||a.travel>g.tick)continue
      if(targets.some(u=>skillArea(KING,a.x,a.y,u.x,u.y)))submit(KING,a)
      if(delayed||!harm(a))continue
      for(const v of pieces)if(!harm(v)&&canSwap(g,side,a,v))submit(KING,a,{partner:v.uid})
    }
  }
  if(g===wide){
    // Evacuate the threatened unit, or interrupt the attacker from
    // another file. A bishop must have its own live, unobstructed path.
    const cast=wide[others(side)].cast
    const source=cast?.end===end&&byId(g,cast.uid)
    for(const sign of [KNIGHT,QUEEN,BISHOP]){
      const wind=TALENTS[sign].wind
      if(wind>dt||!available(g,side,sign))continue
      const movers=sign===QUEEN?targets:pieces
      const threats=sign===QUEEN?[]:g.units.filter(v=>
        v.side!==side&&(v.bomb||v===source&&wind<dt)&&canBind(g,v,g.tick+wind)&&attackable(g,v,'air')
      ).map(v=>impactCell(g,v,g.tick+wind))
      for(const u of movers){
        const escape=targets.includes(u)
        if(!escape&&!threats.length)continue
        for(const {x,y} of movesFor(g,side,u,sign)){
          const interrupt=threats.some(v=>sign===KNIGHT?knightRing(x,y,v.x,v.y):
            bishopHits(u.x,u.y,x,y,v.x,v.y))
          if(!interrupt&&(!escape||castHits(cast,x,y)))continue
          submit(sign,u,{x,y})
        }
      }
    }
  }
  if(dt>=24&&side==='p'&&available(g,side,ROOK)){
    for(const u of pieces)if(mobile(g,u,side,ROOK)&&targets.some(a=>a.y===u.y))submit(ROOK,u)
  }
  // Test the real damage pipeline. A 240-point shield cannot 'solve' 1800
  // damage on a small body. An already immune unit should spend nothing.
  const safety=q=>sum(pieces,u=>{
    const v=byId(q,u.uid)
    if(!v||v.side!==side)return 0
    const key=stock(g,u),lane=side==='z'&&!q.carts[v.y]&&C[v.key].speed?54:0
    const downtime=Math.max(0,(v.stun||0)-q.tick)/HZ
    const loss=Math.min(.84,downtime*.084)
    return key*(1-loss)+Math.min(1900,v.hp)/48+lane
  })
  const floor=safety(after)
  let best=31,saved
  const busy=wide.units.length+wide.shots.length*.35
  const limit=busy>52?1:busy>32?3:pieces.length>16?7:pieces.length>9?14:32
  if(busy>32&&cmds.length>limit){
    // In a crowd prefer guard centres covering the units that actually die,
    // rather than replaying arbitrary birth order and equivalent swaps.
    const weight=c=>{
      if(c.follow)return 200
      if(c.kind==='play')return C[c.id].wall?141:63
      const u=byId(g,c.uid)
      if(c.sign===ROOK)return 78
      if(!u)return 0
      if(c.sign!==KING||c.partner)return stock(g,u)
      return sum(targets,v=>skillArea(KING,u.x,u.y,v.x,v.y)?stock(g,v):0)
    }
    const q=new Map(cmds.map(c=>[c,weight(c)]))
    cmds.sort((a,b)=>q.get(b)-q.get(a))
  }
  for(const cmd of cmds.slice(0,limit)){
    const q=JSON.parse(before)
    if(act(q,side,cmd))continue
    advance(q,horizon)
    if(q.phase==='over'&&q.winner!==side)continue
    b.visits++
    // A defender that survives has value after the hit. Charge the rest
    // against the same safety score as a free chess response.
    const paid=cmd.kind==='play'?price(g,side,cmd.id):cmd.follow?0:skillPrice(g[side])
    const gain=safety(q)-floor-paid*(cmd.kind==='play'&&C[cmd.id].wall ? .49 : .8)
    if(gain>best){best=gain;saved=cmd}
  }
  return saved
}

const fast=new Set(['rocketimp','imp','frostimp','pole','yeti','football','paper','rocket','balloon','pogo','ski','mainspring','coaster'])
// After the mower has fired, replay through the exact emergence frame.
// A batch crossing can extend the mower's chomp pause and invalidate an estimate.
export function secondWave(g,b,o,list){
  if(b.side!=='z'||!g.rollers||!Object.keys(g.rollers).length)return
  let root
  for(const r of o.rows){
    if(r.cart>=0||g.tick+r.cart<4||g.rollers[r.y].px+(35*5*3.33)<front(g,'z',r.y,'imp')*80+80)continue
    for(const id of g.z.deck){
      if(!fast.has(id)||priceError(g,'z',id)||C[id].edge)continue
      const x=front(g,'z',r.y,id),cmd={kind:'play',id,x,y:r.y}
      if(spotError(g,'z',id,x,r.y))continue
      const px=g.rollers[r.y].px
      // Mowers advance 1..3.33 px per centisecond. A ground deployment
      // cannot be hit for 29 complete ticks. Its rightmost running hitbox
      // is x*80+122. Prove clearance once, even if the mower chews non-stop.
      const clear=px+29*5>x*80+125&&px+35*5>=x*80+170
      if(clear){
        list.push({cmd,score:168+60*Math.min(1,C[id].speed*2)-r.fire*.75})
        continue
      }
      // At full density wait for guaranteed clearance instead of repeatedly
      // advancing 100 units for every fresh card on every single planning beat.
      if(px+35*5*3.33<x*80+135||g.units.length>=31)continue
      root??=samplePosition(g,'z',701+g.tick)
      const fork=JSON.parse(root)
      if(act(fork,'z',cmd))continue
      const uid=fork.uid
      advance(fork,35)
      b.visits++
      const v=byId(fork,uid)
      if(!v||fork.carts[r.y]<0&&fork.rollers[r.y].px<Math.round(v.x*80)+170)continue
      list.push({cmd,score:168+60*Math.min(1,C[id].speed*2)-r.fire*.75})
    }
  }
}
// The centre rocket and its splash are different attacks (fireworks in
// shared/zombie-skills.js). The extra direct hit matters only against a
// blocker the adjacent blast would leave alive. Use observable durability.
function centreValue(g,key,target){
  if(key!=='parcel'||!target)return 0
  const hp=life(g,target)
  return Math.min(1,Math.max(0,hp-1800)/Math.max(1,C.nut.hp-1800))*stock(g,target)
}
export function leapSet(g,u,x,y){
  const flame=u.key==='explorer'&&u.charge,box=(u.key==='jack'||u.key==='parcel')&&!u.lost
  if(!box&&!flame)return 0
  const target=g.units.filter(v=>v.side==='p'&&v.y===y&&v.x<x&&x-v.x<=2.14&&attackable(g,v))
    .sort((a,b)=>b.x-a.x)[0]
  if(!target||target.key==='spike'||target.key==='rock')return 0
  const dx=x-target.x,eta=.9+(dx-.46)/Math.max(.12,pace(g,u))+(box?1.1:0)
  if(eta>6)return 0
  const cone=box?g.units.filter(v=>v.side==='p'&&Math.abs(v.y-y)<=1&&Math.abs(v.x-target.x-.46)<1.3):[target]
  const mass=sum(cone,v=>stock(g,v))+centreValue(g,u.key,target)
  const breach=!g.carts[y]?33:0
  return Math.min(188,54+mass*.55+breach+(dx<1.2?29:0)-eta*7)
}
// Start a knight combination on a neighbouring lane. The runner has to
// physically reach the take-off file before this deal expires. Re-evaluate
// the path after each action, as new blockers, chill or a mower can ruin it.
function approach(g,o,list){
  if(!available(g,'z',KNIGHT)||o.threat<8||g.p.stat.broken>=2&&o.finish<10)return
  const time=(starsFor(g,'z').next-g.tick)/20-.18
  let best=0,play=null,waiting=false
  function consider(key,x,y,wait,uid,body,speed,cmd){
    const r=o.rows[y]
    if(r.cart<0||speed<=0)return
    for(const target of o.plants){
      const dx=Math.abs(y-target.y)
      if((dx!==1&&dx!==2)||target.x<1||target.x>5||C[target.key].trap||target.echo||target.asleep||
        C[target.key].quick||!attackable(g,target))continue
      const landing=target.x+1,launch=landing+2/dx,row=o.rows[target.y]
      if(row.cart<0||x<launch-.5||r.reach>launch||row.cells[landing])continue
      const eta=wait+Math.max(0,x-launch-.48)/speed
      if(eta+.1>=time||eta>15||r.fire*(eta+.5)>body*.74)continue
      let material=stock(g,target)+centreValue(g,key,target)
      if(key!=='explorer')for(const q of o.plants){
        if(q!==target&&Math.abs(target.y-q.y)<=1&&Math.abs(target.x+.46-q.x)<=1.26)material+=stock(g,q)*.74
      }
      const value=material+(row.open?54:0)+(C[target.key].wall?35:0)-
        (cmd?price(g,'z',key)*.33+24:0)-eta*3-r.fire*eta*.18
      if(value>best){best=value;play=cmd;waiting=!!uid}
    }
  }
  for(const u of o.horde){
    if(!(u.key==='explorer'&&u.charge||(u.key==='jack'||u.key==='parcel')&&!u.lost)||u.bomb||u.echo||u.stun>g.tick)continue
    consider(u.key,u.x,u.y,Math.max(0,u.born-g.tick)/20,u.uid,life(g,u),pace(g,u),null)
  }
  for(const key of ['jack','explorer','parcel']){
    if(priceError(g,'z',key))continue
    const d=C[key]
    for(let y=0;y<5;y++){
      const x=front(g,'z',y,key)
      if(spotError(g,'z',key,x,y))continue
      consider(key,d.edge?8.94:x,y,d.edge?0:1.5,0,d.hp,d.speed,{kind:'play',id:key,x,y})
    }
  }
  if(best<49)return
  if(play&&best>=59)list.push({cmd:play,score:Math.min(233,87+best*.7)})
  if(waiting||play)for(const a of list){
    const c=a.cmd
    if(c.kind!=='skill'||c.follow||c.sign!==KNIGHT&&g.z.tarot==='star')continue
    if(c.sign===KNIGHT){
      const u=byId(g,c.uid)
      if(u&&(leapSet(g,u,c.x,c.y)||!g.carts[c.y]&&c.x<=3))continue
    }
    if(a.score<178)a.score-=Math.min(124,45+best*.5)
  }
}
// Landing on a legal empty square one file ahead of the victim is different
// from teleporting onto an occupied plant. Confirm contact, blast and survival
// against the real action clocks before promoting a tactical jump to first choice.
export function combo(g,b,o,list){
  if(b.side!=='z')return
  approach(g,o,list)
  const moves=list.filter(({cmd:c})=>c.kind==='skill'&&(relocates(c.sign))&&c.uid&&
    ['explorer','jack','parcel'].includes(byId(g,c.uid)?.key)&&leapSet(g,byId(g,c.uid),c.x,c.y)>0).slice(0,g.units.length>22?1:4)
  if(!moves.length)return
  const root=samplePosition(g,'z',313+g.tick),baseline=JSON.parse(root)
  advance(baseline,96)
  for(const a of moves){
    const probe=JSON.parse(root)
    if(act(probe,'z',a.cmd))continue
    advance(probe,96)
    b.visits++
    let gain=0
    for(const v of o.plants){
      if(!byId(baseline,v.uid))continue
      if(!byId(probe,v.uid))gain+=stock(g,v)
    }
    if(probe.winner==='p')a.score-=175
    else if(gain>0)a.score+=Math.min(184,22+gain*.61)
    else a.score-=32
  }
}

// The engine checks paths twice. An intermediate or landing square
// might be occupied when a piece actually arrives.
// Compare on an isolated clock; a denial cannot silently consume the wave.
export function landing(g,b,actions,selected){
  const mobile=c=>c?.kind==='skill'&&!c.follow&&relocates(c.sign)
  if(!mobile(selected))return selected
  const snapshot=samplePosition(g,b.side,1009+g.tick)
  let checked=0
  for(const cmd of [selected,...actions.map(a=>a.cmd).filter(c=>c!==selected)]){
    if(!mobile(cmd))return cmd
    if(++checked>3)continue
    const view=JSON.parse(snapshot)
    if(act(view,b.side,cmd))continue
    const step=view[b.side].stat.steps
    advance(view,TALENTS[cmd.sign].wind)
    b.visits++
    if(view.phase==='over'&&view.winner!==b.side)continue
    if(view[b.side].stat.steps>step)return cmd
  }
  return null
}
