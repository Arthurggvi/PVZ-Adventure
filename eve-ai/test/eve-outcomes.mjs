import assert from 'node:assert/strict'
import {interval,population} from '../tools/eve-outcomes.mjs'
const now='2026-12-31T21:00:00.000Z',ai='e'.repeat(16),rules='1'.repeat(16),version={ai,rules}
const r={mode:'eve',n:10,wins:9,ai,rules,player:'z'}
assert.equal(interval(0,0).rate,null)
assert.deepEqual(interval(9,10),{w:9,n:10,rate:90,lo:59.6,hi:98.2})
assert.deepEqual(interval(0,100),{w:0,n:100,rate:0,lo:0,hi:3.7})
for(const arg of [[-1,7],[8,7],[.5,8],[1,0]])assert.throws(()=>interval(...arg))
const a=population([r,{...r,mode:'pvp',player:'',ai:''},{...r,mode:'prior'},
 {...r,ai:'f'.repeat(16)},{...r,rules:'2'.repeat(16)},
 {...r,player:'p',n:4,wins:1}],version,now)
assert.deepEqual(a.all,interval(10,14))
assert.deepEqual(a.z,interval(1,4))
assert.deepEqual(a.p,interval(9,10))
assert.equal(a.duels,10)
assert.equal(population([],version,now).all.n,0)
assert.throws(()=>population([{...r,player:''}],version,now))
console.log('PASS verified cohort, side inversion, old cohorts and PvP separated, intervals')
