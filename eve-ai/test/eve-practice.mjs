import assert from 'node:assert/strict'
import {practiceSeat,userSeat,sampleId} from '../tools/eve-practice-core.mjs'
import {mkdtempDisposableSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {freeze} from '../tools/eve-lab.mjs'
const basis=process.argv[2]||'current'
if(!process.argv[2]){
  const local=mkdtempDisposableSync(join(tmpdir(),'eve-practice-'))
  process.once('exit',()=>local.remove())
  process.env.STAR_LAB=local.path
  freeze(basis)
}
const judge=await practiceSeat(basis),pilot=await userSeat(basis)
let n=7382603
assert.match(sampleId(n),/^[a-f0-9]{32}$/)
assert.notEqual(sampleId(n),sampleId(n+1))
for(const [side,tarot] of [['z','world'],['p','sun']]){
 const plan={side,tarot,pick:side==='z'?['pea','electric']:['basic','bobsled'],
   ban:side==='z'?['paper']:['corn'],sequence:side==='z'?[[1,'sun',1,2]]:[[2,'grave',8,0]]}
 while(!judge.eligible(plan,n))n++
 const a=judge.play(pilot,plan,n,60)
 assert(a.audit&&a.active!==0&&!a.unfinished)
 assert.equal(side==='z'?a.tp:a.tz,tarot)
 if(tarot==='world')assert.equal(a.dp.length,10)
 assert.deepEqual(a,judge.play(pilot,plan,n,60))
 console.log(side,a.ticks,a.moves,a.failed)
 n++
}