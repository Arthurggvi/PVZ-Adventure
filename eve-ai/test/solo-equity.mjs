import assert from 'node:assert/strict'
import test from 'node:test'
import {createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {TICK_RATE as H,ROWS} from '../shared/cards.js'
import {position as checkpoint} from '../solo/position.js'
import {position} from '../evaluation/position.js'
import {visiblePosition} from '../evaluation/observe.js'
import {scoreField} from '../evaluation/search.js'
import {boardValue,equity} from '../solo/value.js'
import {estimate,logistic} from '../evaluation/calibration.js'
import {encode,shared,local,baseLocal,baseShared,dimensions} from '../solo/equity-input.js'

function field(age){
  const g=createMatch('matrix',{fixed:true})
  g.phase='battle'
  g.start=g.tick=150
  g.p.deck=['sun','pea','nut','cherry','snow','repeat','corn']
  g.z.deck=['grave','basic','cone','bucket','football','dancer','ladder']
  setupField(g)
  g.tick=g.start+H*age
  summoned(g,'pea',1,1)
  summoned(g,'basic',4,1)
  return g
}
test('one public value function for the actor, scalar review and row-major batch',()=>{
  assert.equal(position,checkpoint)
  const ages=[0,6,120,421,539,540,709]
  const evalPublic=scoreField(position),x=new Float64Array(equity.width*ages.length)
  const reference=ages.map((age,i)=>{
    const g=field(age),view=visiblePosition(g)
    const input=equity.vector(view)
    x.set(input,equity.width*i)
    const raw=evalPublic(view)
    const p=estimate(position.calibration,{raw,forward:raw,urgent:false,age})
    assert.equal(logistic(boardValue(g)),p)
    const one=equity.snapshot(g)
    assert.equal(one.p,p)
    assert.equal(one.p+one.z,1)
    assert.equal(one.votes.length,position.members.length)
    return one
  })
  const y=equity.matrix(x,ages)
  for(const [i,q]of reference.entries()){
    assert.deepEqual([...y.slice(4*i,4*i+4)],[q.p,q.z,q.uncertainty,q.raw])
  }
  assert.throws(()=>equity.matrix(x,[1]))
  assert.throws(()=>equity.matrix(x,ages,new Uint8Array(ages.length*4)))
  assert.throws(()=>equity.matrix(x,ages,x.subarray(0,ages.length*4)))
  x[0]=Infinity
  assert.throws(()=>equity.matrix(x,ages))
})
test('legacy prefix and lanes survive expansion with no dependence on hidden arrivals',()=>{
  const g=field(30)
  const current=()=>encode(visiblePosition(g))
  const a=current(),before=equity.snapshot(g)
  assert.equal(a.length,dimensions)
  assert.equal(a.length,shared+local*ROWS)
  const old=encode(visiblePosition(g),undefined,true)
  assert.deepEqual(a.slice(0,baseShared),old.slice(0,baseShared))
  for(let y=0;y<ROWS;y++)
    assert.deepEqual(a.slice(shared+local*y,shared+local*y+baseLocal),
                     old.slice(baseShared+baseLocal*y,baseShared+baseLocal*(y+1)))
  const fresh=summoned(g,'football',4,0,H*3)
  g.p.offers=['sun'];g.z.reserve=['cone'];g.seed=55;g.rng=122;g.skyCS=110
  assert.deepEqual(current(),a)
  assert.deepEqual(equity.snapshot(g),before)
  fresh.born=g.tick
  assert.notDeepEqual(current(),a)
  const pre=current()
  g.shots.push({side:'p',damage:25,y:2,x:4})
  assert.notDeepEqual(current(),pre)
  const ready=current()
  g.p.cd.pea=g.tick+600
  assert.notDeepEqual(current(),ready)
})
test('resolved outcomes bypass inference and draft positions cannot become fake forecasts',()=>{
  const g=field(61)
  g.phase='over'
  for(const s of ['p','z']){
    g.winner=s
    const x=equity.snapshot(g)
    assert(x.terminal&&x[s]===1&&x.uncertainty===0)
  }
  g.phase='draft'
  assert.throws(()=>equity.snapshot(g))
})
