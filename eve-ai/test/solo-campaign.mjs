import test from 'node:test'
import assert from 'node:assert/strict'
import {vote} from '../solo/campaign-vote.js'
import {checkpoint} from '../solo/campaign-model.js'
import {outlook,goals,periods,commandPlan,segment} from '../solo/campaign.js'
import {budget} from '../solo/treasury.js'
import {createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {RULE_VERSION} from '../shared/version.js'
import {inspect} from '../solo/board.js'
import {player} from '../solo/player.js'
import {learn,validate} from '../tools/eve-campaign-fit.mjs'
const game=()=>{
 const g=createMatch('data',{tarot:false})
 g.p.deck=['sun','pea','nut','cherry','repeat','corn','pumpkin']
 g.z.deck=['grave','basic','bucket','cone','door','flag','football']
 setupField(g)
 g.phase='battle'
 return g
}
test('objective fit rejects uncertain or incomplete forecasts',()=>{
 assert.equal(vote([],[]),undefined)
 assert.equal(vote([[[.2,.1,.3,.4]]],[NaN]),undefined)
 assert.equal(vote([[[.2,0,0,.1]],[[-.2,0,0,-.1]]],[]).choice,'')
 assert.equal(vote([[[.5,.1,0,0]],[[.4,.1,0,0]]],[]).choice,'spread')
 assert.deepEqual(learn([]),[])
 const rows=Array.from({length:120},(_,i)=>({seed:10001+i,x:[1,.2],y:[0,0,1,0],win:0}))
 assert.equal(validate(rows).up,rows.length)
})
test('public indicators and learned weights retain the training dimensions',()=>{
 assert.equal(checkpoint.rules,RULE_VERSION)
 assert.deepEqual(Object.keys(checkpoint.weights).sort(),['p2','z1'])
 for(const side of ['p','z'])for(const [i,t] of periods.entries()){
   const g=game()
   g.tick=g.start+t
   assert.equal(segment(t),i)
   if(t>0)assert.equal(segment(t-1),i-1)
   const o=inspect(g),saved=JSON.stringify(g)
   const x=outlook(g,side,o),v=budget(g,side,o)
   assert(x.every(Number.isFinite))
   assert(v>=0&&Number.isFinite(v))
   const model=checkpoint.weights[side+i]
   if(model){
     assert.equal(model.length,8)
     assert(model.every(group=>group.length===x.length+1&&group.every(w=>w.length===goals.length)))
     assert(vote(model,x)?.read.every(([mean,err])=>Number.isFinite(mean+err)))
   }
   const a=player(side,3,'test')
   const action={cmd:{kind:'skill',sign:1}}
   const list=[action]
   commandPlan(g,a,o,list)
   assert.deepEqual(list,[action])
   assert.equal(a.course.phase,i)
   assert.equal(JSON.stringify(g),saved)
   for(const lvl of [1,2]){
     const low=player(side,lvl,'test')
     commandPlan(g,low,o,list);assert(!low.course)
   }
   const custom=player(side,3,'test')
   g.spar={bot:side,style:'rush'}
   commandPlan(g,custom,o,list)
   assert(!custom.course)
 }
})