// Two relocations through separate files must survive real cast delays.
// The second move is chosen afresh. Neither cast changes the opposing wall.
import assert from 'node:assert/strict'
import {createMatch,act,advance} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned,byId} from '../shared/field.js'
import {initZombie} from '../shared/zombie-placement.js'
import {ROOK,KNIGHT,BISHOP,QUEEN,PAWN,TALENTS,KING,power} from '../shared/chess.js'
import {TICK_RATE as H} from '../shared/cards.js'
import {player,decision} from '../solo/player.js'
import {surge} from '../solo/surge.js'
import {inspect} from '../solo/board.js'
import {perception} from '../solo/perception.js'

function attack(from,target,key,block,training=false){
  const g=createMatch('z90-13598888',{fixed:true})
  g.phase='battle'
  g.start=g.tick=100
  setupField(g)
  g.units=[]
  g.z.money=25;g.p.money=0
  g.z.ability=g.p.ability=g.tick
  g.z.tarot='star'
  if(!g.z.deck.includes(key))g.z.deck[g.z.deck.length-1]=key
  if(training){
    g.z.levels.grave=3
    g.z.training={key:'grave',lv:3,from:g.tick,until:g.tick+80*H}
  }
  // Omit the bishop here: it can complete this diagonal in a single move.
  g.z.stars={face:[ROOK,KNIGHT,PAWN,KING,QUEEN],wave:1,tier:3,at:g.tick,next:g.tick+22.5*H}
  g.carts[target]=0
  g.z.stat.broken=1
  const runner=summoned(g,key,6,from)
  initZombie(g,runner,6,from,{})
  runner.born=g.tick
  const wall=block?summoned(g,'nut',3,target):null
  if(block)summoned(g,'pea',2,(target+1)%5)
  const bot={...player('z',3,'z90-13598888'),at:0,turn:'battle'}
  const actions=[]
  const deadline=g.tick+H*32
  while(g.phase==='battle'&&g.tick<deadline){
    const c=decision(g,bot)
    if(c){
      assert.equal(act(g,'z',c),'')
      if(c.wave===1&&[KNIGHT,QUEEN].includes(c.sign))actions.push({...c,t:g.tick})
    }
    advance(g,1)
  }
  // A basic runner can wait on its own row, train the next copy and
  // leap directly over the wall at the same lethal time (23.4 s).
  // Keep the two-move assertion below for all other cases, including
  // this same position when a different card is already in training.
  if(!training&&key==='basic'&&block&&actions.length===1){
    const c=actions[0]
    assert.deepEqual([c.sign,c.uid,c.x,c.y],[KNIGHT,runner.uid,2,target])
    assert.equal(g.z.levels.basic,1)
    assert.ok(byId(g,wall.uid))
    assert.equal(g.winner,'z')
    assert.ok(g.tick-g.start<=23.4*H)
    return (g.tick-g.start)/H
  }
  const [first,second]=actions
  assert.equal(actions.length,2,JSON.stringify(actions))
  assert(first.uid===runner.uid&&second.uid===runner.uid)
  assert.notEqual(first.sign,second.sign)
  assert(second.t>=first.t+4.5*H && second.t<g.start+22.5*H)
  assert.deepEqual([second.x,second.y],[2,target])
  if(wall)assert(byId(g,wall.uid))
  assert.equal(g.winner,'z')
  return (g.tick-g.start)/H
}
for(const [from,to,key] of [[1,4,'hazeLine'],[0,1,'basic']]){
  for(const blocked of [false,true]){
    const t=attack(from,to,key,blocked)
    console.log(key,from+1,'→',to+1,blocked?'wall':'clear',t+'s')
  }
}

assert.ok(attack(0,1,'basic',true,true)<=24)
 
// Incoming money is estimated from visible drop ranges and crop history.
// Reading any match generator or hidden crop clock fails this test immediately.
{
  const g=createMatch('z90-13598886',{fixed:true})
  g.phase='battle'
  g.start=g.tick=100
  setupField(g)
  g.tick+=12*H
  g.z.cd.grave=g.tick+3*H
  const view=perception(g,'z'),board=inspect(view)
  const forbid=(v,name)=>Object.defineProperty(v,name,{get(){throw Error('private clock '+name)}})
  for(const name of ['seed','rng','skyCS','botSkyCS'])forbid(view,name)
  for(const u of view.units)if(['sun','grave'].includes(u.key)){
    forbid(u,'cd')
    forbid(u,'cropOffset')
  }
  const choices=[0,4].map(y=>({score:100,cmd:{kind:'play',id:'basic',x:6,y}}))
  surge(view,board,{pace:{combat:0}},choices)
  assert(choices.every(c=>Number.isFinite(c.score)))
}


// The fast unit starts behind a slower one. The king's shield is centred
// on the caster's starting square, so cast from the front of the column.
function guardSwap(key,at,block){
  const g=createMatch('z90-13598880',{fixed:true})
  g.phase='battle'
  g.start=g.tick=100
  setupField(g)
  g.units=[]
  g.z.money=g.p.money=0
  g.z.ability=g.p.ability=0
  if(!g.z.deck.includes(key))g.z.deck[g.z.deck.length-1]=key
  Object.assign(g.star,{face:[BISHOP,KNIGHT,KING],wave:1,tier:1,next:g.tick+30*H})
  const y=2
  g.carts[y]=0
  g.z.stat.broken=1
  const enter=(k,x)=>{
    const u=summoned(g,k,x,y)
    initZombie(g,u,x,y,{})
    u.born=g.tick
    return u
  }
  const front=enter('basic',at),back=enter(key,6)
  const wall=block?summoned(g,'nut',1,y):null
  const bot={...player('z',3,'z90-13598880'),at:0,turn:'battle'}
  const c=decision(g,bot)
  assert.deepEqual([c?.sign,c?.uid,c?.partner],[KING,front.uid,back.uid])
  assert.equal(act(g,'z',c),'')
  advance(g,TALENTS[KING].wind)
  assert.equal(byId(g,back.uid)?.shield,power(KING,1))
  assert(byId(g,back.uid).x<at+.1)
  advance(g,15*H-TALENTS[KING].wind)
  if(wall)assert(!byId(g,wall.uid))
  assert.equal(g.winner,'z')
}
guardSwap('explorer',2.2,true)
guardSwap('football',2.8,false)


// Opposite wings should split a live opening. If one wing is blocked,
// keep the alternative route available without increasing the purchase bid.
for(const first of [0,4]){
  const g=createMatch('z90-13598883',{fixed:true})
  g.phase='battle'
  g.start=g.tick=100
  setupField(g)
  g.tick+=20*H
  const u=summoned(g,'basic',2.5,first)
  initZombie(g,u,2.5,first,{})
  u.born=g.tick
  const choose=()=>{
    const view=perception(g,'z')
    const choices=g.carts.map((_,y)=>({score:110,cmd:{kind:'play',id:'basic',x:6,y}}))
    surge(view,inspect(view),{pace:{combat:1}},choices)
    choices.sort((a,b)=>b.score-a.score)
    assert.equal(choices[0].score,110)
    return choices[0].cmd.y
  }
  const opposite=4-first
  assert.equal(choose(),opposite)
  summoned(g,'nut',2,opposite)
  assert.equal(choose(),opposite?3:1)
}

// A grave lost before its first crop is a bad investment. The urgent
// last flag stays with the existing tactical defence and public race clock.
{
  const g=createMatch('z90-13598882',{fixed:true})
  g.phase='battle'
  g.start=g.tick=100
  setupField(g)
  g.tick+=20*H
  summoned(g,'gatling',1,0)
  summoned(g,'pea',0,0)
  const evaluate=()=>{
    const view=perception(g,'z')
    const choices=[0,4].map(y=>({score:100,cmd:{kind:'play',id:'grave',x:8,y}}))
    surge(view,inspect(view),{pace:{combat:1}},choices)
    return choices.map(q=>q.score)
  }
  const [risk,safe]=evaluate()
  assert(safe>risk)
  g.p.stat.broken=2
  g.targets[1]=g.targets[2]=0
  assert(evaluate()[1]>evaluate()[0])
  g.targets[0]=200 // A true finish within 16 s, not just two missing flags.
  assert.deepEqual(evaluate(),[100,100])
}
