import assert from 'node:assert/strict'
import {act,createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {perception} from '../solo/perception.js'
import {pack,unpack} from '../solo/tape.js'
import {verifyHidden} from '../tools/eve-check-game.mjs'
const g=createMatch('public-full-board',{fixed:true})
g.start=g.tick=100;g.phase='battle'
g.p.deck=['sun','pea'];g.z.deck=['grave','basic']
setupField(g)
const e={act,pack,unpack,perception}
const A=[g.tick,3,'pea',1,0]
const verify=(a=A,r='场上已满')=>verifyHidden(e,g,'p',r,a)
while(g.units.length<116)assert(summoned(g,'basic',7,1))
const landing=summoned(g,'basic',7,2,30)
assert.equal(g.units.length,117)
assert.equal(perception(g,'p').units.length,116)
const before=structuredClone(g)
verify()
assert.deepEqual(g,before)
assert.throws(()=>verify([100,3,'pea',7,1]),/publicly visible/)
assert.throws(()=>verify(A,'还在冷却'),/unexpected rejected/)
assert.throws(()=>verify([100,4,0,1]),/unexpected rejected/)
landing.born=g.tick+10
assert.throws(()=>verify(),/no missing unit/)
landing.born=g.tick+30
g.units.splice(-2,1)
assert.throws(()=>verify())
console.log('verified capacity rejection only on a truly hidden deployment')
