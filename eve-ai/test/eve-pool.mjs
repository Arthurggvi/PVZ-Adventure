import assert from 'node:assert/strict'
import {pool} from '../tools/eve-pool.mjs'
import {channels} from '../tools/eve-lineup.mjs'
import {RULE_VERSION as rules} from '../shared/version.js'
const examples=(seed,n=1,extra={})=>{
 const row={x:channels.map(()=>1),n:1,won:1,before:1}
 const block={i:n-1,tp:'star',tz:'sun',seed,rows:[{...row,baseline:1},{...row,won:0,baseline:0}]}
 return JSON.stringify({rules,n,channels,ai:'a',rev:'rev',source:'synthetic',sets:[block,{...block,tp:'sun',seed:77}],...extra})
}
const source=['first',examples(6,3)]
const {doc,signature}=pool([source,['second',examples(7,2)]])
assert.deepEqual(doc.sets.map(r=>r.i),[2,5])
assert.deepEqual(signature.map(r=>r.count),[1,1])
assert.equal(doc.n,6)
for(const [k,row] of [['first',examples(7)],['again',examples(6)],['held',examples(5)],['a',examples(9,3,{channels:[]})],['b',examples(9,3,{rules:'different'})],['c',examples(9,3,{rev:'other'})]])assert.throws(()=>pool([source,[k,row]]))
assert.throws(()=>pool([]))
console.log('Matched draft pooling rejects overlaps and keeps generations disjoint')
