import assert from 'node:assert/strict'
import {ledger} from '../tools/eve-credits.mjs'
const d=ledger(['a','b','c','unused'],6)
d.pay('a',30,30,0)
d.pay('b',40,34,10)
d.pay('c',7,0,60)
d.pay('a',30,18,61)
d.pay('a',30,30,80)
assert.equal(d.check(),25)
assert.deepEqual(d.history.map(v=>[v.saved,v.given,v.early]),[[0,9.5,9.5],[6,9.5,3.5],[7,6,0],[12,0,0],[0,0,0]])
assert.deepEqual(d.history[0].links,{b:6,c:3.5})
assert.throws(()=>d.pay('b',100,0,85))
console.log('Sun rebate capped, conserved, reset on replay and attributed only once')
