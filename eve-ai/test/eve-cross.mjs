import assert from 'node:assert/strict'
import {offerSwap,signed} from '../tools/eve-crossover.mjs'
for(const first of [1,51144,18500000,4294967296]){
 const pairs=new Set()
 for(let n=first;n<first+4;n++){
   const flip=offerSwap(n)
   assert.equal(offerSwap(n,1),n%2)
   assert.equal(offerSwap(n,3),1-n%2)
   pairs.add(flip+':'+((n+flip)%2))
 }
 assert.equal(pairs.size,4)
}
assert.throws(()=>offerSwap(22,4))
assert.equal(signed(0,0),1)
assert.equal(signed(2,2),1)
assert.equal(signed(1,0),1)
assert(Math.abs(signed(53,7)-7.671918274276798e-10)<1e-20)
assert(Math.abs(signed(50200,49800)-.2070389718)<1e-8)
assert(Math.abs(signed(50200,49800)-signed(49800,50200))<1e-12)
console.log('offer and actor parity balanced over four deals, matched test stable over 100,000 outcomes')