import assert from 'node:assert/strict'
import test from 'node:test'
import {createMatch,act} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {SUDDEN,GOAL,others,TICK_RATE as H} from '../shared/cards.js'
import {PAWN,starsFor,STAR_INTERVAL} from '../shared/chess.js'
import {seconds} from '../shared/promotion-book.js'
import {inspect} from '../solo/board.js'
import {perception} from '../solo/perception.js'
import {longRank} from '../solo/end-rank.js'

function stall(side,key,level=0){
 const g=createMatch('long-game',{fixed:true}),b={side}
 g.phase='battle'
 g.start=g.tick=100
 const hand=g[side]
 hand.deck.push(key)
 setupField(g)
 g.units=[]
 hand.levels[key]=level
 hand.money=420
 const go=(board={})=>{
   const v=perception(g,side),copy=structuredClone(g)
   const cmd=longRank(v,b,{...inspect(v),...board})
   assert.deepEqual(g,copy)
   return cmd
 }
 assert.equal(go(),undefined)
 assert(!b.stalemate)
 g.sudden=true
 g.tick+=SUDDEN+1
 assert.equal(go(),undefined)
 const book=starsFor(g,side)
 const gap=2*STAR_INTERVAL
 const elapse=t=>{
   g.tick+=t
   Object.assign(book,{wave:17,face:[PAWN],next:g.tick+5})
 }
 elapse(gap-1)
 hand.stat.byCard[key]=8
 assert.equal(go(),undefined)
 elapse(1)
 return {g,b,key,side,book,hand,go,elapse}
}
for(const [side,key] of [['p','repeat'],['z','bobsled'],['z','bucket'],['z','icecar']]){
 test(side+' '+key+' chooses a legal repeat purchase at each rank',()=>{
   for(let rank=0;rank<=seconds.length;rank++){
     const {g,go,hand,elapse}=stall(side,key,rank)
     elapse(2*STAR_INTERVAL)
     hand.stat.byCard[key]+=10
     const cmd=go()
     if(rank===seconds.length)assert(!cmd)
     else{
       assert.deepEqual(cmd,{kind:'skill',wave:17,sign:PAWN,key})
       assert.equal(act(g,side,cmd),'')
       assert.equal(hand.training.until,g.tick+H*seconds[rank])
       assert(!go())
     }
   }
 })
 test(key+' respects public emergencies, current targets and ongoing upgrades',()=>{
   const {g,b,go,book,hand,elapse}=stall(side,key)
   assert(go())
   assert(!go({threat:2}))
   for(const field of ['strike','return','repair','cast','training']){
      hand[field]={}
      assert(!go())
      hand[field]=null
   }
   g[others(side)].cast={}
   assert(!go())
   g[others(side)].cast=null
   hand.cd[key]=g.tick+2*STAR_INTERVAL
   assert(!go())
   hand.cd[key]=g.tick
   book.face=[]
   assert(!go())
   book.face=[PAWN]
   hand.ability=g.tick+2
   assert(!go())
   hand.ability=0
   hand.stat.byCard[key]=0
   assert(!go())
   hand.stat.byCard[key]=9
   assert(go())
   g.p.stat.broken=GOAL-1
   assert(!go())
   assert.equal(b.stalemate.since,g.tick)
   elapse(2*STAR_INTERVAL)
   assert(!go())
   hand.stat.byCard[key]+=8
   assert(go())
   assert(!go({finish:3}))
 })
}
test('no investment in a missing promotion path, economy or only infrequent purchases',()=>{
 for(const [side,k] of [['z','blackGeneral'],['z','grave'],['p','sun'],['p','repeat']]){
   const {go,hand}=stall(side,k)
   hand.stat.byCard[k]=k==='repeat'?1:8
   assert(!go())
 }
})
