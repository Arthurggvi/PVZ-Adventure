// The same bounded features are used in training and at search leaves.
// A producer's true next drop, player identity and private draw never enter.
import {CARDS as C,GOAL,TICK_RATE as H,TARGET_HP,ROWS,SUDDEN,START_FUNDS} from '../shared/cards.js'
import {starsFor,available,STAR_INTERVAL,skillPrice} from '../shared/chess.js'
import {GUARDS,guards} from '../shared/pace.js'
import {price} from '../shared/tarot.js'
import {inspect} from '../solo/board.js'
import {globalCount,rowNames,formation} from '../solo/formation.js'
import {revenue} from '../solo/features.js'
import {scout} from '../solo/scouting.js'
import {playWindow} from '../solo/window.js'
import {funds} from '../solo/finance.js'
import {sum,clamp} from '../solo/random.js'
export const scale=512,local=rowNames.length+6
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
export const shared=globalCount+2*(10+6+4+12)+12
export const dimensions=shared+local*ROWS
export function encode(g,o=inspect(g)){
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
  for(const a of r){
    const offset=globalCount+a.y*rowNames.length
    for(let i=0;i<rowNames.length;i++)x.push(core[offset+i])
    const soon=!!a.lead&&a.eta<clock
    const emergency=soon&&a.open&&(!guards(g,'p')||a.eta>=remain)
    const match=a.flag&&a.fire&&g.p.stat.broken>=GOAL-1&&(!guards(g,'z')||a.finish>=remain)
    x.push(+(!!g.rollers?.[a.y]?.reinforced),+emergency,
      emergency?scaledDelay(a.eta):0,match?scaledDelay(a.finish):0,
      limit(a.fire*clock/(TARGET_HP+a.load)),limit(a.mass/(C.grave.hp+a.fire*clock+a.shield)))
  }
  if(x.length!==dimensions||!x.every(Number.isFinite))throw Error('position input')
  return x
}
