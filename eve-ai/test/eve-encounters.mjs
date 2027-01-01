import assert from 'node:assert/strict'
import {compare} from '../tools/eve-encounters.mjs'
import {openingPrior,draftAxes,reserve,squeezed} from '../tools/eve-reserve.mjs'
import {createMatch} from '../shared/match.js'
import {PICKS} from '../shared/cards.js'

const game=(seed,...w)=>({seed,legs:w.map(w=>({w}))})
const rows=[game(1,'z','p','z'),game(2,'z','p','p'),game(3,'p','p','z'),game(4,'p','z','p'),game(5,'p','p',null)]
const p=compare(rows,'p'),z=compare(rows,'z')
assert.equal(p.n,4)
assert.equal(p.excluded,1)
assert.equal(p.arms[0].vsPrevious.gain,2)
assert.equal(p.arms[0].vsPrevious.loss,1)
assert.equal(p.arms[1].vsFirst.b,2)
assert.equal(p.arms[1].vsPrevious.b,2)
assert.equal(p.arms[1].vsPrevious.loss,2)
assert.equal(p.arms[1].vsPrevious.exact,z.arms[1].vsPrevious.exact)
assert.equal(z.arms[1].vsPrevious.gain,2)
assert.equal(z.arms[1].vsPrevious.interval.mean,-p.arms[1].vsPrevious.interval.mean)
assert.equal(compare(Array.from({length:6},(_,j)=>game(j,'p','z')),'z').arms[0].vsFirst.exact,.03125)
assert.throws(()=>compare(rows.concat(rows),'z'))
assert.throws(()=>compare(rows.concat(game(6,'p','z')),'p'))
assert.throws(()=>compare([rows[4]],'p'))
assert.throws(()=>compare([], 'p'))
const g=createMatch('reserve-test',{tarot:false})
g.p.tarot='world'
g.z.tarot='sun'
assert(!squeezed(g))
g.p.bans=['nut']
assert(squeezed(g))
assert.equal(openingPrior.length,draftAxes.length)
assert.equal(new Set(draftAxes).size,draftAxes.length)
for(const kind of ['ban','world','pick']){
 g.draftAction=kind
 const side=kind==='ban'?'z':'p'
 const pool=PICKS[side].map((id,j)=>({id,score:-j}))
 const original=structuredClone(g)
 const same=structuredClone(pool)
 reserve(g,'z',same,openingPrior)
 assert.deepEqual(same,pool)
 reserve(g,'p',same,[])
 assert.deepEqual(same,pool)
 reserve(g,'p',same,openingPrior)
 assert.deepEqual(g,original)
 assert.notDeepEqual(same,pool)
 assert.deepEqual(same.map(v=>v.id).sort(),pool.map(v=>v.id).sort())
 assert(same.every((v,j)=>Number.isFinite(v.score)&&(!j||v.score<=same[j-1].score)))
}
console.log('Paired interventions and budget prior passed.')
