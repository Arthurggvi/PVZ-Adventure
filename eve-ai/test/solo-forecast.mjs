import assert from 'node:assert/strict'
import test from 'node:test'
import {createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {TICK_RATE as H,SUDDEN} from '../shared/cards.js'
import {RULE_VERSION} from '../shared/version.js'
import {perception} from '../solo/perception.js'
import {inspect} from '../solo/board.js'
import {revenue,fields} from '../solo/features.js'
import {boardValue,deckValue,logit} from '../solo/value.js'
import {evaluate} from '../solo/rollout.js'
import {nets} from '../solo/weights.js'
import {positionModel} from '../solo/field-weights.js'
import {formation} from '../solo/formation.js'
import {scoreField} from '../evaluation/search.js'
import {position} from '../evaluation/position.js'
import {visiblePosition} from '../evaluation/observe.js'
import {project,inputs} from '../evaluation/calibration.js'
const analysis=scoreField(position)
function expected(g){
 const raw=analysis(visiblePosition(g))
 return project(position.calibration,inputs({raw,forward:raw,urgent:false,age:(g.tick-g.start)/H}))
}
import {evaluator} from '../solo/field-infer.js'
import {formation as offline} from '../tools/eve-formation.mjs'
import {evaluator as simulate} from '../tools/eve-field-infer.mjs'

function state(age){
 const g=createMatch('forecast',{fixed:true})
 g.phase='battle';g.start=g.tick=100
 g.p.tarot='world';g.z.tarot='death'
 g.p.deck.push('repeat','nut','snap')
 g.z.deck.push('icecar','basic','paper')
 setupField(g)
 g.tick+=H*age
 summoned(g,'snap',2,2)
 summoned(g,'basic',4,2)
 g.carts[1]=0;g.targets[2]=0
 g.sudden=g.tick>g.start+SUDDEN
 return g
}
function assess(g,s){
 const v=perception(g,s),o=inspect(v),r=revenue(v,o),deck=deckValue(v.p,v.z)
 const x=fields(v,o,r)
 x.push(deck)
 assert.equal(nets.field.width,x.length)
 const raw=logit(nets.field,x)
 const live=boardValue(v,o,deck,r,s)
 assert(Number.isFinite(live)&&Number.isFinite(raw))
 const data=offline(v,o)
 assert.deepEqual(data,formation(v,o,r,x))
 return {raw,live,data}
}
test('full precision JS input and deployed quantization match offline predictions',()=>{
 assert.equal(positionModel.active,RULE_VERSION)
 const g=state(52)
 const {data,live,raw}=assess(g,positionModel.part==='z'?'z':'p')
 const a=new Float64Array(10),b=new Float64Array(10)
 assert.equal(evaluator(positionModel)(data,a),simulate(positionModel)(data,b))
 assert.deepEqual(a,b)
 assert.notEqual(live,raw)
 assert.equal(live,expected(g))
})
test('actor cannot infer a hidden entry through the risk correction',()=>{
 const g=state(64),before=assess(g,'p')
 const u=summoned(g,'basic',6,0,H*2)
 assert.deepEqual(assess(g,'p'),before)
 g.rng=777;g.seed=98;g.skyCS+=56;g.z.offers=['death']
 assert.deepEqual(assess(g,'p'),before)
 u.born=g.tick
 assert.notDeepEqual(assess(g,'p').data,before.data)
})
test('overtime uses the public checkpoint and settled results still override all forecasts',()=>{
 for(const sec of [240,310,362,880]){
   for(const s of ['p','z']){
     const g=state(sec)
     const {live}=assess(g,s)
     assert.equal(live,expected(g))
   }
 }
 const g=state(44)
 for(const s of ['p','z']){
   g.phase='over';g.winner=s
   assert(evaluate(g,s,0,g.tick-1)>40000)
   assert(evaluate(g,s==='p'?'z':'p',0,g.tick-1)<-40000)
 }
})
