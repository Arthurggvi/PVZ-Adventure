import {test} from 'node:test'
import assert from 'node:assert/strict'
import {createMatch,act,advance} from '../shared/match.js'
import {CARDS,PICKS,ROWS,COLS,FRONT,TICK_RATE} from '../shared/cards.js'
import {setupField} from '../shared/battle.js'
import {summoned,emit} from '../shared/field.js'
import {zombieMove,zombiePlans,competitiveGambits} from './v2/gambits.mjs'
import {zombieAnswers} from './v2/zombie-answers.mjs'
import {ROOK,KNIGHT,BISHOP,QUEEN,KING,PAWN} from '../shared/chess.js'

function battle(deck,seed=20){
  const g=createMatch(seed)
  g.phase='battle'
  g.z.deck.push(...deck)
  setupField(g)
  return g
}

test('all twenty-seven plans cover the entire legal zombie draft and no derivatives',()=>{
  assert.ok(zombiePlans.length>=10)
  assert.equal(new Set(zombiePlans.map(p=>p.style)).size,zombiePlans.length)
  assert.deepEqual(new Set(zombiePlans.flatMap(p=>p.deck)),new Set(PICKS.z))
  for(const plan of zombiePlans){
    assert.ok(plan.name)
    assert.equal(new Set(plan.deck).size,5)
    assert.equal(plan.deck.length,5)
    assert.ok(plan.deck.every(k=>CARDS[k].side==='z'&&!CARDS[k].summon&&!CARDS[k].economy))
  }
  assert.equal(zombieMove(createMatch(5),zombiePlans[0],{}),null)
})

test('every selectable card passes through the real server control path',()=>{
  for(const k of PICKS.z){
    const g=battle([k])
    g.z.cd.grave=600;g.z.cd[k]=0
    g.z.money=CARDS[k].cost
    for(let y=0;y<ROWS;y++)summoned(g,'repeat',1,y)
    g.targets.fill(40)
    const plan=zombiePlans.find(p=>p.deck.includes(k))
    const cmd=zombieMove(g,plan,{})
    assert.equal(cmd?.id,k,k)
    assert.equal(act(g,'z',cmd),'',k)
    assert.equal(g.z.money,0,k)
    assert.equal(zombieMove(g,plan,{}),null,k)
  }
})

test('counterattack reads public effects only, the choice is deterministic after serialization',()=>{
  const plan=zombiePlans.find(p=>p.style==='counter'),g=battle(plan.deck)
  g.z.money=130;g.z.cd.grave=90
  g.z.cd.jack=0;g.z.cd.frostimp=0
  emit(g,'blast',0,4,{key:'pepper',side:'p'})
  const context={},before=JSON.stringify(g),copy=JSON.parse(before)
  const cmd=zombieMove(g,plan,context)
  assert.equal(JSON.stringify(g),before)
  assert.equal(cmd.y,4)
  assert.deepEqual(cmd,zombieMove(copy,plan,{}))
  assert.equal(act(g,'z',cmd),'')
  assert.equal(act(copy,'z',cmd),'')
  const restored=JSON.parse(JSON.stringify(context))
  advance(g,15);advance(copy,15)
  assert.deepEqual(zombieMove(g,plan,context),zombieMove(copy,plan,restored))
  assert.equal(JSON.stringify(g),JSON.stringify(copy))
})

test('all six chess tactics are executable with the same WebSocket action model',()=>{
  for(const sign of [ROOK,KNIGHT,QUEEN,KING,BISHOP,PAWN]){
    const g=battle([])
    g.z.money=0;g.units=[]
    g.star={face:[sign],wave:1,tier:1,next:480}
    g.z.ability=0;g.z.chosen=-1
    const u=summoned(g,'cone',5,2)
    if(sign===KING)u.stun=25
    if(sign===BISHOP)summoned(g,'repeat',2,3)
    if(sign===ROOK)summoned(g,'repeat',0,2)
    const cmd=zombieMove(g,zombiePlans[0],{})
    assert.equal(cmd?.sign,sign)
    assert.equal(act(g,'z',cmd),'')
    assert.equal(g.z.chosen,sign)
    assert.equal(zombieMove(g,zombiePlans[0],{}),null)
    advance(g,35)
    if(sign===PAWN)assert.equal(g.z.training.key,'grave')
    else assert.equal(g.z.cast,null)
  }
})

test('economic action protects the threatened lane and cannot stack an existing stone',()=>{
  const plan=zombiePlans.find(p=>p.style==='rebuild'),g=battle(plan.deck)
  g.z.money=50
  for(const k of plan.deck)g.z.cd[k]=300
  g.targets[1]=5
  summoned(g,'gatling',2,1)
  const cmd=zombieMove(g,plan,{})
  assert.equal(cmd?.id,'grave')
  assert.equal(cmd.y,1)
  assert.ok(cmd.x>=FRONT&&cmd.x<COLS-1)
  assert.equal(act(g,'z',cmd),'')
  assert.ok(g.units.some(v=>v.key==='grave'&&v.x===cmd.x&&v.y===cmd.y))
})

test('competitive and answer pools are distinct, serializable and use legal controls',()=>{
  assert.equal(zombiePlans.length,27)
  assert.equal(competitiveGambits.length,16)
  const all=[...zombiePlans,...competitiveGambits,...zombieAnswers]
  assert.equal(new Set(all.map(v=>v.style)).size,all.length)
  for(const [i,plan] of [...competitiveGambits,...zombieAnswers].entries()){
    assert.equal(new Set(plan.deck).size,5)
    assert.equal(plan.deck.length,5)
    assert.ok(plan.deck.every(key=>PICKS.z.includes(key)))
    const g=battle(plan.deck,100+i),c={}
    summoned(g,'electric',2,2)
    summoned(g,'corn',1,0)
    summoned(g,'cabbage',1,4)
    for(let tick=0;tick<720&&g.phase==='battle';tick+=5){
      const inspect=tick%220===0,before=inspect&&JSON.stringify(g),snapshot=inspect&&structuredClone(c)
      const cmd=zombieMove(g,plan,c)
      if(inspect){
        assert.equal(JSON.stringify(g),before)
        assert.deepEqual(zombieMove(JSON.parse(before),structuredClone(plan),snapshot),cmd)
      }
      if(cmd)assert.equal(act(g,'z',cmd),'',plan.style)
      advance(g,5)
    }
  }
})

test('the answer deck can remove a live electric shooter without buying an expiring echo',()=>{
  const p=zombieAnswers.find(v=>v.style==='cutWire'),g=battle(p.deck)
  g.tick=400;g.z.money=125
  const copy=summoned(g,'electric',1,0);copy.echo=true;copy.expires=420
  const tower=summoned(g,'electric',2,3)
  const cmd=zombieMove(g,p,{})
  assert.deepEqual(cmd,{kind:'play',id:'bungee',x:2,y:3})
  assert.equal(act(g,'z',cmd),'')
  assert.equal(g.units.find(u=>u.key==='bungee').eat,tower.uid)
})

test('promotion targets a legal deck slot and does not detonate on the firing line',()=>{
  const g=battle(['cone'])
  g.z.money=0;g.units=[]
  g.star={face:[PAWN],wave:1,tier:1,next:480}
  g.z.ability=0;g.z.chosen=-1
  g.z.levels.grave=4
  g.skyCS=99999
  const cmd=zombieMove(g,zombiePlans[0],{})
  assert.deepEqual(cmd,{kind:'skill',key:'cone',wave:1,sign:PAWN})
  assert.equal(act(g,'z',cmd),'')
  const nut=summoned(g,'nut',0,2)
  advance(g,10*TICK_RATE-1)
  assert.equal(g.z.levels.cone||0,0)
  assert.equal(g.z.training.key,'cone')
  advance(g,1)
  assert.equal(g.z.levels.cone,1)
  assert.equal(nut.hp,CARDS.nut.hp)
  assert.equal(g.z.money,0)
  assert.equal(g.z.stat.earned,0)
})
