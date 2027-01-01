// The same bounded features are used in training and at search leaves.
// A producer's true next drop, player identity and private draw never enter.
import {CARDS as C,PICKS,GOAL,TICK_RATE as H,TARGET_HP,ROWS,SUDDEN,START_FUNDS} from '../shared/cards.js'
import {starsFor,available,STAR_INTERVAL,skillPrice} from '../shared/chess.js'
import {GUARDS,guards} from '../shared/pace.js'
import {price} from '../shared/tarot.js'
import {inspect} from './board.js'
import {globalCount,rowNames,formation} from './formation.js'
import {revenue} from './features.js'
import {scout} from './scouting.js'
import {playWindow} from './window.js'
import {funds} from './finance.js'
import {sum,clamp} from './random.js'
export const scale=512
const limit=x=>clamp(x,-2,2)
const level=g=>Math.max(0,(g.tick-g.start)/H)
const clock=STAR_INTERVAL/H
const scaledDelay=t=>1/(1+Math.max(0,t)/clock)
function hand(g,s,bank,x){
  const a=g[s],p=s==='p',star=starsFor(g,s),t=g.tick
  const cost=skillPrice(a)
  x.push(guards(g,s)/GUARDS,limit(a.money/(3*START_FUNDS)),limit(bank.gross/300),
    limit(bank.incoming/150),limit(a.stat.earned/5000),limit(a.stat.spent/5000),
    scaledDelay((star.next-t)/H),+(a.repair>t),cost/START_FUNDS,
    a.training?scaledDelay((a.training.until-t)/H):0)
  for(let i=0;i<6;i++)x.push(+available(g,s,i))
  let direct=0,punch=0,cheap=0,cycle=0
  for(const id of a.deck){
    const d=scout[id],v=C[id]
    if(!d||d.farm||v.mushroom&&!a.deck.includes('coffee')||v.requires&&!a.deck.includes(v.requires))continue
    const reach=p?d.line:d.mobile||d.wave
    if(reach){
      direct++
      cheap+=+(price(g,s,id)<=START_FUNDS)
      cycle+=clock/Math.max(v.cd,5)
    }
    punch+=d.breach+d.siege
  }
  x.push(direct/5,cheap/4,limit(cycle/16),limit(punch/5))
  // Quote a complete usable unit at two horizons, including the host,
  // waking and the payment sequence. Avoid counting two locked cards as two answers.
  const window=playWindow(g,s,clock)
  for(const dt of [4,clock]){
    const cash=funds(g,s,dt,bank.value,false)
    let fire=0,guard=0,rush=0,best=0,count=0,cheap=Infinity
    for(const id of a.deck){
      const d=scout[id]
      if(!d||d.farm)continue
      let fee=Infinity
      for(const q of window.options(id))if(q.steps.length&&q.due<=dt)fee=Math.min(fee,q.fee)
      if(fee>cash.mean)continue
      count++;fire+=d.impact;guard+=d.stop;rush+=d.tempo
      best=Math.max(best,d.impact+d.breach)
      if(p?d.line:d.mobile||d.wave)cheap=Math.min(cheap,fee)
    }
    x.push(count/6,limit(fire/3),limit(guard/3),limit(rush/3),limit(best),
      Number.isFinite(cheap)?limit((cash.mean-cheap)/200):-1)
  }
}

// The original layout is readable for frozen reference runs. New games
// include public deck composition, deployable counters and lane commitments.
export const baseShared=globalCount+2*(10+6+4+12)+12
export const baseLocal=rowNames.length+6
const identities=[...PICKS.p,...PICKS.z]
const hot=new Map(identities.map((k,i)=>[k,i]))
export const shared=baseShared+2*23+identities.length
export const local=baseLocal+12
export const dimensions=shared+local*ROWS
export const legacySize=baseShared+baseLocal*ROWS

function arsenal(g,s){
  const a=g[s],items=[]
  for(const id of a.deck){
    const v=scout[id],d=C[id]
    if(!v||d.economy||id==='coffee'||d.mushroom&&!a.deck.includes('coffee')||
       d.requires&&!a.deck.includes(d.requires))continue
    const fee=price(g,s,id)+(d.mushroom?price(g,s,'coffee'):0)
    const when=Math.max(0,(a.cd[id]||0)-g.tick,d.mushroom?(a.cd.coffee||0)-g.tick:0)/H
    const access=scaledDelay(when)*Math.min(1,(a.money+START_FUNDS)/(fee+START_FUNDS))
    items.push({id,v,access,fee,ready:when<=0&&fee<=a.money})
  }
  return items
}
function strategy(g,s,own,rival,x,onehot){
  const a=g[s]
  for(const id of a.deck){
    const k=hot.get(id)
    if(k!=null)onehot[k]=1
  }
  let reach=0,prevent=0,quick=0,screen=0,siege=0,air=0,early=0,cycle=0,power=0
  let best=0,burst=0,tempo=0,live=0,cheap=0,capacity=0
  for(const {id,v,access,ready,fee} of own){
    const d=C[id]
    const time=Math.max(5,v.period)
    reach+=v.strike;prevent+=v.stop;screen+=v.shield;capacity+=v.capacity
    quick+=+!!(v.direct||v.burst||v.trap);siege+=v.siege;power+=v.power
    air+=+!!(d.antiAir||v.flank)
    early+=v.firstCast*v.tempo
    cycle+=v.siege*clock/time
    best=Math.max(best,(v.siege+v.impact)*access)
    burst+=access*(v.breach+v.flank)
    tempo+=access*v.tempo
    live+=ready?v.stop:0
    cheap+=fee<=START_FUNDS?v.strike:0
  }
  let exposed=0,gap=0,match=0,now=0
  // An answer that cannot be paid for, or is still on cooldown,
  // offers much less protection than a fieldable one.
  for(const other of rival){
    let ceiling=-1,instant=-1
    for(const card of own){
      const edge=card.v.edge[other.id]||0
      ceiling=Math.max(ceiling,edge)
      instant=Math.max(instant,card.access*(1+edge)-1)
    }
    exposed+=Math.max(0,-ceiling)
    gap=Math.max(gap,other.access*Math.max(0,-instant))
    match+=ceiling;now+=instant*other.access
  }
  x.push(limit(reach/4),limit(prevent/4),limit(quick/3),limit(screen/3),
    limit(siege/4),limit(air/3),limit(early/3),limit(cycle/12),limit(power/3),
    limit(best),limit(burst/3),limit(tempo/3),limit(live/3),limit(cheap/4),
    limit(capacity/4),limit(exposed/2),limit(gap),limit(match/4),limit(now/4),
    +!!a.cast,+!!a.strike,+!!a.return,limit(own.length/6))
}
function commitments(g,rows,x){
  const p=arsenal(g,'p'),z=arsenal(g,'z')
  const hand=new Array(identities.length).fill(0)
  strategy(g,'p',p,z,x,hand);strategy(g,'z',z,p,x,hand)
  x.push(...hand)
  const flight=rows.map(()=>[0,0,0,0])
  for(const u of g.shots){
    const r=flight[u.y]
    if(!r)continue
    const i=u.side==='p'?0:1
    r[i]+=Math.max(0,u.damage||0);r[i+2]++
  }
  return flight
}
function lanePlan(g,r,fire,x){
  let guns=0,blocked=0,cover=0,stalled=0,powered=0,rear=0
  for(const v of r.p){
    if(v.stun>g.tick||v.asleep&&!v.waking)blocked++
    if(v.level)powered+=v.level
    if(C[v.key].wall||v.shell)cover+=Math.max(0,v.hp)+(v.shell||0)
  }
  for(const u of r.guns)if(!u.asleep&&!(u.stun>g.tick)&&u.cd<=g.tick+2*H)guns++
  for(const u of r.mobs){
    stalled+=Math.min(1,Math.max(0,(u.stun||0)-g.tick,(u.stop||0)-g.tick)/(10*H))
    if(u.x<r.reach)rear++
  }
  const first=r.lead?Math.max(0,r.eta):100
  const finish=r.flag&&r.fire?Math.max(0,r.finish):100
  const slack=clamp((first-finish)/20,-1,1)
  x.push(limit(fire[0]/TARGET_HP),limit(fire[1]/START_FUNDS),limit(fire[2]/4),limit(fire[3]/4),
    limit(guns/3),limit(blocked/2),limit(cover/C.nut.hp),limit(stalled/2),
    limit(powered/4),limit(rear/2),slack,limit(r.need/3))
}
export function encode(g,o=inspect(g),legacy=false){
  const economy=revenue(g,o),core=formation(g,o,economy)
  const x=core.slice(0,globalCount)
  const t=level(g),remain=Math.max(0,SUDDEN/H-t)
  const r=o.rows,progress=r.map(a=>1-a.flag/TARGET_HP)
  const doors=r.filter(a=>a.open),inbound=r.filter(a=>a.cart<0)
  const force=sum(r,a=>Math.min(1,a.fire*clock/(TARGET_HP+a.load)))
  const attack=sum(r,a=>Math.min(1,a.mass/(C.grave.hp+a.fire*clock+a.shield)))
  x.push(Math.min(1,remain/clock),Math.min(1,remain/(3*clock)),
    +(remain<=clock),limit(force/ROWS),limit(attack/ROWS),
    r.filter(a=>a.fire&&a.flag).length/ROWS,r.filter(a=>a.mobs.length).length/ROWS,
    doors.filter(a=>!a.fire&&!a.walls).length/ROWS,
    doors.filter(a=>a.lead&&a.eta<clock).length/ROWS,
    inbound.length/ROWS,sum(progress,q=>q)/ROWS,
    Math.min(1,(guards(g,'p')-guards(g,'z'))/GUARDS)*Math.min(1,remain/clock))
  hand(g,'p',economy.p,x);hand(g,'z',economy.z,x)
  const flight=legacy?null:commitments(g,r,x)
  for(const a of r){
    const offset=globalCount+a.y*rowNames.length
    for(let i=0;i<rowNames.length;i++)x.push(core[offset+i])
    const soon=!!a.lead&&a.eta<clock
    const emergency=soon&&a.open&&(!guards(g,'p')||a.eta>=remain)
    const match=a.flag&&a.fire&&g.p.stat.broken>=GOAL-1&&(!guards(g,'z')||a.finish>=remain)
    x.push(+(!!g.rollers?.[a.y]?.reinforced),+emergency,
      emergency?scaledDelay(a.eta):0,match?scaledDelay(a.finish):0,
      limit(a.fire*clock/(TARGET_HP+a.load)),limit(a.mass/(C.grave.hp+a.fire*clock+a.shield)))
    if(flight)lanePlan(g,a,flight[a.y],x)
  }
  if(x.length!==(legacy?legacySize:dimensions)||!x.every(Number.isFinite))throw Error('position input')
  return x
}
