import test from 'node:test'
import assert from 'node:assert/strict'
import {opponents,splitRival} from '../tools/eve-opponents.mjs'
import {stream} from '../solo/random.js'
const pool=['t:1','t:2','t','u']
test('frozen policies use only supported levels with a full-strength opponent',()=>{
 assert.deepEqual(splitRival('alpha_beta'),{tag:'alpha_beta',level:3})
 assert.deepEqual(splitRival('alpha:2'),{tag:'alpha',level:2})
 for(const s of ['x:0','x:4','x:3:1','a.b'])assert.throws(()=>splitRival(s))
 assert.deepEqual(splitRival('freeze:2@session/8/15r'),{tag:'freeze',level:2,drill:{source:'session',index:8,limit:15,reverse:true}})
 for(const s of ['f@g/1/61','f@g/1/0','f@../h/1/15','f@g/n/45'])assert.throws(()=>splitRival(s))
 assert.throws(()=>opponents(['a:1','a:2']))
 assert.throws(()=>opponents(['b','b']))
})
test('one anchor per completed deal, no challengers in the mix',()=>{
 const q=opponents(pool)
 assert.throws(()=>q.update([{seed:1,who:0,win:0,j:2}]))
 const r={seed:3,who:3,win:1,j:1}
 assert.throws(()=>q.update([r,r]))
 assert.throws(()=>q.update([{...r,win:undefined}]))
 assert.deepEqual(q.rates(),[.5,.5,.5,.5])
})
test('mid-table opponents receive practice while hard challengers retain weight',()=>{
 const q=opponents(pool)
 const data=Array.from({length:400},(_,i)=>({
  seed:70001+i,who:i%4,j:1,win:i%4===0||i%4===2?1:i%4===3?0:+(i%8===1)
 }))
 q.update(data)
 const p=q.weights()
 assert(Math.abs(p.reduce((a,b)=>a+b)-1)<1e-12)
 assert(p[1]>p[0]&&p[3]>p[2]&&Math.min(...p)>=.15/p.length)
 const a=q.draw(128,stream('stratified'))
 assert.deepEqual(a,q.draw(128,stream('stratified')))
 assert(a.every(i=>i>=0&&i<pool.length))
 for(let k=0;k<p.length;k++)assert(Math.abs(a.filter(j=>j===k).length-128*p[k])<=1)
 const before=q.rates()[0]
 q.update([])
 assert(q.rates()[0]<before)
})