import test from 'node:test'
import assert from 'node:assert/strict'
import {choices} from '../tools/eve-choice-fit.mjs'
import {policy} from '../solo/policy.js'
const row=(side,fold,base,y)=>({side,fold,base,y})

test('Replayed alternative wins can reverse the incumbent order on held-out openings',()=>{
  const training=[]
  for(let i=0;i<50;i++){
    training.push(row('p',i%5,'sun',{sun:0,death:0,world:1}))
    training.push(row('z',i%5,'star',{star:1,justice:1,death:1}))
  }
  const baseline=JSON.stringify(policy)
  const q=choices(training)
  assert.equal(q.groups,100)
  assert.deepEqual(q.p.out,[50,0,50,50,0,50])
  assert.deepEqual(q.z.out,[50,50,50,0,0,50])
  assert(q.p.value.world>q.p.value.sun)
  assert.equal(JSON.stringify(policy),baseline)
})
test('A single fold cannot validate itself. Bad menus or labels are rejected',()=>{
  const a=row('p',1,'sun',{sun:0,death:0,world:1})
  assert.deepEqual(choices(Array(42).fill(a)).p.out,[42,0,0,0,0,42])
  for(const edit of [{side:'-'},{fold:8},{base:'chariot'},{y:{sun:0,death:1}},
      {y:{sun:0,death:0,world:2}},{y:{sun:0,death:0,missing:1}}])
    assert.throws(()=>choices([{...a,...edit}]))
})
