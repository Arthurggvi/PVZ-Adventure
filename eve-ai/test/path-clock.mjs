import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch,act} from '../shared/match.js'
import {setupField,cooldown,priceError} from '../shared/battle.js'
import {promotions} from '../shared/chess.js'
import {CARDS,TICK_RATE as HZ} from '../shared/cards.js'
import {CLOCK_FAMILY,stockReady,stockCut} from '../shared/career-time.js'
import {promotedPrice as basePrice} from '../shared/promotions.js'
import {summoned,wound,defeat} from '../shared/field.js'
import {actionRate,zombieFieldTick,dialImpact} from '../shared/zombie-clock.js'
import {fire,projectileTurn} from '../shared/plant-flight.js'
import {tierSpeed} from '../shared/promotion-zombie.js'

function board(...deck){
  const g=createMatch('clock-work')
  g.phase='battle';g.z.deck.push(...deck);setupField(g)
  g.units=[];g.z.money=8000;g.z.cd={};g.tick=g.start=0
  return g
}
function promote(g,key,lv){
  g.z.training={key,lv:lv-1,until:g.tick}
  promotions(g)
}
function to(g,t){
  for(g.tick++;g.tick<=t;g.tick++)zombieFieldTick(g)
  g.tick=t
}
const newZ=(g,key,level=0,x=6,y=2)=>summoned(g,key,x,y,0,level)
const rewindCount=g=>g.events.filter(v=>v.kind==='rewind').length

test('Clock discounts start on first promotion and persist through upgrades without actors',()=>{
  const g=board(...CLOCK_FAMILY)
  g.tick=1500
  for(const k of CLOCK_FAMILY){
    const fee=CARDS[k].cost
    promote(g,k,1)
    const at=s=>basePrice(g,'z',k,1500+s*HZ)
    assert.equal(at(0),Math.ceil(fee*.8))
    assert.equal(at(59.95),at(0))
    assert.equal(at(60),Math.ceil(fee*.6))
    assert.equal(at(370),at(60))
    for(let lv=2;lv<=4;lv++){
      g.tick=1500+(lv-1)*60*HZ
      promote(g,k,lv)
      assert.equal(at(60*lv),Math.ceil(fee*(4-lv)/5))
    }
    assert.equal(at(480),0)
    g.tick=1500
  }
})
test('Loom keeps fractional progress and limits reductions independently. No retroactive payment',()=>{
  for(const [lv,gap,fee,cd] of [[1,60,440,63],[2,45,358,49.5],[3,30,275,36],[4,15,193,22.5]]){
    const g=board('loom')
    promote(g,'loom',lv)
    const price=()=>basePrice(g,'z','loom')
    g.tick=gap*HZ-1
    assert.equal(price(),550)
    g.tick++
    assert.equal(price(),525);assert.equal(cooldown(g,'loom'),85*HZ)
    g.tick=gap*HZ*50
    assert.equal(price(),fee);assert.equal(cooldown(g,'loom'),cd*HZ)
  }
  const g=board('loom')
  promote(g,'loom',1);g.tick=90*HZ;promote(g,'loom',2)
  g.tick+=22.5*HZ-1
  assert.equal(basePrice(g,'z','loom'),525)
  g.tick++
  assert.equal(basePrice(g,'z','loom'),500)
  g.tick=600*HZ;promote(g,'loom',3)
  assert.equal(basePrice(g,'z','loom'),358)
  g.tick+=30*HZ
  assert.equal(basePrice(g,'z','loom'),333)
})
test('Basic cost is paid per charge, never refunded for reinforcements. Refill and cooldown cuts share a clock',()=>{
  const g=board('basic','frostimp')
  g.guard=false
  for(let i=1;i<=3;i++){
    promote(g,'basic',i)
    assert.equal(cooldown(g,'basic'),HZ*(i>=3?2.5:5))
  }
  g.z.cd.basic=1000;promote(g,'basic',4)
  const deploy=()=>act(g,'z',{kind:'play',id:'basic',x:7,y:2})
  const bank=g.z.money
  for(let i=2;i>=0;i--){
    assert.equal(deploy(),'')
    assert.equal(g.z.resupply.count,i)
    assert.equal(g.z.money,bank-CARDS.basic.cost*(3-i))
  }
  assert.match(priceError(g,'z','basic'),/冷却/)
  g.tick=29;stockCut(g,g.z,20)
  assert.equal(g.z.resupply.count,0)
  g.tick=30;stockReady(g)
  assert.equal(g.z.resupply.count,1)
  assert.equal(deploy(),'')
  g.tick=79;stockReady(g);assert.equal(g.z.resupply.count,0)
  g.tick=80;stockReady(g);assert.equal(g.z.resupply.count,1)
  const cash=g.z.money
  defeat(g,g.units[0],'p','direct')
  assert.equal(g.z.money,cash+25)
  defeat(g,newZ(g,'basic',4),'p','direct')
  assert.equal(g.z.money,cash+25)
  promote(g,'frostimp',2)
  assert.equal(cooldown(g,'frostimp'),25*HZ)
})

test('Bucket aura is local, persists without headgear, never protects itself, and uses highest rank only',()=>{
  for(const [rank,hit] of [[1,90],[2,80],[3,60],[4,40]]){
    const g=board(),u=newZ(g,'clockbucket',rank),v=newZ(g,'basic',4,5,1)
    u.armor=0
    assert.equal(wound(g,u,100,'p'),100)
    newZ(g,'clockbucket',1,5,1)
    assert.equal(wound(g,v,100,'p'),hit)
    u.hp=0
    assert.equal(wound(g,v,100,'p'),90)
    v.y=4
    assert.equal(wound(g,v,100,'p'),100)
  }
})
test('Door changes ownership and reverses a flat projectile exactly once. Armor loss disables reflection only',()=>{
  for(const [rank,rate] of [[1,1.1],[2,1.2],[3,1.4],[4,1.7]]){
    const g=board(),door=newZ(g,'clockdoor',rank,3),p=newZ(g,'pea',0,1)
    const a=door.hp,b=p.hp
    fire(g,p)
    let reversed=false
    for(let i=0;i<24;i++){
      projectileTurn(g);g.tick++
      if(g.shots[0]?.doorShot){
        reversed=true
        assert.equal(g.shots[0].side,'z')
        assert.ok(g.shots[0].dx<0)
      }
    }
    assert(reversed)
    assert.equal(door.hp,a)
    assert.equal(p.hp,b-CARDS.pea.damage)
    assert.equal(g.shots.length,0)
    door.armor=0
    assert.equal(tierSpeed(g,door),rate)
    fire(g,p)
    for(let i=0;i<24;i++){projectileTurn(g);g.tick++}
    assert(door.hp<a)
  }
})

test('Spring opens at five times speed. It charges during sprint and never multiplies its own burst',()=>{
  for(const [rank,cycle] of [[1,100],[2,80],[3,60],[4,50]]){
    const g=board('mainspring')
    promote(g,'mainspring',rank)
    const u=newZ(g,'mainspring',rank)
    zombieFieldTick(g);assert.equal(actionRate(g,u),5)
    to(g,39);assert.equal(actionRate(g,u),5)
    to(g,40);assert.equal(actionRate(g,u),1)
    to(g,cycle);assert.equal(actionRate(g,u),5)
  }
  const g=board('mainspring')
  promote(g,'mainspring',4)
  g.tick=120*HZ
  const u=newZ(g,'mainspring',4)
  zombieFieldTick(g)
  to(g,g.tick+25)
  assert.equal(u.sprint,40)
  assert.equal(actionRate(g,u),5)
  assert.equal(g.events.filter(v=>v.kind==='wind').length,2)
})
test('Watch pulses at exact deadlines, recovers without lowering health, and revives a given line only once',()=>{
  for(const [rank,times] of [[1,[0,100]],[2,[0,50,100]],[3,[0,50,100]],[4,[0,50,100,150,200]]]){
    const g=board('pocketwatch'),v=newZ(g,'basic',1)
    v.hp=40
    zombieFieldTick(g)
    to(g,81)
    v.hp=200
    const u=newZ(g,'pocketwatch',rank)
    zombieFieldTick(g)
    assert.equal(v.hp,200)
    if(rank===1)to(g,u.born+60)
    defeat(g,v,'p','direct')
    to(g,u.born+times[1])
    const clone=g.units.find(a=>a.line===v.uid)
    assert(clone)
    defeat(g,clone,'p','direct')
    to(g,u.born+255)
    assert.equal(rewindCount(g),times.length)
    assert.deepEqual(g.events.filter(v=>v.kind==='rewind').map(v=>v.t-u.born),times)
    assert.equal(g.units.filter(a=>a.line===v.uid).length,1)
  }
})
test('Third and fourth watches use the longer history and their own horizontal and vertical bounds',()=>{
  for(const rank of [1,2,3,4]){
    const g=board('pocketwatch')
    for(const [x,y] of [[6,2],[4,2],[6,4]])newZ(g,'basic',1,x,y)
    zombieFieldTick(g)
    for(const v of g.units)defeat(g,v,'p','direct')
    g.tick=4*HZ
    newZ(g,'pocketwatch',rank);zombieFieldTick(g)
    assert.equal(g.units.filter(v=>v.line).length,[0,0,0,2,3][rank])
  }
})
test('Restorer grants timed immunity only while alive. Clocks retain their own speed pulse on save and after caster death',()=>{
  for(const [rank,inv] of [[1,10],[2,16],[3,26],[4,40]]){
    const g=board(),u=newZ(g,'restorer',rank),v=newZ(g,'basic'),p=newZ(g,'pea')
    zombieFieldTick(g)
    assert.equal(actionRate(g,v),rank===4?3:2)
    assert.equal(!!g.units.find(a=>a.key==='standingclock'),rank>=3)
    to(g,59);assert(!v.inv)
    to(g,60)
    assert.equal(v.inv,60+inv)
    assert(!p.inv)
    assert.equal(wound(g,v,100,'p'),0)
    defeat(g,u,'p','direct')
    const copy=JSON.parse(JSON.stringify(g))
    to(copy,241)
    const live=copy.units.find(a=>a.uid===v.uid)
    assert.equal(actionRate(copy,live),rank===4?3:rank===3?2:1)
    assert.equal(live.inv,60+inv)
  }
})
test('Regulator maximizes distinct active targets. The cast can be interrupted before release only',()=>{
  const create=()=>{
    const g=board()
    newZ(g,'pea',0,5,0);newZ(g,'pea',0,5,1);newZ(g,'pea',0,4,0);newZ(g,'sun',0,0,4)
    const u=newZ(g,'regulator',3)
    zombieFieldTick(g)
    return [g,u]
  }
  const [g,u]=create()
  assert.equal(u.dialCast.targets.length,2)
  const [a,b]=u.dialCast.targets
  assert(a.x>=4&&a.y<=1)
  assert(b.x<=1&&b.y>=3)
  to(g,5)
  defeat(g,u,'p','direct')
  const shots=g.jobs.filter(v=>v.kind==='dial')
  assert.equal(shots.length,2)
  g.tick=15
  for(const shot of shots)dialImpact(g,shot)
  for(const p of g.units.filter(v=>v.type==='p'))assert.equal(p.clockStop,55)
  const [h,w]=create()
  w.stun=10
  to(h,20)
  assert(!h.jobs.some(v=>v.kind==='dial'))
})
test('World dial stops all rows for 3 s then linearly recovers over 2 s, no overlap or shot recall',()=>{
  const g=board(),p=newZ(g,'pea',0,0,4),s=newZ(g,'sun',0,4,2)
  p.cd=s.cd=100;fire(g,p)
  dialImpact(g,{x:4,y:2,rank:4});dialImpact(g,{x:4,y:2,rank:4})
  assert.equal(s.cd,101)
  assert.equal(p.clockStop,60)
  assert.equal(s.clockSlow,100)
  assert.equal(g.shots.length,1)
  to(g,59);assert.equal(s.cd,160)
  to(g,100);assert.equal(s.cd,178)
})
