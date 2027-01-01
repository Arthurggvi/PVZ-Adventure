// Targeted decisions only. Every asserted result is settled by the real match.
import assert from 'node:assert/strict'
import {observe,distill,merge,tendency} from '../solo/adapt.js'
import {forecast,funds} from '../solo/finance.js'
import {drop} from '../shared/drops.js'
import {perception} from '../solo/perception.js'
import {CARDS,TICK_RATE} from '../shared/cards.js'
import {createMatch,act,advance} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned,byId,popBalloon} from '../shared/field.js'
import {initZombie} from '../shared/zombie-placement.js'
import {landing} from '../solo/timing.js'
import {decision,player} from '../solo/player.js'
import {ROOK,BISHOP,KNIGHT,KING,PAWN,QUEEN} from '../shared/chess.js'
function zone(face=[ROOK,KNIGHT,KING]){
 const g=createMatch('case',{fixed:true});g.phase='battle';g.start=g.tick=100;setupField(g)
 g.units=[];g.p.money=0;g.z.money=0;g.z.ability=g.p.ability=0;Object.assign(g.star,{face,wave:1,tier:1,next:760})
 const z=(key,x,y)=>{let u=summoned(g,key,x,y);initZombie(g,u,x,y,{});u.born=g.tick;return u}
 const p=(key,x,y)=>summoned(g,key,x,y)
 const brain=side=>({...player(side,3,'demo'),at:0,turn:'battle'})
 return {g,z,p,brain}
}

import {spotError} from '../solo/placement.js'
import {canScreen} from '../solo/interpose.js'
{
 const {g}=zone([])
 g.units=Array.from({length:115},(_,i)=>({uid:i+1,side:'z',type:'z',key:'basic',x:8,y:0,hp:1}))
 g.jobs=Array.from({length:15},()=>({kind:'march'}))
 assert.equal(spotError(g,'z','explorer',6,1),'场上已满')
 g.jobs.pop()
 assert.equal(spotError(g,'z','explorer',6,1),'')
}
const copy=g=>JSON.parse(JSON.stringify(g))
const play=(g,s,c)=>assert.equal(act(g,s,c),'',JSON.stringify(c))
for(const k of ['explorer','jack','parcel']){
  const {g,z,p,brain}=zone()
  const u=z(k,5.7,2),t=p('three',3,1),adjacent=p('cabbage',3,2)
  const pass=copy(g)
  const cmd=decision(g,brain('z'))
  assert.equal(cmd.sign,KNIGHT)
  assert.deepEqual([cmd.uid,cmd.x,cmd.y],[u.uid,4,1])
  play(g,'z',cmd)
  advance(g,97);advance(pass,97)
  assert(byId(pass,t.uid)&&byId(pass,adjacent.uid))
  assert(!byId(g,t.uid))
  if(k!=='explorer')assert(!byId(g,adjacent.uid))
}
for(const kind of ['jack','parcel']){
  const {g,p,brain}=zone()
  g.z.deck.push(kind)
  g.z.cd[kind]=0;g.z.cd.grave=1000;g.z.money=CARDS[kind].cost
  const target=p('nut',3,1),adjacent=p('pea',3,2)
  const b=brain('z'),orders=[]
  while(g.phase==='battle'&&g.tick<440&&byId(g,target.uid)){
    const cmd=decision(g,b)
    if(cmd){play(g,'z',cmd);orders.push(cmd)}
    advance(g,1)
  }
  assert.equal(orders[0].id,kind)
  assert.equal(orders.find(a=>a.kind==='skill')?.sign,KNIGHT)
  advance(g,60) // Parcel's secondary fireworks have their own real delay.
  assert(!byId(g,target.uid)&&!byId(g,adjacent.uid))
}
function ash(kind,evade=false,immune=false){
  const {g,z,brain}=zone([ROOK,QUEEN,KING])
  if(!evade)g.z.usedSigns=1<<QUEEN
  const u=z(kind,3.35,2)
  if(immune){g.z.tarot='chariot';u.chariotUntil=g.tick+29}
  g.p.deck.push('pepper');g.p.cd.pepper=0;g.p.money=125
  play(g,'p',{kind:'play',id:'pepper',x:4,y:2})
  const b=brain('z'),pass=copy(g)
  b.at=g.tick+6
  const cmd=decision(g,b)
  if(cmd)play(g,'z',cmd)
  advance(g,22);advance(pass,22)
  return [cmd?.sign,byId(g,u.uid)?.hp,byId(pass,u.uid)?.hp]
}
assert.deepEqual(ash('football'),[KING,110,undefined])
assert.deepEqual(ash('basic'),[undefined,undefined,undefined])
assert.deepEqual(ash('basic',true),[QUEEN,270,undefined])
assert.deepEqual(ash('basic',true,true),[undefined,270,270])
{
  const {g,z,p,brain}=zone()
  g.carts[1]=0
  z('imp',3.6,2);p('melon',1,4);p('nut',2,2)
  const cmd=decision(g,brain('z'))
  assert.deepEqual([cmd.sign,cmd.x,cmd.y],[KNIGHT,2,1])
  play(g,'z',cmd);advance(g,160)
  assert.equal(g.winner,'z')
}
{
  const {g,z,brain}=zone()
  g.carts[1]=0
  Object.assign(g.p,{money:100,deck:['sun','nut','corn','squash'],cd:{nut:0,corn:0,squash:0,sun:0}})
  const u=z('imp',1.25,1),pass=copy(g)
  play(g,'p',decision(g,brain('p')))
  advance(g,280);advance(pass,280)
  assert.equal(pass.winner,'z')
  assert.equal(g.winner,null)
  assert(!byId(g,u.uid)||byId(g,u.uid).x>=0)
}
{
  const {g,z}=zone()
  Object.assign(g.z,{money:65,deck:['grave','flyer','imp'],cd:{grave:0,flyer:0,imp:0}})
  assert.equal(forecast(g,'z',0).both('flyer','imp'),0)
  g.z.tarot='sun'
  assert.equal(forecast(g,'z',0).both('flyer','imp'),0)
  g.z.money=70
  assert.equal(forecast(g,'z',0).both('flyer','imp'),0)
  g.z.money=71
  assert.equal(forecast(g,'z',0).both('flyer','imp'),1)
  g.z.cd.imp=g.tick+40
  assert.equal(forecast(g,'z',1).both('flyer','imp'),0)
  const crop=z('grave',8,0)
  g.tick+=8*20;crop.cropCount=1
  assert.ok(funds(g,'z',5).mean>funds(g,'p',5).mean+65)
  const u=z('imp',6,3);u.visibleAt=g.tick+4
  assert(!perception(g,'p').units.some(q=>q.uid===u.uid))
  assert(perception(g,'z').units.some(q=>q.uid===u.uid))
  delete u.visibleAt
  u.born=g.tick+11
  assert(!perception(g,'p').units.some(q=>q.uid===u.uid))
  u.born--
  assert(perception(g,'p').units.some(q=>q.uid===u.uid))
}
for(const crowded of [false,true]){
  const {g,z,p,brain}=zone([])
  Object.assign(g.p,{money:100,deck:['sun','nut','corn','bloom','squash'],cd:{sun:0,nut:0,corn:0,bloom:0,squash:0}})
  g.carts[2]=0
  const balloon=z('neonballoon',4.25,2)
  popBalloon(g,balloon)
  if(crowded)for(const y of [0,1,3,4]){
    for(const x of [1,2,3,4,5])p('nut',x,y)
    for(const x of [6,7,8])z('basic',x,y)
  }
  const pass=copy(g),b=brain('p'),c=decision(g,b)
  assert(b.visits>=2)
  assert.deepEqual([c.kind,c.x,c.y],['play',1,2])
  play(g,'p',c)
  advance(g,300);advance(pass,300)
  assert.equal(pass.winner,'z')
  assert.equal(g.winner,null)
  assert(!byId(g,balloon.uid))
}
{
  const {g,z,brain}=zone([])
  Object.assign(g.p,{money:100,deck:['sun','blover','corn','nut'],cd:{sun:0,blover:0,corn:0,nut:0}})
  g.carts[2]=0
  const a=z('balloon',6.6,2),b=z('rocketimp',5.6,1),c=z('basic',3,0)
  const cmd=decision(g,brain('p'))
  assert.equal(cmd.id,'blover')
  play(g,'p',cmd)
  advance(g,21)
  assert(!byId(g,a.uid)&&!byId(g,b.uid)&&byId(g,c.uid).x>4)
}
{
  const {g,p}=zone([])
  Object.assign(g.p,{money:25,deck:['sun','coffee','freeze'],cd:{sun:0,freeze:0,coffee:g.tick+70}})
  g.p.levels.freeze=1
  assert.equal(forecast(g,'p',0).freeze,0)
  g.p.cd.coffee=g.tick
  assert.equal(forecast(g,'p',0).freeze,1)
  g.p.cd.freeze=g.tick+880
  assert.equal(forecast(g,'p',0).freeze,0)
  p('freeze',0,1).asleep=true
  assert.equal(forecast(g,'p',0).freeze,1)
}
{
  const {g}=zone()
  const start={kind:'play',id:'jack',x:6,y:1}
  const jump={kind:'skill',sign:KNIGHT,x:4,y:2}
  const h={}
  observe(g,'z',start,h)
  g.tick+=34
  observe(g,'z',jump,h)
  const record=distill(h),habit={}
  assert.deepEqual(record['z.pair.jack'],['s2'])
  assert(!merge([record,record])['z.pair.jack'])
  const table=merge([record,record,record])
  observe(g,'z',start,habit)
  const b={habit,book:{table}}
  const immediate=tendency(g,'z',jump,b)
  g.tick+=111
  assert(tendency(g,'z',jump,b)<immediate)
}
{
  const {g,z,p,brain}=zone([KNIGHT])
  g.p.stat.broken=2
  g.targets=[0,40,200,0,200]
  const stone=z('grave',8,0)
  p('pea',1,1)
  const pass=copy(g),cmd=decision(g,brain('z'))
  assert.deepEqual([cmd.uid,cmd.x,cmd.y],[stone.uid,6,1])
  play(g,'z',cmd);advance(g,185);advance(pass,185)
  assert.equal(pass.winner,'p')
  assert.equal(g.winner,null)
}
for(const x of [2.65,3.1]){
  const {g,p,z,brain}=zone([KNIGHT])
  g.carts[1]=0
  const u=p('sun',0,0)
  z('imp',x,1)
  const b=brain('p'),pass=copy(g)
  const direct={kind:'skill',wave:1,uid:u.uid,sign:KNIGHT,x:2,y:1}
  const cmd=landing(g,b,[],direct)
  assert.equal(!!cmd,x===3.1)
  if(x===3.1){
    play(g,'p',decision(g,b))
    advance(g,183);advance(pass,183)
    assert.equal(pass.winner,'z')
    assert.equal(g.winner,null)
  }else{
    play(pass,'p',direct);advance(pass,18)
    assert.equal(pass.p.stat.steps,0)
    assert(pass.events.some(v=>v.kind==='denied'))
  }
}
{
  // Enough for a pea right now. A token is already in flight and a pepper
  // will come up in 1.4 s. Preserve the 100 instead of losing the open lane.
  const {g,z,brain}=zone([])
  const b=brain('p')
  b.began=true;b.reconsider=1e4
  g.carts[1]=0
  const air=z('balloon',3,1)
  Object.assign(g.p,{money:100,deck:['sun','pea','pepper','nut'],cd:{sun:0,pea:0,pepper:g.tick+28,nut:0}})
  drop(g,'p',25,0,3)
  const pass=copy(g)
  let defence
  for(let i=0;i<45;i++){
    const cmd=decision(g,b)
    if(cmd){defence={i,...cmd};play(g,'p',cmd);break}
    advance(g)
  }
  assert(defence.i>=28&&defence.i<=35)
  assert.equal(defence.id,'pepper')
  assert.equal(defence.y,1)
  advance(g,265);advance(pass,265)
  assert.equal(pass.winner,'z')
  assert.equal(g.winner,null)
  assert(!byId(g,air.uid))
}
{
  // Real stalemate pattern: multiple flags in the field feed Death while
  // overlapping snapdragons eliminate troops at the board edge.
  const {g,z,p,brain}=zone([ROOK,KNIGHT,PAWN])
  Object.assign(g.z,{tarot:'death',money:800,deck:['grave','flag','paper','imp'],cd:{flag:0,paper:0,imp:0,grave:0}})
  g.z.stat.byCard.flag=10
  g.carts[3]=0
  for(let y=0;y<5;y++){
    for(let x=3;x<6;x++)p('snap',x,y).level=2
    for(let j=0;j<8;j++)z('basic',8.62,y).army=1
  }
  const b=brain('z')
  const moves=[]
  for(let i=0;i<16;i++){
    const c=decision(g,b)
    if(c){play(g,'z',c);moves.push(c)}
    advance(g)
  }
  assert.equal(moves[0].sign,PAWN)
  assert.equal(g.z.training.key,'flag')
  assert.equal(g.z.training.until-g.z.training.from,10*TICK_RATE)
  assert(moves.some(c=>c.x===6&&c.y===3))
  assert(!moves.some(c=>c.id==='flag'))
}
console.log('PASS stalled waves: legal flag upgrade plus front-line deployment')
console.log('PASS reserve air defence before pepper cools down and a token lands')
console.log('PASS knight torch/box/parcel, ash shield/escape/immunity, lethal & defence, pair cost/CD, visible information')

{
  // The fifth piece belongs to a faster, private Star wave. When the four
  // others are already spent, the ash counter must still find King on time.
  const {g,z,brain}=zone([ROOK,KNIGHT,PAWN])
  const face=[BISHOP,QUEEN,PAWN,KNIGHT,KING]
  g.z.tarot='star'
  g.z.stars={...g.star,wave:3,face,next:g.tick+331}
  g.z.usedSigns=face.slice(0,4).reduce((n,k)=>n|(1<<k),0)
  g.z.chosen=KNIGHT
  g.z.money=100 // reserve just enough for the fifth piece
  const v=z('football',3.35,2)
  g.p.deck.push('pepper');g.p.cd.pepper=0;g.p.money=125
  play(g,'p',{kind:'play',id:'pepper',x:4,y:2})
  const b=brain('z')
  b.at=g.tick+6
  const cmd=decision(g,b)
  assert.equal(cmd.sign,KING)
  assert.equal(cmd.wave,3)
  play(g,'z',cmd)
  advance(g,22)
  assert.equal(byId(g,v.uid).hp,110)
  assert.equal(g.z.ability,g.z.stars.next)
}
console.log('PASS five-sign Star: final King on an independent wave counters pepper')

{
  // The card clock is independent of the skill clock. We already consumed our
  // only skill. A wall still saves a ripe farm and an upgradable gun from Rook.
  const {g,p,z,brain}=zone()
  const farm=p('sun',0,2),gun=p('melon',1,2),ram=z('football',7,2)
  farm.cd=500
  g.p.ability=g.star.next;g.p.chosen=KNIGHT
  g.p.money=75;g.p.deck.push('endurian');g.p.cd.endurian=0
  play(g,'z',{kind:'skill',sign:ROOK,wave:1,uid:ram.uid})
  const none=copy(g),limited=copy(g)
  limited.spar={bot:'p',delay:60,income:100,style:'auto'};limited.p.nextPlay=g.tick+29
  const blocked=brain('p');blocked.at=g.tick+10
  assert.equal(decision(limited,blocked),null)
  const b=brain('p');b.at=g.tick+7
  const cmd=decision(g,b)
  assert.equal(cmd?.id,'endurian')
  assert.equal(cmd.y,ram.y);assert(cmd.x>gun.x&&cmd.x<ram.x)
  play(g,'p',cmd);assert.equal(g.p.money,0)
  advance(g,25);advance(none,25)
  assert(byId(g,farm.uid)&&byId(g,gun.uid))
  assert(!byId(none,farm.uid)&&!byId(none,gun.uid))
}
{
  const {g,p,z,brain}=zone([BISHOP,KNIGHT,PAWN])
  const v=p('melon',2,1)
  g.p.ability=g.star.next;g.p.chosen=PAWN
  g.p.money=100;g.p.deck.push('pumpkin');g.p.cd.pumpkin=0
  play(g,'z',{kind:'skill',sign:BISHOP,wave:1,uid:z('basic',6,1).uid,x:4,y:3})
  const none=copy(g)
  assert.equal(canScreen(none,'p'),false)
  g.p.levels.pumpkin=3
  assert.equal(canScreen(g,'p'),true)
  const cmd=decision(g,brain('p'))
  assert.equal(cmd?.id,'pumpkin')
  play(g,'p',cmd)
  advance(g,20);advance(none,20)
  assert(byId(g,v.uid)?.shell>0&&!(v.stun>g.tick))
  assert(byId(none,v.uid)?.stun>none.tick)
  assert.equal(byId(none,v.uid).hp,v.hp)
}
console.log('PASS reserve a wall against Rook and only an immune shell against Bishop after using a piece, respect custom delays')

import {inspect} from '../solo/board.js'
import {cleanseWindow} from '../solo/interpose.js'
import {firstPurchase} from '../solo/investment.js'
{
  const {g,p,z}=zone([BISHOP,KNIGHT,KING])
  const v=p('melon',2,1)
  const w=p('sun',3,2)
  const pivot=p('sun',2,2)
  const cmd={kind:'skill',uid:pivot.uid,sign:KING,wave:1}
  const rank=()=>{
    const a={score:172,cmd}
    cleanseWindow(g,'p',inspect(g),[a])
    return a.score
  }
  play(g,'z',{kind:'skill',sign:BISHOP,wave:1,uid:z('basic',6,1).uid,x:4,y:3})
  assert.equal(rank(),0)
  advance(g,14)
  assert.equal(rank(),0,'ward resolves before binding on ties')
  advance(g,2)
  assert.ok(rank()>172,'ward will cleanse after binding')
  play(g,'p',cmd)
  advance(g,2)
  assert.ok(v.stun>g.tick&&w.stun>g.tick)
  advance(g,2)
  assert.ok(!(v.stun>g.tick)&&!(w.stun>g.tick))
}
{
  const {g,p}=zone([])
  g.tick+=30*20
  for(const y of [0,1,2])p('sun',0,y)
  p('pea',1,2)
  Object.assign(g.p,{money:125,deck:['sun','pea','three'],cd:{three:0,pea:0,sun:0}})
  const board=inspect(g)
  const rank=(mean,threat=100,style='auto')=>{
    const a={score:100,cmd:{kind:'play',id:'pea',x:1,y:4}}
    firstPurchase(g,'p',{...board,threat},[a],{style,at:()=>({mean})},{max:()=>0,cut:false,ash:0,surge:0})
    return a.score
  }
  assert.equal(rank(180),18,'pass on optional purchase that would strand Threepeater')
  assert.equal(rank(159),100,'do not wait forever for unfunded purchases')
  assert.equal(rank(260),100,'income can fund both')
  assert.equal(rank(180,6),100,'defence first')
  assert.equal(rank(180,100,'rush'),100,'respect forced rush')
}
console.log('PASS timed cleanse and affordable first purchase without overriding a defence')

{
  const {g,p,z,brain}=zone([BISHOP,KING,PAWN])
  const a=p('melon',2,1),v=p('three',3,2)
  p('sun',2,2)
  const bot=brain('p')
  // Normal tactical deliberation is not due for another two seconds.
  bot.at=g.tick+40
  const cast={kind:'skill',sign:BISHOP,wave:1,uid:z('basic',6,1).uid,x:4,y:3}
  play(g,'z',cast)
  // One tick after the tell a simultaneous contest is no longer possible.
  advance(g,1)
  for(let i=1;i<15;i++){
    assert.ok(!decision(g,bot),'premature response to judgement at '+i)
    advance(g,1)
  }
  const response=decision(g,bot)
  assert.equal(response?.sign,KING)
  assert.ok(!response.partner)
  play(g,'p',response)
  advance(g,3)
  assert.ok(a.stun>g.tick&&v.stun>g.tick)
  advance(g,1)
  assert.ok(!a.stun&&!v.stun)
}
console.log('PASS second alert times King after Bishop even between plans')

import {harvestCS,windowCS,sampleDelay,watchCrops} from '../solo/cadence.js'
{
  const {g,p,z}=zone([BISHOP,KING,PAWN])
  const a=p('sun',2,1)
  a.cd=g.tick+210
  a.cropAt=g.tick
  a.cropCount=1
  play(g,'z',{kind:'skill',sign:BISHOP,wave:1,uid:z('basic',6,1).uid,x:4,y:3})
  advance(g,17)
  const clock=windowCS(g,a)
  const sampled=sampleDelay(g,a,93)
  advance(g,1)
  assert.deepEqual(harvestCS(g,a,true),clock)
  assert.deepEqual(harvestCS(g,a),clock.map(n=>n+795))
  assert.equal(sampleDelay(g,a,93),sampled)
  assert.ok(funds(g,'p',13).mean<funds(g,'p',13,null,false).mean)
  advance(g,60)
  assert.deepEqual(harvestCS(g,a),clock.map(n=>n+495))
  assert.equal(sampleDelay(g,a,93),sampled)
  const bot=player('z',3,'pause')
  const seen=()=>byId(watchCrops(perception(g,'z'),bot),a.uid)
  assert.deepEqual(harvestCS(g,seen()),harvestCS(g,a))
  assert.equal(a.pauseTicks,undefined)
  const before=funds(g,'p',12)
  a.cd+=1000
  assert.deepEqual(funds(g,'p',12),before,'forecast must ignore the private harvest clock')
  advance(g,100)
  assert.ok(!g.z.holdMarks)
  assert.deepEqual(harvestCS(g,seen()),clock.map(n=>n-5),'release cannot bring paused income forward')
  a.cropAt=g.tick
  a.cropCount++
  assert.deepEqual(harvestCS(g,seen()),windowCS(g,a))
  assert.equal(bot.cropStops.size,0)
}
console.log('PASS restraint delays income without double pausing a projected harvest')
