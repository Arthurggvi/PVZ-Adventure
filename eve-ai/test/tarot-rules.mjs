// Run with node test/tarot-rules.mjs. These check protocol boundaries and
// exact effect arithmetic. No bots, sockets, account state or simulated wins.
import assert from 'node:assert/strict'
import {act, advance, createMatch, recommend, recommendBan, banError, pickError, SHOW_SECONDS} from '../shared/match.js'
import {CARDS, slots, TARGET_HP, TICK_RATE as Hz} from '../shared/cards.js'
import {setupField, cooldown, priceError, spotError} from '../shared/battle.js'
import {carts} from '../shared/mowers.js'
import {summoned, wound, target, vanish} from '../shared/field.js'
import {GUARD_INCOME} from '../shared/pace.js'
import {TAROTS, JUSTICE_SECONDS, price, publicGame, tarotTick, tarotPaid} from '../shared/tarot.js'
import {starsFor, useStar, available, BISHOP, PAWN, KNIGHT} from '../shared/chess.js'
import {fire, projectileTurn} from '../shared/plant-flight.js'

const next=g=>advance(g,g.until-g.tick)
function accept(g,side,cmd){
  assert.equal(act(g,side,cmd),'',JSON.stringify(cmd))
}
function firstBan(p,z){
  const g=createMatch('tarot harness')
  for(const [s,id] of [['p',p],['z',z]]){
    g[s].offers=[id,...TAROTS.filter(k=>k!==id).slice(0,2)]
    accept(g,s,{kind:'tarot',id})
  }
  next(g)
  assert.equal(g.turn,'z')
  return g
}
function draft(g,n){
  for(let i=0;i<n;i++){
    const kind=g.draftAction
    const id=(kind==='ban'?recommendBan:recommend)(g,g.turn)
    accept(g,g.turn,{kind,id})
  }
}
function field(p,z,first='pea',second='basic'){
  const g=createMatch('effects',{tarot:false})
  g.p.tarot=p;g.z.tarot=z;g.phase='battle';g.turn='';g.until=0
  g.p.deck.push(first,'nut','cabbage','repeat','snow','corn')
  g.z.deck.push(second,'imp','cone','pole','giant','dancer')
  setupField(g)
  assert.equal(g.p.money,100)
  assert.equal(g.z.money,100)
  g.units.length=0
  return g
}

// No secret travels in the opponent's state, including a spectator reconnect.
{
  assert.equal(publicGame(null,'p'),null)
  const g=createMatch(100,{privateSeed:'private-a'})
  const h=createMatch(100,{privateSeed:'private-b'})
  assert.equal(g.rng,h.rng)
  assert.notDeepEqual(g.p.offers,h.p.offers)
  assert.equal(g.phase,'tarot')
  for(const s of ['p','z']){
    assert.equal(new Set(g[s].offers).size,3)
    assert.ok(g[s].offers.every(k=>TAROTS.includes(k)))
  }
  const id=g.p.offers[1]
  assert.ok(act(g,'p',{kind:'tarot',id:'bogus'}))
  assert.ok(act(g,'viewer',{kind:'tarot',id}))
  accept(g,'p',{kind:'tarot',id})
  assert.ok(act(g,'p',{kind:'tarot',id:g.p.offers[0]}))
  assert.equal(publicGame(g,'p').p.tarot,id)
  const observer=structuredClone(publicGame(g,'z'))
  assert.equal(observer.p.tarot,'')
  assert.equal(observer.p.locked,true)
  assert.deepEqual(observer.p.offers,[])
  assert.deepEqual(publicGame(g,null).z.offers,[])
  next(observer)
  assert.equal(observer.phase,'tarot')
  next(g)
  assert.equal(g.z.tarot,g.z.offers[0])
  assert.equal(publicGame(g,null).p.tarot,id)
  assert.equal(g.until-g.tick,Hz*SHOW_SECONDS)
  next(g)
  assert.equal(g.draftAction,'ban')
  assert.deepEqual(g.p.offers,[])
  assert.equal(createMatch(1,{fixed:true}).draftAction,'pick')
  assert.equal(createMatch(1,{legacyDraft:true}).phase,'draft')
}

// A pair of Worlds shares one secret window, not two consecutive turns.
{
  const g=firstBan('world','world')
  draft(g,4)
  assert.equal(g.draftAction,'world')
  assert.equal(slots(g,'p'),10)
  const one=recommend(g,'p')
  assert.ok(act(g,'p',{kind:'world',ids:[one,one]}))
  assert.deepEqual(g.p.reserve,[])
  accept(g,'p',{kind:'pick',id:one})
  assert.ok(pickError(g,'p',one))
  const spectator=structuredClone(publicGame(g,null))
  assert.equal(spectator.p.reserved,1)
  assert.deepEqual(spectator.p.reserve,[])
  next(spectator)
  assert.equal(spectator.draftAction,'world')
  const replay=JSON.parse(JSON.stringify(g))
  next(g);next(replay)
  assert.deepEqual(g,replay)
  assert.equal(g.turn,'z')
  assert.equal(g.p.deck[1],one)
  assert.equal(g.z.deck.length,4)
  draft(g,6)
  assert.equal(g.draftAction,'ban')
  assert.ok(banError(g,'z',one))
  draft(g,10)
  assert.equal(g.phase,'ready')
  assert.equal(g.z.bans.length,4)
  assert.equal(g.p.bans.length,4)
  assert.equal(g.p.deck.length,10)
  assert.equal(new Set(g.z.deck).size,10)
}
for(const s of ['p','z']){
  const g=firstBan(s==='p'?'world':'death',s==='z'?'world':'sun')
  draft(g,4)
  const other=s==='p'?'z':'p'
  assert.ok(act(g,other,{kind:'pick',id:'basic'}))
  const sim=structuredClone(g)
  for(let i=0;i<3;i++)sim[s].reserve.push(recommend(sim,s))
  accept(g,s,{kind:'world',ids:sim[s].reserve})
  assert.equal(g.turn,'z')
  draft(g,16)
  assert.equal(g.phase,'ready')
  assert.equal(g[other].deck.length,7)
  assert.equal(g[s].deck.length,10)
}

// Only successful paid plays change a slot or price.
{
  const g=field('sun','tower')
  accept(g,'p',{kind:'play',id:'sun',x:0,y:0})
  assert.equal(price(g,'p','pea'),CARDS.pea.cost-4)
  g.p.money=price(g,'p','pea')
  assert.ok(act(g,'p',{kind:'play',id:'pea',x:0,y:0}))
  assert.equal(price(g,'p','pea'),CARDS.pea.cost-4)
  accept(g,'p',{kind:'play',id:'pea',x:1,y:0})
  assert.equal(g.p.money,0)
  assert.equal(price(g,'p','pea'),CARDS.pea.cost)
  assert.equal(price(g,'p','nut'),CARDS.nut.cost-8)
  assert.equal(g.p.stat.spent,CARDS.sun.cost+CARDS.pea.cost-4)
  const top=g.z.top
  assert.ok(!g.z.deck.includes(top))
  accept(g,'z',{kind:'play',id:'grave',x:8,y:0})
  assert.equal(g.z.top,top)
  g.z.cd.basic=0
  const cd=cooldown(g,'basic')
  accept(g,'z',{kind:'play',id:'basic',x:7,y:0})
  assert.equal(g.z.deck[1],top)
  assert.equal(price(g,'z',top),Math.ceil(CARDS[top].cost/2))
  assert.equal(g.z.cd[top],cd)
  assert.ok(!g.z.deck.includes(g.z.top))
  assert.ok(g.units.some(u=>u.key==='basic'))
  assert.ok(priceError(g,'z','basic'))
}

// Sun is symmetric. A rejected command leaves both money and discounts intact.
{
  const g=field('sun','sun')
  accept(g,'z',{kind:'play',id:'grave',x:8,y:0})
  assert.equal(price(g,'z','basic'),21)
  assert.equal(price(g,'p','pea'),50)
  g.z.cd.basic=0
  g.z.money=20
  const deploy={kind:'play',id:'basic',x:7,y:1}
  assert.ok(act(g,'z',deploy))
  assert.equal(g.z.money,20)
  assert.equal(price(g,'z','basic'),21)
  assert.equal(price(g,'z','cone'),46)
  g.z.money=21
  accept(g,'z',deploy)
  assert.equal(g.z.money,0)
  assert.equal(price(g,'z','basic'),25)
  assert.equal(price(g,'z','cone'),42)
  assert.equal(price(g,'z','grave'),46)
  for(let i=0;i<10;i++)tarotPaid(g,'z','basic')
  assert.equal(price(g,'z','cone'),2)
  tarotPaid(g,'z','basic')
  assert.equal(price(g,'z','cone'),0)
  g.z.cd.cone=0
  accept(g,'z',{kind:'play',id:'cone',x:7,y:2})
  assert.equal(g.z.money,0)
  assert.equal(price(g,'z','cone'),50)
  assert.equal(price(g,'z','basic'),21)
  assert.equal(g.z.stat.spent,71)
}

// Front, protection of economy, percentage of remaining flesh, untouched armor.
{
  const g=field('emperor','emperor')
  assert.equal(spotError(g,'p','pea',6,2),'')
  assert.equal(spotError(g,'z','basic',5,2),'')
  assert.ok(spotError(g,'p','sun',6,2))
  assert.ok(spotError(g,'z','grave',5,2))
  accept(g,'p',{kind:'capital',y:0})
  assert.ok(spotError(g,'p','pea',6,2))
  assert.equal(spotError(g,'p','pea',6,0),'')
  assert.ok(act(g,'p',{kind:'capital',y:1}))
  g.p.sealed={at:0,end:100,cores:[{x:6,y:0}]}
  assert.equal(spotError(g,'p','pea',6,0),'') // 老存档的封格已失效
  const u=summoned(g,'bucket',7,1),armor=u.armor,base=u.hp-armor
  u.hp=armor+100
  for(let i=1;i<=7;i++){
    g.tick=30*Hz*i;tarotTick(g)
    assert.equal(u.armor,armor)
    assert.equal(u.hp,armor+100+10*Math.min(i,6))
    assert.equal(u.bodyMax,Math.round(base*(10+Math.min(i,6))/10))
  }
  assert.equal(summoned(g,'bucket',7,2).bodyMax,u.bodyMax)
  accept(g,'p',{kind:'capital',y:1})
}
{
  const g=field('strength','strength','pea','bucket')
  assert.equal(price(g,'p','pea'),2*CARDS.pea.cost)
  assert.equal(price(g,'p','sun'),CARDS.sun.cost)
  assert.equal(cooldown(g,'pea'),Math.ceil(CARDS.pea.cd*Hz*1.75/2))
  assert.equal(g.z.cd.bucket,CARDS.bucket.initial*Hz/2)
  const p=summoned(g,'pea',0,2),z=summoned(g,'bucket',5,2)
  assert.equal(z.hp,CARDS.bucket.armor+2*CARDS.bucket.body)
  assert.equal(wound(g,z,20,'p','direct',p),40)
  target(g,2,20,p)
  assert.equal(g.targets[2],TARGET_HP-40)
}
{
  const g=field('chariot','death')
  const p=summoned(g,'pea',1,0),copy=summoned(g,'pea',0,0)
  for(const k of g.z.deck)g.z.cd[k]=3*Hz
  for(let i=0;i<2;i++){
    const z=summoned(g,'basic',6,0)
    wound(g,z,99999,'p','direct',p)
    wound(g,z,99999,'p','direct',p)
  }
  assert.equal(g.z.money,150)
  assert.ok(Object.values(g.z.cd).every(t=>t===Hz))
  assert.equal(g.p.money,130)
  assert.equal(p.chariotUntil,1.5*Hz)
  assert.equal(copy.chariotUntil,undefined)
  assert.equal(wound(g,p,10,'z'),0)
  g.tick=p.chariotUntil
  assert.equal(wound(g,p,10,'z'),10)
  vanish(g,summoned(g,'basic',7,0))
  assert.equal(g.z.money,150)
}
{
  const g=field('justice','justice')
  g.tick=40
  for(const s of ['p','z']){
    const a=g[s]
    a.cd[a.deck[0]]=0
    a.cd[a.deck[1]]=g.tick+4*Hz
    a.cd[a.deck[2]]=g.tick+20*Hz
    a.cd[a.deck[3]]=g.tick+56*Hz
  }
  const ready=[g.p.ability,g.z.ability]
  target(g,3,TARGET_HP)
  assert.equal(g.targets[3],TARGET_HP)
  assert.deepEqual(g.z.proc,{at:g.tick,n:-20,bonus:100})
  assert.equal(g.z.money,100+GUARD_INCOME+100)
  assert.equal(g.p.money,100)
  assert.equal(g.p.cd[g.p.deck[3]],g.tick+56*Hz)
  target(g,2,TARGET_HP)
  for(const y of [1,3])summoned(g,'basic',-.5,y)
  carts(g)
  for(const s of ['p','z']){
    const a=g[s]
    assert.deepEqual(a.proc,{at:g.tick,n:-40,bonus:200})
    assert.equal(a.money,300+(s==='z'?2*GUARD_INCOME:0))
    assert.equal(a.stat.earned,a.money-100)
    assert.deepEqual(a.deck.slice(0,4).map(k=>a.cd[k]-g.tick),[0,0,0,16*Hz])
  }
  assert.deepEqual([g.p.ability,g.z.ability],ready)
}
{
  const g=field('justice','justice')
  g.guard.z=0 // Now the lost target needs Justice rather than automatic relief.
  assert.equal(JUSTICE_SECONDS,20)
  for(const s of ['p','z'])for(const k of g[s].deck)g[s].cd[k]=24*Hz
  g.tick=1
  summoned(g,'basic',-.5,2)
  carts(g)
  target(g,1,TARGET_HP)
  for(const s of ['p','z'])assert.ok(Object.values(g[s].cd).every(t=>t===4*Hz))
  for(const s of ['p','z']){
    assert.deepEqual(g[s].proc,{at:g.tick,n:-20,bonus:100})
    assert.equal(g[s].money,200)
    assert.equal(g[s].stat.earned,100)
  }
  // Further hits on an empty square are not losses.
  target(g,1,TARGET_HP)
  carts(g)
  assert.equal(g.p.money,200)
  assert.equal(g.z.money,200)
  assert.ok(act(g,'p',{kind:'repair',y:2}))
  g.carts[2]=0;delete g.rollers[2]
  g.tick=60*Hz;tarotTick(g)
  assert.ok(act(g,'p',{kind:'repair',y:1}))
  accept(g,'p',{kind:'repair',y:2})
  accept(g,'z',{kind:'repair',y:1})
  assert.equal(g.p.stat.broken,0)
  assert.equal(g.z.stat.broken,0)
  assert.equal(g.carts[2],1)
  assert.equal(g.targets[1],TARGET_HP)
  assert.equal(g.p.money,200)
  assert.equal(g.z.money,200)
  target(g,1,TARGET_HP)
  assert.equal(g.z.money,300)
  assert.deepEqual(g.z.proc,{at:g.tick,n:-20,bonus:100})
  assert.ok(act(g,'z',{kind:'repair',y:1}))
  g.tick=120*Hz;tarotTick(g)
  accept(g,'z',{kind:'repair',y:1})
}
{
  const g=field('','')
  g.tick=23
  summoned(g,'basic',-.5,1)
  carts(g)
  target(g,1,TARGET_HP)
  assert.equal(g.p.money,100)
  assert.equal(g.z.money,100+GUARD_INCOME)
  assert.ok(!g.p.proc&&!g.z.proc)
}
{
  const g=field('star','')
  advance(g,60*Hz-1)
  assert.equal(starsFor(g,'p').wave,0)
  assert.equal(starsFor(g,'z').wave,0)
  assert.equal(starsFor(g,'p').face.length,0)
  assert.equal(starsFor(g,'z').face.length,0)
  advance(g,1)
  const personal=starsFor(g,'p')
  assert.notEqual(personal,g.star)
  assert.equal(personal.next-g.tick,45*Hz)
  assert.equal(g.star.next-g.tick,45*Hz)
  assert.equal(starsFor(g,'z'),g.star)
  assert.deepEqual(personal.face.slice(0,3),g.star.face)
  assert.equal(new Set(personal.face).size,5)
  assert.equal(g.star.face.length,3)
  personal.face=[BISHOP,KNIGHT,PAWN,0,3]
  accept(g,'p',{kind:'skill',sign:PAWN,wave:personal.wave,key:'pea'})
  assert.equal(g.p.training.until,g.tick+10*Hz)
  assert.equal(available(g,'p',PAWN),false)
  assert.equal(available(g,'p',BISHOP),false)
  advance(g,9*Hz)
  assert.equal(g.p.training.key,'pea')
  assert.equal(available(g,'p',PAWN),false)
  assert.equal(available(g,'p',BISHOP),true)
  assert.equal(available(g,'p',KNIGHT),true)
  advance(g,Hz)
  assert.equal(g.p.levels.pea,1)
  g.tick=g.start+480*Hz
  useStar(g)
  assert.equal(personal.next-g.tick,22.5*Hz)
  assert.equal(g.star.next-g.tick,45*Hz)
}
{
  // A projectile already in flight keeps its original Strength after a dig.
  const g=field('strength','death')
  const p=summoned(g,'pea',1,1),z=summoned(g,'basic',3,1)
  fire(g,p)
  vanish(g,p)
  const restored=JSON.parse(JSON.stringify(g))
  for(const game of [g,restored]){
    while(game.shots.length&&game.tick<40){game.tick++;projectileTurn(game)}
    assert.equal(game.units[1].hp,CARDS.basic.hp-2*CARDS.pea.damage)
  }
  assert.equal(z.hp,restored.units[1].hp)
}
console.log('tarot-rules passed')
