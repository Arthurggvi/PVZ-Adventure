import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch,act,advance} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {initZombie} from '../shared/zombie-placement.js'
import {TICK_RATE as H} from '../shared/cards.js'
import {ROOK,KNIGHT,QUEEN,KING,BISHOP} from '../shared/chess.js'
import {player,decision} from '../solo/player.js'
import {inspect} from '../solo/board.js'
import {perception} from '../solo/perception.js'
import {triage} from '../solo/triage.js'
import {critical} from '../solo/rollout.js'
import {denyLanding} from '../solo/deny-landing.js'

function scene(sign=KNIGHT){
  const g=createMatch('announced landing',{fixed:true})
  g.phase='battle'
  g.start=g.tick=100
  g.p.deck=['sun','sunshroom']
  setupField(g)
  advance(g,60*H)
  g.p.money=g.z.money=0
  g.p.ability=g.star.next
  g.z.ability=0
  Object.assign(g.star,{face:[ROOK,sign,KING],tier:1,wave:1})
  const spawn=(x,y)=>{
    const u=summoned(g,'basic',x,y)
    initZombie(g,u,x,y,{})
    u.born=g.tick
    return u
  }
  const z=sign===KNIGHT?spawn(6,2):spawn(4,3)
  const front=sign===KNIGHT?{x:4,y:1}:{x:6,y:1}
  assert.equal(act(g,'z',{kind:'skill',sign,wave:1,uid:z.uid,...front}),'')
  const b={...player('p',3,'case'),turn:'battle',at:g.tick+2,began:true,nextReview:g.tick+400,reconsider:g.tick+400}
  const block=(cmd=null)=>{
    const v=perception(g,'p')
    return denyLanding(v,b,inspect(v),cmd)
  }
  return {g,b,spawn,block}
}

function resolve(g,cmd){
  const c=g.z.cast
  if(cmd)assert.equal(act(g,'p',cmd),'')
  advance(g,c.end-g.tick)
  return g.events.find(v=>v.side==='z'&&v.sign===c.sign&&v.t===c.end&&['chess','denied'].includes(v.kind))?.kind
}

test('wait for a visible knight and the normal decision timer, then spend one free plant',()=>{
  const {g,b,block}=scene()
  assert.equal(block(),null)
  assert.equal(decision(g,b),null)
  advance(g,1)
  assert.equal(decision(g,b),null)
  advance(g,1)
  const before=structuredClone(g),cmd=decision(g,b)
  assert.deepEqual(cmd,{kind:'play',id:'sunshroom',x:4,y:1})
  assert.equal(b.screenedMove,g.z.cast.end)
  assert(b.at>g.tick)
  assert.equal(block(),null)
  assert.equal(resolve(before,null),'chess')
  assert.equal(resolve(g,cmd),'denied')
  assert.equal(g.p.money,before.p.money)
  assert(!g.z.strike)
})

for(const sign of [QUEEN,BISHOP])test('obstruct the diagonal beyond the front, sign '+sign,()=>{
  const {g,block}=scene(sign)
  advance(g,1)
  const cmd=block()
  assert.deepEqual(cmd,{kind:'play',id:'sunshroom',x:5,y:2})
  assert.equal(resolve(structuredClone(g),null),'chess')
  assert.equal(resolve(g,cmd),'denied')
  assert(!g.z.return)
})

test('keep skills, follow-ups, paid moves, removals and an existing block',()=>{
  const {g,b,block}=scene()
  advance(g,1)
  for(const cmd of [{kind:'skill',sign:KING},{kind:'skill',follow:'strike'},
    {kind:'skill',follow:'return'},{kind:'play',id:'sun',x:0,y:4},{kind:'dig',x:0,y:2}]){
    assert.equal(block(cmd),cmd)
    assert.equal(b.screenedMove,undefined)
  }
  const covers={kind:'play',id:'sunshroom',x:4,y:1}
  assert.equal(block(covers),covers)
  assert.equal(block(),null)
})

test('respect the hand, cooldown, frozen lawn and end of the cast',()=>{
  const {g,block}=scene()
  advance(g,1)
  g.p.cd.sunshroom=g.tick+1
  assert.equal(block(),null)
  advance(g,1)
  g.zones.push({kind:'ice',x:4,y:1,end:g.tick+1})
  assert.equal(block(),null)
  advance(g,1)
  g.p.deck=['sun']
  g.p.money=100
  assert.equal(block(),null)
  g.p.deck.push('sunshroom')
  advance(g,g.z.cast.end-g.tick)
  assert.equal(block(),null)
})

test('keep a terminal wait for either side',()=>{
  const {g,block,spawn}=scene()
  advance(g,1)
  g.p.stat.broken=2
  g.targets[0]=200
  g.shots.push({side:'p',damage:200,y:0})
  assert(critical(g,inspect(g)).p)
  assert.equal(block(),null)
  g.shots.pop()
  g.p.stat.broken=0
  g.carts[4]=0
  spawn(.7,4)
  assert(critical(g,inspect(g)).z)
  assert.equal(block(),null)
})

test('a deliberate Death decoy retains its bite lane',()=>{
  const {g,b,spawn}=scene()
  g.p.tarot='death'
  spawn(3,4)
  advance(g,2)
  const v=perception(g,'p')
  const list=[{cmd:{kind:'play',id:'sunshroom',x:0,y:0},score:1}]
  assert(triage(v,inspect(v),list))
  assert.equal(list[0].cmd.y,4)
  const cmd=decision(g,b)
  assert.equal(b.screenedMove,undefined)
  assert.deepEqual(cmd,list[0].cmd)
})

test('triage can deliberately remove a sleeping plant with no available bite',()=>{
  const {g}=scene()
  const v=perception(g,'p')
  v.p.tarot='death'
  v.units=[]
  const list=[{cmd:{kind:'play',id:'sunshroom',x:0,y:0},score:1}]
  assert(triage(v,inspect(v),list))
  assert.deepEqual(list,[])
})

test('an already scheduled decision cannot react on the announcement frame',()=>{
  const {g,b}=scene()
  b.at=g.tick
  decision(g,b)
  assert.equal(b.screenedMove,undefined)
  assert(b.at>g.tick)
})

test('the placement response is excluded from lower difficulty and training',()=>{
  for(const option of [{level:2},{plan:{train:true}}]){
    const {g,b}=scene()
    advance(g,2)
    Object.assign(b,option)
    decision(g,b)
    assert.equal(b.screenedMove,undefined)
  }
})

test('finish a previously rehearsed replant before considering a new block',()=>{
  const {g,b}=scene()
  advance(g,2)
  const cmd={kind:'play',id:'pea',x:0,y:4}
  g.p.deck.push(cmd.id)
  g.p.money=100
  b.replant={cmd,until:g.tick+H}
  assert.deepEqual(decision(g,b),cmd)
  assert.equal(b.screenedMove,undefined)
  assert(!b.replant)
})

test('a stale or hidden cast indicator cannot spend a new plant',()=>{
  for(const hide of [u=>{u.hp=0},(u,t)=>{u.visibleAt=t+1},u=>{u.travel=0},u=>{u.fling={}}]){
    const {g,b,block}=scene()
    advance(g,1)
    const actor=g.units.find(u=>u.uid===g.z.cast.uid)
    hide(actor,g.tick)
    assert.equal(block(),null)
    assert.equal(b.screenedMove,undefined)
  }
})
