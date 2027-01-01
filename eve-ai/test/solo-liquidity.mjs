import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch} from '../shared/match.js'
import {CARDS as C} from '../shared/cards.js'
import {liquidity} from '../solo/liquidity.js'
import {counterDraft} from '../solo/paper.js'

const menu=(...ids)=>ids.map((id,i)=>({id,score:50-10*i}))
function setup(){
 const g=createMatch('liquidity',{tarot:false})
 g.z.tarot='sun';g.p.tarot='star'
 g.draftAction='pick'
 g.p.bans=['corn']
 return g
}
function pressure(){
 const g=setup()
 g.p.tarot='sun';g.p.deck.push('pea','electric','bloom','snap','puff')
 g.z.deck.push('basic','hazeLine','explorer','bobsled','football','neonpaper')
 return g
}
function check(g,moves,fn){
 const prev=structuredClone(g),allowed=moves.map(m=>m.id).sort()
 fn(g,moves)
 assert.deepEqual(g,prev)
 assert.deepEqual(moves.map(m=>m.id).sort(),allowed)
 assert(moves.every((m,i)=>Number.isFinite(m.score)&&(!i||m.score<=moves[i-1].score)))
 return moves
}
const adjust=(g,m)=>liquidity(g,'p',m)
test('prioritize a legal public answer to a revealed armored paper and obey the filtered pool',()=>{
 const g=pressure()
 for(const answer of ['squash','mine','cherry','pepper']){
   const m=check(g,menu('snow','repeat',answer),counterDraft)
   assert.equal(m[0].id,answer)
 }
 const ordinary=menu('snow','repeat','fume')
 assert.deepEqual(check(g,structuredClone(ordinary),counterDraft),ordinary)
 assert.deepEqual(check(g,[],counterDraft),[])
})
test('postpone to last pick, exclude private plans, and trust an existing answer',()=>{
 const plain=menu('snow','squash','mine')
 for(const edit of [g=>g.z.deck.pop(),g=>g.p.deck.pop(),g=>g.p.deck.push('torch'),
     g=>g.p.deck[3]='cherry',g=>g.p.deck[2]='melon',g=>g.draftAction='ban',g=>g.p.tarot='tower',
     g=>g.p.deck=['sun','twin','sunbean','sunshroom','iceberg','pea'],
     g=>g.spar={bot:'p',style:'guard'},g=>g.spar={bot:'p',style:'rush'}]){
   const g=pressure()
   edit(g)
   assert.deepEqual(check(g,structuredClone(plain),counterDraft),plain)
 }
})
test('cheap guns and emergency income only receive their marginal benefit once',()=>{
 const g=setup(),pool=()=>menu('squash','sunbean','pea')
 assert.equal(check(g,pool(),adjust)[0].id,'pea')
 g.p.deck.push('pea')
 assert.equal(check(g,pool(),adjust)[0].id,'sunbean')
 g.p.reserve=['sunbean']
 assert.deepEqual(check(g,pool(),adjust),pool())
})
test('opposing early ban changes reachable rush targets first and cheap shields on the second pass',()=>{
 const g=setup(),pool=()=>menu('ladder','door','imp','paper')
 g.draftAction='ban'
 assert.equal(check(g,pool(),adjust)[0].id,'imp')
 g.z.deck.push('basic','hazeLine','explorer')
 assert.equal(check(g,pool(),adjust)[0].id,'paper')
})
test('preserve other seats and styles, unrelated tarot pairs, and an open early stall',()=>{
 for(const edit of [g=>g.p.bans=[],g=>g.p.bans=['melon'],g=>g.p.tarot='sun',
     g=>g.z.tarot='star',g=>g.spar={bot:'p',style:'guard'},g=>g.spar={bot:'p',style:'rush'}]){
   const g=setup(),m=menu('squash','pea','sunbean')
   edit(g)
   assert.deepEqual(check(g,structuredClone(m),adjust),m)
 }
 const z=menu('basic','imp')
 assert.deepEqual(check(setup(),structuredClone(z),(g,m)=>liquidity(g,'z',m)),z)
})
test('every listed card is scored finitely on a legal side without modifying the game',()=>{
 for(const s of ['p','z']){
   const g=setup()
   if(s==='z')g.draftAction='ban'
   const cards=Object.keys(C).filter(id=>C[id].side===s)
   check(g,menu(...cards),adjust)
   if(s==='p')check(pressure(),menu(...cards),counterDraft)
   check(g,[],adjust)
 }
})
