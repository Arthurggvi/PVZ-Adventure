import test from 'node:test'
import assert from 'node:assert/strict'
import {configuration,selection} from '../tools/eve-matrix.mjs'
import {summarize,mixture} from '../tools/eve-arena.mjs'
import {pairedDifference} from '../tools/eve-metrics.mjs'
import {scoreField} from '../solo/equity.js'
import {position} from '../solo/position.js'

const fixture=(i,j,a,b)=>({i,j,a,b,hidden:0,time:900})
const names=['old','second','third']
test('the tournament keeps faction win rate and policy win rate distinct',()=>{
  const data=summarize(names,[
    fixture(0,1,'p','p'),fixture(0,1,'p','p'),fixture(0,1,null,'p'),
    fixture(0,2,'z','p'),fixture(1,2,'p','z')])
  assert.equal(data.seats[0][1],1)
  assert.equal(data.seats[1][0],1)
  assert.equal(data.win[0][1],.5)
  assert.equal(data.win[0][2],0)
  assert.equal(data.win[2][0],1)
  assert.equal(data.cells[0].excluded,1)
  assert.equal(data.cells[1].loss,1)
  assert.equal(data.cells[0].split,2)
  assert.equal(data.cells[0].seconds,450)
  assert.equal(data.cells[1].paired.lo,null)
})
test('a rock-paper-scissors cycle preserves all three strategies',()=>{
  const loop=summarize(names,[fixture(0,1,'p','z'),fixture(0,2,'z','p'),fixture(1,2,'p','z')])
  const m=mixture(loop)
  assert(m.probabilities.every(p=>Math.abs(p-1/3)<1e-9))
  assert(Math.abs(m.gap)<1e-9)
  const strong=summarize(names,[fixture(0,1,'p','z'),fixture(0,2,'p','z'),fixture(1,2,'p','z')])
  assert(mixt(strong)>.99)
  function mixt(v){return mixture(v).probabilities[0]}
})
test('tied seeds produce one statistical unit, no independent-frame confidence inflation',()=>{
  const trials=[{seed:2,f:0,loss:.2},{seed:2,f:1,loss:.1},{seed:7,f:1,loss:.05}]
  const q=pairedDifference(trials,trials.map(v=>({...v,loss:0})))
  assert.equal(q.n,2)
  assert(Math.abs(q.mean-.1)<1e-9&&q.lo<q.mean&&q.hi>q.mean)
  assert.throws(()=>pairedDifference(trials,trials.slice().reverse()))
})
test('four branches, independent data, another generation requires fresh play',()=>{
  const cfg=configuration({name:'test',generations:2})
  assert.equal(cfg.branches,4)
  for(const m of [{branches:5},{generations:2,refill:0},{sources:['x','x']},{branches:3,parallel:4},
      {first:0},{workers:-1},{name:'../bad'},{development:0},{train:0},{sources:['../files']}]){
    assert.throws(()=>configuration(m))
  }
  assert.equal(configuration({branches:3,validation:['independent']}).branches,3)
})
test('selection weighs prediction error, false confidence and population strength separately',()=>{
  const data=summarize(names,[fixture(0,1,'p','z'),fixture(0,2,'z','p'),fixture(1,2,'p','z')])
  const result={...data,plan:mixture(data)}
  const metrics=bad=>({overall:{positions:1000,brier:.12,logLoss:.4,ece:.02},
    parts:{alt:{brier:.13}},error:{p:{wrong:bad},z:{wrong:3}}})
  const picked=selection({second:metrics(5),third:metrics(40)},result,names.slice(1))
  assert.deepEqual(picked.parents,names.slice(1))
  assert.equal(result.win[2][0],1)
  assert.equal(picked.stats[0].tag,'second')
})
test('cross-version or malformed ensemble cannot silently score a side',()=>{
  const wrong={...position,members:[{...position.members[0],scale:1024}]}
  assert.throws(()=>scoreField(wrong))
  assert.throws(()=>scoreField({...position,members:[]}))
})
