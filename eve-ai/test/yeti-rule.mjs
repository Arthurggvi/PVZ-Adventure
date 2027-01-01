import assert from 'node:assert/strict'
import test from 'node:test'
import {TICK_RATE as HZ} from '../shared/cards.js'
import {createMatch,advance} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {roll} from '../shared/zombie-placement.js'

function scenario(x,rng=1){
 const g=createMatch('turn',{tarot:false})
 g.phase='battle'
 setupField(g)
 g.tick=1000;g.skyCS=g.star.next=1e8;g.units=[]
 const u=summoned(g,'yeti',x,2)
 g.rng=rng;u.runAt=g.tick+1
 return {g,u}
}
test('Yeti waits for file E, keeps its cadence and never rolls early',()=>{
 for(const x of [8.93,6.2,5,4.501,4.5]){
   const {g,u}=scenario(x)
   advance(g)
   assert(!u.retreat)
   assert.equal(g.rng,1)
   assert.equal(u.runAt,g.tick+Math.round(1.65/.7*HZ))
 }
 for(const x of [4.499,4,2,.1]){
   const {g,u}=scenario(x)
   advance(g)
   assert(u.retreat&&u.x>x)
 }
})
test('Exactly the first tenth of the original uniform roll turns back',()=>{
 // Cover ten strata, including both sides of the new 10% boundary.
 const cases=[1,1500,1600,2200,3200,5100,7800,9000,11000,12500,14400,16000]
 const coverage=new Set()
 for(const rng of cases){
   const next={rng},bucket=roll(next,10),{g,u}=scenario(4,rng)
   coverage.add(bucket)
   advance(g)
   assert.equal(!!u.retreat,bucket===0)
   assert.equal(g.rng,next.rng)
 }
 assert.equal(coverage.size,10)
})
test('Retreating snowman attacks to the right, resumes travel and is not a door breach',()=>{
 const {g,u}=scenario(4.43)
 const old=summoned(g,'nut',4,2),a=summoned(g,'sun',5,2),b=summoned(g,'sun',6,2)
 const hp=old.hp
 g.carts[2]=0;g.guard.p=0
 advance(g)
 assert(u.retreat)
 const snap=structuredClone(g)
 for(const v of [a,b]){
   let n=0
   while(!u.biting&&n++<55)advance(g)
   assert.equal(u.biting,v.uid)
   const x=u.x
   advance(g,8)
   assert.equal(u.x,x);assert(v.hp<300)
   assert.equal(old.hp,hp)
   while(v.hp>0&&n++<150)advance(g)
   assert(v.hp<=0)
   assert(!u.biting)
   advance(g,2);assert(u.x>x)
 }
 advance(snap,g.tick-snap.tick)
 assert.deepEqual(snap,g)
 assert.equal(g.phase,'battle')
 assert.equal(g.z.stat.broken,0)
})
