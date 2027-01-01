import {strict as assert} from 'node:assert'
import {engine,roll} from '../tools/eve-lab.mjs'
import {collect,resume,verify,tape} from '../tools/eve-resume.mjs'
import {stream} from '../solo/random.js'
const next=stream('resume'),expected=stream('resume'),at=tape(next),a=at(0),b=at(0)
for(let j=0;j<23;j++)assert.equal(a(),expected())
const c=at(a.at()),future=a()
for(let j=0;j<23;j++)b()
assert.equal(future,b())
assert.equal(future,c())
assert.equal(c(),a())
assert.throws(()=>at(-1))
assert.throws(()=>at(37))

const base=await engine(process.argv[2]||null),opp=process.argv[3]?await engine(process.argv[3]):base
const seed=21300000,flip=0
const raw=roll(base,seed,flip,{other:opp,brief:true})
const frames=new Set([raw.start,Math.floor((raw.start+raw.end)/2),raw.end-1])
assert(raw.w&&!raw.err.length)
const plan=new Set()
for(const s of ['p','z']){
  const j=raw.moves.findLastIndex(q=>q[0]===s&&q[1]>=raw.start&&q[2]===3)
  assert(j>0);plan.add(j)
}
const {original,marks}=collect(base,seed,flip,({g,side,i})=>{
  if(side?plan.has(i):frames.has(g.tick))return side||'tick'
},opp)
assert.equal(marks.length,5)
for(const k of ['moves','stats','w','end','profile','uses','visits','cash','err'])assert.deepEqual(original[k],raw[k])
for(const mark of marks.slice().reverse()){
  if(mark.side){
    const wait=resume(mark,null)
    assert.notDeepEqual(wait.moves,raw.moves.slice(mark.i))
    assert.deepEqual(resume(mark,null),wait)
  }else assert.throws(()=>resume(mark,null))
  verify(mark,raw)
}
console.log('Recovered 3 frame boundaries and both actors. Moves, results, ledger and search visits match.',raw.end,raw.moves.length)
