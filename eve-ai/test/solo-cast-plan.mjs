import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch,act,advance} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {byId,summoned} from '../shared/field.js'
import {initZombie} from '../shared/zombie-placement.js'
import {TALENTS,ROOK,BISHOP,KNIGHT,QUEEN,KING,PAWN,bishopHits} from '../shared/chess.js'
import {TICK_RATE as H} from '../shared/cards.js'
import {decision,player} from '../solo/player.js'
import {inspect} from '../solo/board.js'
import {castPlan} from '../solo/cast-plan.js'

function zone(face=[ROOK,KNIGHT,KING],multi=false){
 const g=createMatch('window',{fixed:true})
 g.phase='battle';g.start=g.tick=100;setupField(g)
 advance(g,60*H);g.units=[];g.p.money=0;g.z.money=0;g.z.ability=g.p.ability=g.tick
 Object.assign(g.star,{face,wave:1,tier:1,at:g.tick,next:g.tick+30*H})
 if(multi){
  g.z.tarot='star'
  g.z.stars={...g.star,face:[...face,face[0]^1,face[1]^1],next:g.tick+24*H}
 }
 const z=(key,x,y)=>{const u=summoned(g,key,x,y);initZombie(g,u,x,y,{});u.born=g.tick;return u}
 const p=(key,x,y)=>summoned(g,key,x,y)
 const b={...player('p',3,'case'),at:0,turn:'battle',began:true,nextReview:g.tick+400,reconsider:g.tick+400}
 const go=(s,cmd)=>assert.equal(act(g,s,cmd),'',JSON.stringify(cmd))
 return {g,z,p,b,go}
}
const skill=(sign,more)=>({kind:'skill',sign,wave:1,...more})
test('use an unmarked launcher for a cannon that clears the grave',()=>{
 const {g,z,p,b,go}=zone([ROOK,QUEEN,PAWN],true)
 // The shot used to threaten a full 200 HP flag. Preserve its actual
 // finishing window on an already damaged late-game flag.
 g.targets[1]=200
 const gun=p('repeat',0,1),helper=p('sun',1,1),stone=z('grave',6,1)
 const caster=z('basic',6,1)
 go('z',skill(BISHOP,{uid:caster.uid,x:3,y:4}))
 advance(g)
 const bad=structuredClone(g)
 const list=[{score:300,cmd:skill(ROOK,{uid:gun.uid})},{score:160,cmd:skill(ROOK,{uid:helper.uid})}]
 castPlan(g,inspect(g),list)
 assert.equal(list[0]?.cmd.uid,helper.uid)
 const q=decision(g,b)
 assert.equal(q?.uid,helper.uid)
 go('p',q)
 assert.equal(act(bad,'p',skill(ROOK,{uid:gun.uid})),'')
 advance(g,TALENTS[ROOK].wind);advance(bad,TALENTS[ROOK].wind)
 assert.equal(g.p.stat.steps,1)
 assert.equal(bad.p.stat.steps,0)
 assert(byId(bad,stone.uid)&&!byId(g,stone.uid))
})

for(const sign of [ROOK,BISHOP])test('guard the declared knight landing with '+TALENTS[sign].name,()=>{
 const {g,p,z,b,go}=zone([sign,QUEEN,PAWN],true)
 g.carts[1]=0
 const u=z('explorer',3.8,2)
 const guard=p('sun',0,1)
 go('z',skill(KNIGHT,{uid:u.uid,x:2,y:1}))
 const bad=structuredClone(g)
 const q=decision(g,b)
 assert.equal(q?.sign,sign)
 if(sign===BISHOP)assert(bishopHits(guard.x,guard.y,q.x,q.y,2,1))
 go('p',q)
 advance(g,16*H);advance(bad,16*H)
 assert.equal(bad.winner,'z')
 assert.equal(g.winner,null)
 if(sign===ROOK)assert(!byId(g,u.uid))
})

test('keep the king until the tick after a hostile multi-cast restraint',()=>{
 const {g,p,z,b,go}=zone([BISHOP,KNIGHT,KING],true)
 const a=p('melon',2,1),v=p('three',3,2),pivot=p('sun',2,2)
 const caster=z('basic',6,1)
 const first=decision(g,b)
 assert.equal(first,null)
 go('z',skill(BISHOP,{uid:caster.uid,x:4,y:3}))
 advance(g)
 for(let i=1;i<15;i++){
   const q=decision(g,b)
   assert(!q,'early '+JSON.stringify(q))
   advance(g)
 }
 const q=decision(g,b)
 assert.equal(q?.sign,KING)
 go('p',q)
 advance(g,3)
 assert(a.stun>g.tick&&v.stun>g.tick&&!(pivot.stun>g.tick))
 advance(g)
 assert(!a.stun&&!v.stun)
})

test('open the winning battery instead of a more crowded idle file',()=>{
 const {g,p,z,b,go}=zone([ROOK,KNIGHT,PAWN])
 g.p.stat.broken=2;g.targets=[60,200,200,0,0]
 const gun=p('repeat',0,0);p('sun',1,0)
 z('grave',6,0);z('grave',7,0)
 const other=p('sun',0,2)
 for(let x=6;x<=8;x++)z('grave',x,2)
 const bad=structuredClone(g)
 const list=[{score:300,cmd:skill(ROOK,{uid:other.uid})},{score:120,cmd:skill(ROOK,{uid:gun.uid})}]
 castPlan(g,inspect(g),list)
 assert.equal(list[0]?.cmd.uid,gun.uid)
 const q=decision(g,b)
 assert.equal(byId(g,q.uid)?.y,0)
 go('p',q);assert.equal(act(bad,'p',skill(ROOK,{uid:other.uid})),'')
 advance(g,8*H);advance(bad,8*H)
 assert.equal(g.winner,'p')
 assert.equal(bad.winner,null)
})

test('finish the exposed runner using the knight follow-up',()=>{
 const {g,p,z,b,go}=zone([ROOK,KNIGHT,PAWN])
 g.carts[3]=0
 const knight=p('sun',0,2)
 const runner=z('sledmate',3.3,3)
 const heavy=z('football',4.3,2)
 go('p',skill(KNIGHT,{uid:knight.uid,x:2,y:1}))
 advance(g,TALENTS[KNIGHT].wind)
 assert(g.p.strike)
 const bad=structuredClone(g)
 const q=decision(g,b)
 assert.equal(q?.follow,'strike')
 assert.equal(q.uid,runner.uid)
 go('p',q)
 assert(!byId(g,runner.uid))
 assert.equal(act(bad,'p',{...q,uid:heavy.uid}),'')
 advance(g,14*H)
 advance(bad,14*H)
 assert.equal(bad.winner,'z')
 assert.equal(g.winner,null)
})

// The opposing queen is moving a grave into a currently unobstructed
// winning file. Fire into the empty row in time for the announced block.
test('clear a grave being moved onto the winning file',()=>{
 const {g,p,z,b,go}=zone([ROOK,KNIGHT,KING],true)
 g.p.stat.broken=2
 g.targets=[60,200,200,0,0]
 p('repeat',0,0)
 const stone=z('grave',7,1)
 go('z',skill(QUEEN,{uid:stone.uid,x:7,y:0}))
 const bad=structuredClone(g)
 const q=decision(g,b)
 assert.equal(q?.sign,ROOK)
 go('p',q)
 advance(g,8*H)
 advance(bad,8*H)
 assert(!byId(g,stone.uid)&&byId(bad,stone.uid))
 assert.equal(g.winner,'p')
 assert.equal(bad.winner,null)
})

// Movement resolves before a tied verdict. Keep a successful escape.
test('keep a tied knight escape',()=>{
 const {g,p,z,go}=zone([ROOK,KNIGHT,PAWN],true)
 const unit=p('corn',0,1)
 go('z',skill(BISHOP,{uid:z('basic',6,1).uid,x:3,y:4}))
 const escape=skill(KNIGHT,{uid:unit.uid,x:2,y:2})
 const list=[{score:90,cmd:escape}]
 castPlan(g,inspect(g),list)
 assert.equal(list[0]?.cmd,escape)
 go('p',escape)
 advance(g,TALENTS[KNIGHT].wind)
 assert.equal(unit.y,2)
 assert(!(unit.stun>g.tick))
})

// The plan sees only the public board. It cannot advance either clock or
// change a normal card's score while screening a doomed cannon.
test('use only the public position and preserve ordinary card bids',()=>{
 const {g,p,z,go}=zone([ROOK,QUEEN,PAWN],true)
 const source=p('sun',0,1)
 z('grave',7,1)
 go('z',skill(BISHOP,{uid:z('basic',6,1).uid,x:3,y:4}))
 const play={score:50,cmd:{kind:'play',id:'sun',x:1,y:2}}
 g.p.money=100
 g.p.deck.push('sun')
 g.p.cd.sun=0
 assert.equal(act(structuredClone(g),'p',play.cmd),'')
 const original=structuredClone(play)
 const list=[{score:200,cmd:skill(ROOK,{uid:source.uid})},play]
 const board=inspect(g)
 const deny=(obj,keys)=>{
  for(const k of keys)Object.defineProperty(obj,k,{get(){assert.fail('private field '+k)}})
 }
 deny(g,['seed','rng','skyCS','botSkyCS'])
 for(const u of g.units)deny(u,['pulseSeed','cropOffset','cd'])
 deny(g.z,['money','cd','reserve','offers','deck'])
 const now=g.tick
 castPlan(g,board,list)
 assert.equal(g.tick,now)
 assert.equal(list.length,1)
 assert.equal(list[0],play)
 assert.deepEqual(play,original)
})

// Do not wait for an optional future answer at an exposed doorway.
test('reply now when the door cannot wait',()=>{
 const {g,p,z}=zone([BISHOP,KNIGHT,KING],true)
 g.carts[2]=0
 const caster=p('sun',3,3)
 z('sledmate',.65,2)
 const cmd=skill(BISHOP,{uid:caster.uid,x:2,y:2})
 const list=[{score:130,cmd}]
 castPlan(g,inspect(g),list)
 assert.deepEqual(list,[{score:130,cmd}])
})

test('reroute the bishop to bind a declared landing',()=>{
 const {g,z,p,go}=zone([BISHOP,QUEEN,PAWN],true)
 g.carts[1]=0
 const u=z('explorer',3.8,2)
 const source=p('sun',0,1)
 go('z',skill(KNIGHT,{uid:u.uid,x:2,y:1}))
 const list=[{score:100,cmd:skill(BISHOP,{uid:source.uid,x:2,y:3})}]
 castPlan(g,inspect(g),list)
 const c=list[0].cmd
 assert.equal(c.uid,source.uid)
 assert(bishopHits(source.x,source.y,c.x,c.y,2,1))
 go('p',c)
 advance(g,TALENTS[BISHOP].wind)
 assert(u.stun>g.tick)
})

test('require enough cannon damage for a declared landing',()=>{
 const {g,p,z,go}=zone([ROOK,QUEEN,PAWN],true)
 g.carts[1]=0
 const u=z('football',3.8,2)
 p('sun',0,1)
 go('z',skill(KNIGHT,{uid:u.uid,x:2,y:1}))
 const list=[]
 castPlan(g,inspect(g),list)
 assert.deepEqual(list,[])
})

test('release the guard once the opposing restraint has been spent',()=>{
 const {g,p,z}=zone([BISHOP,KNIGHT,KING],true)
 const caster=p('repeat',0,1)
 z('basic',5,2)
 const cmd=skill(BISHOP,{uid:caster.uid,x:2,y:3})
 g.z.usedSigns=1<<BISHOP
 const list=[{score:140,cmd}]
 castPlan(g,inspect(g),list)
 assert.deepEqual(list,[{score:140,cmd}])
})
