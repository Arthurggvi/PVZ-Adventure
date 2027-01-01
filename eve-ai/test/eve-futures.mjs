import test from 'node:test'
import assert from 'node:assert/strict'
import {measureFutures,matchedFutures} from '../tools/eve-futures.mjs'
import {configuration} from '../tools/eve-matrix.mjs'
import {engine,roll} from '../tools/eve-lab.mjs'
import {resume,collect,verify} from '../tools/eve-resume.mjs'
import {dimensions} from '../solo/equity-input.js'

test('different branch counts give equal weight to each actual decision, with correct perspective',()=>{
  const win={y:0,replacement:1}
  const loss={y:1,replacement:0}
  const report=measureFutures([
    {side:'p',...win,delta:1,branches:[loss,loss,loss]},
    {side:'z',...loss,delta:1},
    {side:'p',y:0,replacement:0,delta:0}
  ])
  assert.equal(report.paired,6)
  assert.equal(report.wins,2)
  assert.equal(report.losses,3)
  assert.equal(report.stable,1)
  assert.equal(report.positive,1)
  assert.equal(report.negative,1)
  assert.equal(report.reversed,1)
  assert.equal(report.tied,1)
  assert.equal(report.mean,1/6)
  assert.ok(report.se>0)
  assert.equal(measureFutures([]).mean,null)
  assert.equal(measureFutures([{side:'p',...win,delta:1}]).se,null)
  for(const futures of [-1,0,34,1.5])assert.throws(()=>configuration({futures}))
  assert.equal(configuration({futures:33}).futures,33)
})

test('continuations start after the same committed order, are deterministic and leave the recorded game intact',async()=>{
  const e=await engine(null),seed=21300000,flip=0,game=roll(e,seed,flip,{brief:true})
  const target=game.moves.findLastIndex(m=>m[1]<=game.end-6*e.TICK_RATE&&m[1]>=game.start&&m[2]===3)
  assert.ok(target>0)
  const {original,marks}=collect(e,seed,flip,({side,i})=>side&&i===target?'final':null)
  assert.equal(marks.length,1)
  const [mark]=marks,clean=structuredClone(mark.memory)
  assert.deepEqual(original.moves,game.moves)
  const altered=[]
  for(const future of [1,2]){
    let first
    const r=resume(mark,undefined,mark.tick+2,{future,boundary(g,t){
      if(t===1)first=[g.seed,g.p.money,g.z.money,g.p.deck.slice(),g.z.deck.slice()]
    }})
    assert.deepEqual(r.moves[0],game.moves[target])
    assert.ok(first)
    altered.push(first)
  }
  assert.notEqual(altered[0][0],altered[1][0])
  assert.deepEqual(altered[0].slice(1),altered[1].slice(1))
  assert.throws(()=>resume(mark,null,mark.tick+1,{future:-2}))
  assert.deepEqual(matchedFutures(mark,null,0),[])
  assert.throws(()=>matchedFutures(mark,null,33))
  const paired=matchedFutures(mark,null,1,{repeat:true})
  assert.equal(paired.length,1)
  for(const [seconds,a,b] of paired[0].pairs){
    assert.ok([3,7,15,30,60].includes(seconds))
    assert.equal(a.length,dimensions);assert.equal(b.length,dimensions)
    assert.notDeepEqual(a,b)
  }
  assert.deepEqual(mark.memory,clean)
  verify(mark,original)
})
