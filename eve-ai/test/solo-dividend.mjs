import test from 'node:test'
import assert from 'node:assert/strict'
import {setupField} from '../shared/battle.js'
import {createMatch,act,advance} from '../shared/match.js'
import {PICKS,CARDS,BASE,SUDDEN,TICK_RATE as H} from '../shared/cards.js'
import {PAWN,starsFor,STAR_INTERVAL} from '../shared/chess.js'
import {seconds} from '../shared/promotion-book.js'
import {inspect} from '../solo/board.js'
import {perception} from '../solo/perception.js'
import {recurring,promotionContext} from '../solo/promotion-value.js'
import {veteran} from '../solo/veteran.js'
import {stars} from '../solo/stars.js'

function scenario(s='z',tarot=''){
 const g=createMatch('dividends',{tarot:false})
 g.start=g.tick=130
 g.phase='battle'
 g.p.deck.push('pea','repeat','nut','puff','coffee','cabbage')
 g.z.deck.push('paper','icecar','football','basic','giant','door')
 g[s].tarot=tarot
 setupField(g)
 g.tick+=H*105
 Object.assign(starsFor(g,s),{wave:2,tier:1,face:[PAWN],at:g.tick,next:g.tick+STAR_INTERVAL})
 g[s].money=200
 g[s].stat.byCard[BASE[s]]=8
 const score=(key,patch={},quick=false)=>{
   const view=perception(g,s),rows={...inspect(view),...patch}
   const ctx=promotionContext(view,s,rows)
   const before=quick?null:structuredClone(view)
   const v=s==='z'?veteran(view,rows,ctx,key):recurring(view,s,rows,ctx,key)
   if(!quick)assert.deepEqual(view,before)
   return v
 }
 const menu=level=>{
   const v=perception(g,s),result=[]
   stars(v,s,inspect(v),{side:s,level},(score,cmd)=>result.push({score,cmd}))
   return result
 }
 return {g,score,menu,team:g[s]}
}

test('Production value uses the number of future deployments and actual rank time',()=>{
 const {g,score,team}=scenario('p')
 const early=score('sun')
 assert(early>0)
 assert.equal(score('pea'),0)
 const n=team.stat.byCard.sun
 team.stat.byCard.sun=1
 assert(score('sun')<early)
 team.stat.byCard.sun=n
 team.levels.sun=1
 assert(score('sun')>early)
 g.tick=g.start+SUDDEN-seconds[1]*H
 assert.equal(score('sun'),0)
 g.tick-=H*5
 assert(score('sun')<early)
 g.sudden=true
 assert.equal(score('sun'),0)
})

test('A repeated charge can benefit from later ranks, but cannot outlive its window',()=>{
 const {g,score,team}=scenario()
 team.stat.byCard.football=3
 const value=score('football')
 assert(value>0)
 team.stat.byCard.football=0
 assert(score('football')<value)
 assert.equal(score('grave'),0)
 assert.equal(score('bungee'),0)
 assert.equal(score('football',{threat:2}),0)
 g.p.stat.broken=2
 assert.equal(score('football',{finish:4}),0)
 g.p.stat.broken=0
 team.cd.football=g.start+SUDDEN
 assert.equal(score('football'),0)
 team.cd.football=0
 team.levels.football=seconds.length
 assert.equal(score('football'),0)
})

test('The full roster has finite, nonnegative values, including missing special traits',()=>{
 for(const side of ['p','z']){
   const {score,team}=scenario(side)
   for(const k of [BASE[side],...PICKS[side]]){
     for(let rank=0;rank<=seconds.length;rank++){
       team.levels[k]=rank
       const v=score(k,{},true)
       assert(Number.isFinite(v)&&v>=0,k+' rank '+rank)
       if(rank===seconds.length)assert.equal(v,0)
     }
     team.levels[k]=0
   }
 }
})

test('Only Eve bids extra. A bid must still wait for a real pawn and a new body',()=>{
 for(const s of ['p','z']){
   const {g,team,menu}=scenario(s)
   const key=s==='p'?'sun':'paper'
   const available=level=>menu(level).find(x=>x.cmd.key===key)
   assert(available(3).score>(available(2)?.score||0))
   const move=available(3).cmd
   assert.equal(act(g,s,move),'')
   assert.equal(available(3),undefined)
   const placed=g.units.filter(u=>u.key===BASE[s])
   advance(g,H*seconds[0]-1)
   assert(!team.levels[key])
   advance(g,1)
   assert.equal(team.levels[key],1)
   assert(placed.every(u=>!u.level))
   assert.equal(CARDS[key].cost,50)
 }
})
