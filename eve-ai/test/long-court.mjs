// Standard seven-slot court. Reserve, credit and chess clocks run inside
// the public deterministic match, never in drawing or the practice pilot.
import test from 'node:test'
import assert from 'node:assert/strict'
import {act,advance,createMatch} from '../shared/match.js'
import {setupField,cooldown} from '../shared/battle.js'
import {TICK_RATE as H,TARGET_HP,SUDDEN,CARDS as C,START_FUNDS} from '../shared/cards.js'
import {guards,GUARDS,GUARD_INCOME,COUNTER_WIND,COUNTER_STEP,heavySaving} from '../shared/pace.js'
import {price} from '../shared/tarot.js'
import {target,summoned} from '../shared/field.js'
import {beginFinish,photoFinish} from '../shared/finish.js'
import {carts} from '../shared/mowers.js'
import {starsFor} from '../shared/chess.js'
import {reserveWindow} from '../solo/investment.js'

function field(p='',z=''){
 const g=createMatch('court-pace',{tarot:false})
 g.phase='battle';g.tick=g.start=500
 g.p.deck.push('pea','nut','cherry','corn','citron','melon')
 g.z.deck.push('basic','door','giant','football','yeti','loom')
 g.p.tarot=p;g.z.tarot=z
 setupField(g)
 g.units=[];g.skyCS=1e9
 return g
}
const at=(g,t)=>{g.tick=g.start+Math.round(t*H)}
test('守门先破车，再破门扣一次后备，同一批不会连扣，过路补车',()=>{
 const g=field()
 assert.equal(guards(g,'p'),10)
 assert.equal(guards(g,'z'),GUARDS)
 assert.deepEqual([g.p.money,g.z.money],[100,100])
 const first=summoned(g,'basic',-.5,1)
 assert.equal(carts(g),false)
 assert(first.hp<=0)
 assert.equal(g.guard.p,GUARDS)
 advance(g,85)
 assert.equal(g.carts[1],0)
 const a=summoned(g,'basic',-1.2,1),b=summoned(g,'basic',-1.3,1)
 assert.equal(carts(g),false)
 assert(a.hp<=0&&b.hp<=0)
 assert.equal(g.guard.p,GUARDS-1)
 assert.equal(g.p.money,100+GUARD_INCOME)
 const copy=structuredClone(g)
 advance(g,90);advance(copy,90)
 assert.deepEqual(copy,g)
 assert.equal(g.carts[1],1)
 assert.equal(g.z.stat.broken,0)
 g.guard.p=0;g.carts[1]=0
 summoned(g,'basic',-1.4,1);advance(g)
 assert.equal(g.winner,'z')
})
test('守靶的反击逐列结算，可换路，保留经济单位，读档一致',()=>{
 const g=field()
 const cash=summoned(g,'sun',0,2),front=summoned(g,'pea',5,2)
 const back=summoned(g,'pea',1,2),other=summoned(g,'pea',1,1)
 target(g,2,TARGET_HP-1)
 assert.equal(g.guard.z,GUARDS)
 target(g,2,2)
 assert.equal(g.guard.z,GUARDS-1)
 assert.equal(g.z.money,START_FUNDS+GUARD_INCOME)
 assert.equal(g.targets[2],TARGET_HP)
 assert.equal(g.p.stat.broken,0)
 advance(g,COUNTER_WIND+COUNTER_STEP*3-1)
 assert(front.hp>0)
 advance(g)
 assert(front.hp<=0&&back.hp>0)
 back.y=3
 const fork=JSON.parse(JSON.stringify(g))
 advance(g,70);advance(fork,70)
 assert.deepEqual(JSON.parse(JSON.stringify(g)),fork)
 assert(cash.hp>0&&other.hp>0&&back.hp>0)
 assert(!g.replies)
})
test('同帧只把真正损失的靶子算入终局照片',()=>{
 const g=field()
 g.guard.p=0;g.guard.z=1;g.p.stat.broken=2
 g.targets[3]=g.targets[4]=0
 summoned(g,'basic',-.8,2)
 beginFinish(g)
 const f=g.finishCheck
 assert(f)
 f.door=.3
 target(g,0,TARGET_HP,null,.1)
 target(g,1,TARGET_HP,null,.7)
 assert.equal(g.p.stat.broken,3)
 assert.equal(photoFinish(f),'z')
})
test('重子折扣按战斗时钟和基础费用计算，跨牌共享，只在合法出牌时消耗',()=>{
 const g=field()
 assert.equal(heavySaving(C.pea,900),0)
 for(const k of ['blackGeneral','whiteDuke']){
   assert.equal(C[k].cost,1500)
   assert.equal(heavySaving(C[k],899.95),725)
   assert.equal(heavySaving(C[k],900),750)
   assert.equal(heavySaving(C[k],1800),750)
 }
 at(g,89.95)
 assert.equal(price(g,'p','citron'),175)
 const flat=()=>({mean:125})
 assert.equal(reserveWindow(g,'p','citron',flat,0,30),Infinity)
 assert.equal(reserveWindow(g,'p','citron',flat,0,31),30.05)
 at(g,90)
 assert.equal(price(g,'p','citron'),150)
 assert.equal(price(g,'p','cherry'),125)
 at(g,150)
 assert.equal(price(g,'p','citron'),100)
 assert.equal(price(g,'p','cherry'),75)
 assert(act(g,'p',{kind:'play',id:'citron',x:8,y:2}))
 assert.equal(price(g,'p','cherry'),75)
 assert.equal(act(g,'p',{kind:'play',id:'citron',x:1,y:2}),'')
 assert.equal(g.p.money,0)
 assert.equal(price(g,'p','cherry'),150)
 assert.equal(price(g,'z','giant'),125)
 at(g,180)
 assert.equal(price(g,'p','cherry'),125)
})
test('布阵期只放慢低费进攻牌，已有冷却不重算，第一次棋技仍在60秒',()=>{
 const g=field('star')
 assert.equal(g.p.cd.pea,g.start)
 assert.equal(cooldown(g,'pea'),263)
 for(const k of ['sun','twin','grave','coffee','nut','iceberg','mine','cherry','repeat','gatling','giant']){
   assert.equal(cooldown(g,k),C[k].cd*H,k)
 }
 assert.equal(g.star.next,g.start+60*H)
 advance(g,60*H-1)
 assert.equal(g.star.wave,0)
 advance(g)
 assert.equal(g.star.face.length,3)
 assert.equal(starsFor(g,'p').face.length,5)
 assert.equal(g.star.next,g.tick+45*H)
 at(g,180)
 assert.equal(act(g,'p',{kind:'play',id:'pea',x:1,y:0}),'')
 const due=g.p.cd.pea
 advance(g,100)
 assert.equal(g.p.cd.pea,due)
 at(g,300)
 assert.equal(cooldown(g,'pea'),207)
 at(g,420)
 assert.equal(cooldown(g,'pea'),150)
})
test('决胜撤后备，双方空门和三靶仍按原规则判负，不靠时钟判胜',()=>{
 for(const side of ['p','z']){
   const g=field()
   assert.equal(SUDDEN,540*H)
   g.tick=g.start+SUDDEN
   advance(g)
   assert(g.sudden&&!g.winner)
   assert.equal(guards(g,'p')+guards(g,'z'),0)
   if(side==='p')for(const y of [0,1,2])target(g,y,TARGET_HP)
   else{g.carts[2]=0;summoned(g,'basic',-1.5,2)}
   advance(g)
   assert.equal(g.winner,side)
 }
})

test('棋技首轮 60 秒，普通此后恒为 45 秒，星星最高双倍，撤防不打断轮次',()=>{
 const g=field('star'),dial=s=>starsFor(g,s),waves=[]
 let prev=0
 for(let t=0;t<=660*H;t++){
   if(t)advance(g,1)
   const normal=dial('z'),fast=dial('p')
   if(normal.wave!==prev){
     prev=normal.wave
     waves.push((g.tick-g.start)/H)
     assert.equal(normal.next-g.tick,45*H)
   }
   if(t<60*H)assert.equal(fast.wave,0)
   if(fast.at===g.tick){
     const rate=1+Math.min(4,Math.floor(t/(H*120)))*.25
     assert.equal(fast.next-g.tick,Math.ceil(45*H/rate))
   }
 }
 assert(g.sudden)
 assert.deepEqual(waves,Array.from({length:14},(_,i)=>60+i*45))
 assert.equal(dial('p').next-dial('p').at,22.5*H)
})
