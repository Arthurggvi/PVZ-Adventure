import assert from 'node:assert/strict'
import {roll,engine} from '../tools/eve-lab.mjs'
import {battleRunner} from '../tools/eve-battle-run.mjs'
const e=await engine(process.argv[2]??null)
const other=process.argv[3]?await engine(process.argv[3]):e
const {run,stats}=battleRunner(e,[other])
const stable=({ms,...d})=>d
let used=0
for(const [n,flip] of [[18700003,1],[18700029,0],[18700011,1],[18700137,0]]){
 const d=roll(e,n,flip,{brief:true,other})
 const reference=run(0,n,flip,null)
 const repeat=run(0,n,flip,null)
 assert.deepEqual(stable(d),stable(reference))
 assert.deepEqual(stable(d),stable(repeat))
 console.log(d.seed,flip,d.tp,d.tz,d.moves.length,Math.round(reference.ms),Math.round(repeat.ms))
 used+=repeat.moves.length
}
assert.deepEqual(stats(),{hit:4,miss:4})
console.log('Reused draft matches fresh for',used,'commands')