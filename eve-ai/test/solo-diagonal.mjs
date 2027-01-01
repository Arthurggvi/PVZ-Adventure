import assert from 'node:assert/strict'
import test from 'node:test'
import {createMatch,act,advance} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned,byId} from '../shared/field.js'
import {initZombie} from '../shared/zombie-placement.js'
import {ROOK,KNIGHT,BISHOP,QUEEN,PAWN,KING,TALENTS,power} from '../shared/chess.js'
import {TICK_RATE as H} from '../shared/cards.js'
import {player,decision} from '../solo/player.js'
import {inspect} from '../solo/board.js'
import {stars} from '../solo/stars.js'
import {counter} from '../solo/timing.js'

function fixture(face=[BISHOP]){
  const g=createMatch('diagonal',{fixed:true})
  g.phase='battle';g.start=g.tick=100
  setupField(g);g.units=[];g.drops=[]
  g.z.money=g.p.money=g.z.ability=g.p.ability=0
  Object.assign(g.star,{face,wave:1,tier:1,next:760})
  const p=(key,x,y)=>summoned(g,key,x,y)
  const z=(key,x,y)=>{
    const u=summoned(g,key,x,y);initZombie(g,u,x,y,{});u.born=g.tick;return u
  }
  const bot=(side,level=3)=>({...player(side,level,'check'),at:0,turn:'battle'})
  const options=(side='p',level=3)=>{
    const choices=[]
    stars(g,side,inspect(g),bot(side,level),(score,cmd)=>choices.push({cmd,score}))
    return choices.sort((a,b)=>b.score-a.score).map(v=>v.cmd)
  }
  return {g,p,z,bot,options}
}

for(const level of [1,2,3]){
  test('level '+level+' uses an actual caster and the reflected diagonal',()=>{
    const {g,p,z,bot}=fixture()
    const caster=p('sun',0,1)
    const hit=[z('football',3,2),z('bucket',4,1),z('cone',5,0)]
    const hp=hit.map(u=>u.hp),off=z('basic',5,1)
    const cmd=decision(g,bot('p',level))
    assert.deepEqual(cmd,{kind:'skill',sign:BISHOP,uid:caster.uid,wave:1,x:2,y:3})
    assert.equal(act(g,'p',cmd),'')
    advance(g,TALENTS[BISHOP].wind)
    assert.deepEqual([caster.x,caster.y],[2,3])
    assert.ok(hit.every(v=>v.stun===g.tick+power(BISHOP,1)*H))
    assert.deepEqual(hit.map(u=>u.hp),hp)
    assert.ok(!(off.stun>g.tick))
  })
  test('level '+level+' sees adjacent targets even with no fork',()=>{
    const {g,p,z,bot}=fixture([KNIGHT])
    const caster=p('sun',0,2)
    const hit=[z('football',3,1),z('bucket',3,0),z('cone',3,2)]
    g.star.next=g.tick+40
    const cmd=decision(g,bot('p',level))
    assert.deepEqual(cmd,{kind:'skill',sign:KNIGHT,uid:caster.uid,wave:1,x:2,y:1})
    assert.equal(act(g,'p',cmd),'')
    advance(g,TALENTS[KNIGHT].wind)
    assert.ok(hit.every(v=>v.stun===g.tick+H))
    assert.ok(!g.p.strike)
  })
}

test('no remote binding without a caster, an open path and susceptible targets',()=>{
  const {g,p,z,options}=fixture()
  const targets=[z('football',3,2),z('bucket',4,1),z('cone',5,0)]
  assert.deepEqual(options(),[])
  p('sun',0,1)
  assert.equal(options().length,1)
  const obstruction=z('basic',1,2)
  assert.ok(!options().some(c=>c.x===2&&c.y===3))
  g.units=g.units.filter(u=>u!==obstruction)
  for(const u of targets)u.hardLeft=0
  assert.deepEqual(options(),[])
})

test('a knight stuns nearby units and follows up on a separate L-shaped fork',()=>{
  const {g,p,z,bot}=fixture([KNIGHT])
  const ai=bot('p')
  p('sun',0,2)
  const close=[z('football',3,1),z('bucket',3,0),z('cone',3,2)]
  const fork=[z('basic',4,0),z('imp',4,2)]
  const cmd=decision(g,ai)
  assert.equal(cmd?.sign,KNIGHT)
  assert.equal(act(g,'p',cmd),'')
  advance(g,TALENTS[KNIGHT].wind)
  assert.ok(close.every(v=>v.stun===g.tick+H))
  assert.deepEqual(g.p.strike.targets,fork.map(v=>v.uid))
  assert.ok(fork.every(v=>!(v.stun>g.tick)&&v.disarmUntil>g.tick))
  const strike=decision(g,ai)
  assert.equal(strike?.follow,'strike')
  assert.ok(g.p.strike.targets.includes(strike.uid))
  assert.equal(act(g,'p',strike),'')
  assert.ok(!g.p.strike&&!(byId(g,strike.uid)?.hp>0))
})

test('Eve uses the long diagonal to finish in one step instead of a two-skill detour',()=>{
  const {g,z,bot}=fixture()
  g.z.money=25;g.z.tarot='star'
  g.z.stars={face:[ROOK,BISHOP,KNIGHT,QUEEN,PAWN],wave:1,tier:3,at:g.tick,next:g.tick+22.5*H}
  g.carts[4]=0;g.z.stat.broken=1
  const runner=z('basic',6,0)
  const cmd=decision(g,bot('z'))
  assert.deepEqual(cmd,{kind:'skill',wave:1,sign:BISHOP,uid:runner.uid,x:2,y:4})
  assert.equal(act(g,'z',cmd),'')
  advance(g,22*H)
  assert.equal(g.winner,'z')
})

test('with both bishops ready on the same frame Eve contests the threatened landing',()=>{
  const {g,p,z,bot}=fixture([BISHOP,KING,PAWN])
  const a=p('melon',2,1),b=p('three',3,2)
  p('sun',2,2)
  const ai=bot('p');ai.at=g.tick+40
  assert.equal(act(g,'z',{kind:'skill',sign:BISHOP,wave:1,uid:z('basic',6,1).uid,x:4,y:3}),'')
  const response=decision(g,ai)
  assert.equal(response?.sign,BISHOP)
  assert.equal(act(g,'p',response),'')
  advance(g,TALENTS[BISHOP].wind)
  assert.ok(g.events.some(e=>e.kind==='contest'&&e.x===4&&e.y===3))
  assert.ok(!a.stun&&!b.stun)
})

for(const sign of [BISHOP,KNIGHT]){
  test('counter a visible rook by interrupting the launcher with '+(sign===BISHOP?'a reflected ray':'a ring stun'),()=>{
    const {g,p,z,bot}=fixture([sign,ROOK])
    const a=p('melon',0,2),b=p('three',1,2)
    p('sun',0,0)
    const launcher=z('basic',sign===BISHOP?6:3,2)
    assert.equal(act(g,'z',{kind:'skill',sign:ROOK,wave:1,uid:launcher.uid}),'')
    const hp=[a.hp,b.hp]
    const response=counter(g,bot('p'),g.z.cast.end)
    assert.equal(response?.sign,sign)
    assert.equal(act(g,'p',response),'')
    advance(g,TALENTS[ROOK].wind)
    assert.ok(launcher.stun>g.tick)
    assert.equal(g.z.stat.steps,0)
    assert.deepEqual([a.hp,b.hp],hp)
  })
}
