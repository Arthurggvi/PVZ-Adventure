import {test} from 'node:test'
import assert from 'node:assert/strict'
import {contrast,summarize} from '../tools/eve-review-study.mjs'
test('positive appraisal compares waiting, demerit compares the best stable alternative',()=>{
  const play={kind:'play',id:'pea',x:1,y:3},stable={...play,y:2}
  const comparison=[{move:play,samples:[.35,.42]},{move:null,samples:[.12,.18]},
    {move:{...play,y:4},samples:[1,.18]},{move:stable,samples:[.54,.61]}]
  const a=contrast({grade:'good',comparison})
  assert.equal(a.other,null);assert(a.positive&&a.margin>.2)
  const b=contrast({grade:'mistake',comparison})
  assert.deepEqual(b.other,stable);assert(!b.positive&&Math.abs(b.margin-.19)<1e-8)
})
test('a legal branch can save an immediate loss and still lose later',()=>{
  const pair=(legal,delta,near)=>({grade:'blunder',side:'z',legal,delta,near})
  const m=summarize([{commands:4,skipped:0,err:0,gradeCount:{blunder:4},
    probes:[pair(true,0,1),pair(true,1,0),pair(true,-1,-1),pair(false,null,null)]}])
  assert.deepEqual(m.total,{agree:1,opposite:1,same:1,excluded:1})
  assert.deepEqual(m.immediate,{agree:1,opposite:1,undecided:1,excluded:1})
  assert.deepEqual(m.side.z,m.total)
  assert.deepEqual(m.table.blunder,m.total)
})
