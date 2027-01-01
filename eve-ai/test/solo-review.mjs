import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch,advance,act} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {session} from '../solo/session.js'
import {recordAction} from '../evaluation/action.js'
import {review} from '../evaluation/review.js'
import {classify,confirm} from '../evaluation/classify.js'
import {position} from '../evaluation/position.js'
import {scoreField} from '../evaluation/search.js'
const score=scoreField(position)
function door(y=1,x=-.52){
 const g=createMatch('public',{tarot:false})
 g.phase='battle';g.tick=g.start=0
 g.p.deck=['sun','pea','nut','pepper','repeat','corn','snow']
 g.z.deck=['grave','basic','bucket','football','pole','cone','door']
 setupField(g);g.units=[];g.tick=51*20;g.p.money=150;g.z.money=0;g.p.cd={}
 g.carts[y]=0;g.guard.p=g.guard.z=0
 for(const k of g.z.deck)g.z.cd[k]=g.tick+900
 summoned(g,'basic',x,y)
 return g
}
const grade=(g,cmd,s='p')=>review(g,s,cmd,score,position.calibration)
test('same position, a forced escape versus a wasted last answer',()=>{
 for(const y of [1,2]){
   const g=door(y,-.58),prior=JSON.stringify(g)
   for(const x of [0,3]){
     const cmd={kind:'play',id:'pepper',x,y}
     const v=grade(g,cmd)
     assert.equal(v.grade,'brilliant');assert(v.save&&v.gain>.2)
     assert(v.consensus.confirmed&&v.consensus.votes>=3)
     const a=structuredClone(g)
     assert.equal(act(a,'p',cmd),'');advance(a,140)
     assert.equal(a.phase,'battle')
   }
   const other={kind:'play',id:'nut',x:3,y:4}
   const q=grade(g,other)
   assert.equal(q.grade,'blunder');assert(q.loss>.2)
   assert(q.consensus.confirmed&&q.consensus.votes>=3)
   assert.equal(JSON.stringify(g),prior)
   assert.equal(act(g,'p',other),'');advance(g,140)
   assert.equal(g.winner,'z')
 }
})
test('six ticks to follow up can save a door that twelve ticks cannot',()=>{
  const cmd={kind:'play',id:'pepper',x:3,y:1},g=door(1,-.52)
  const r=review(g,'p',cmd,score,position.calibration,true)
  assert.equal(r.grade,'brilliant')
  assert(!r.save&&r.gain>.2)
  assert.equal(r.lines,r.comparison.length)
  assert.deepEqual(r.comparison[0].move,cmd)
  assert.equal(r.comparison[1].move,null)
  assert.deepEqual(r.comparison[1].samples.map(p=>p>0),[true,false,false])
  assert.equal(grade(g,cmd).comparison,undefined)
  for(const dt of [6,12,29]){
    const board=structuredClone(g)
    advance(board,dt)
    if(board.phase==='battle')act(board,'p',cmd)
    advance(board,140-dt)
    assert.equal(board.phase,dt===6?'battle':'over')
  }
})
test('a game already lost in all lines cannot manufacture a blunder',()=>{
 const a=grade(door(1,-.77),{kind:'play',id:'pea',x:2,y:3})
 assert.equal(a.grade,'normal')
 assert.equal(a.loss,0)
})
test('a matched pair must confirm the opportunity cost, a swing alone never suffices',()=>{
 const row=(x,y=x)=>[x,y].map(chance=>({chance,end:chance===1?1:chance===0?-1:0}))
 const check=(a,b,c,word)=>assert.equal(classify([a,b,c],.49).grade,word)
 check(row(0),row(0),row(.01),'normal')
 check(row(0),row(.01),row(.05,.045),'normal')
 check(row(0),row(.06),row(.12),'mistake')
 check(row(0),row(.04),row(.24),'blunder')
 check(row(.11),row(.12),row(.1),'normal')
 check(row(.47),row(.49),row(.55),'inaccurate')
 check(row(.31),row(.44),row(.41),'mistake')
 check(row(.51),row(.51),row(1),'miss')
 check(row(.32),row(.6),row(.59),'blunder')
 check(row(.56),row(.5),row(.57),'good')
 check(row(.68),row(0),row(0),'brilliant')
 check(row(.4,.55),row(.48),row(.78,.16),'normal')
 assert.equal(classify([row(.5),row(NaN)],.5),null)
})
test('show a blunder only when the same alternative wins over at least three judges',()=>{
 const prior=[.49,.49,.49,.49]
 const row=(chance,opinions=Array(4).fill(chance))=>[0,1].map(()=>({chance,end:0,opinions}))
 const act=row(.25),wait=row(.22),split=row(.51,[.61,.60,.39,.40])
 const result=confirm([act,wait,split],.49,prior)
 assert.equal(result.grade,'mistake')
 assert.deepEqual(result.consensus,{votes:2,total:4,confirmed:false})
 const other=row(.50,[.39,.40,.61,.60])
 assert.equal(confirm([act,wait,split,other],.49,prior).grade,'mistake')
 const clear=row(.525,[.61,.60,.50,.39])
 const strong=confirm([act,wait,clear],.49,prior)
 assert.equal(strong.grade,'blunder')
 assert.deepEqual(strong.consensus,{votes:3,total:4,confirmed:true})
 assert.equal(confirm([act,wait,clear],.49,prior.slice(0,2)).grade,'mistake')
 assert.equal(confirm([act,wait,clear],.49).grade,'mistake')
 const sacrifice=row(.68,[.89,.82,.51,.5])
 assert.equal(confirm([sacrifice,row(.5),row(.46)],.43,prior.map(()=>.43)).grade,'good')
})
test('member diagnostics leave the live estimate unchanged',()=>{
 for(const g of [door(),door(1,-.58)]){
  const members=[]
  assert.equal(score(g),score(g,undefined,members))
  assert.equal(members.length,4)
  assert(members.every(v=>Number.isFinite(v)&&Math.abs(v)<=5))
 }
})
test('receipts capture a pre-command position and delay hidden deployments',()=>{
 const g=door()
 g.z.money=100;g.z.cd={}
 let receipt
 const cmd={kind:'play',id:'basic',x:7,y:3}
 const commit=recordAction(g,'z',cmd,v=>receipt=v)
 assert.equal(receipt,undefined)
 const n=g.units.length
 assert.equal(act(g,'z',cmd),'')
 commit()
 assert.equal(receipt.g.units.length,n)
 assert.equal(receipt.g.z.money,100)
 assert.equal(receipt.g.seed,0)
 assert.equal(receipt.g.rng,0)
 assert(receipt.reveal>receipt.at)
 const copy=structuredClone(receipt)
 advance(g,60)
 assert.deepEqual(receipt,copy)
 const a=grade(copy.g,cmd,'z')
 assert(a&&a.probes>=4&&a.best>=a.chosen)
 assert.equal(grade(copy.g,{kind:'play',id:'not-a-card',x:7,y:3},'z'),null)
})
test('never grade rejected input, never depend on the observer for arbitration',()=>{
 let n=0
 const run=session({side:'p',seed:'92'.padStart(32,'0'),level:3,beforeCommand:()=>()=>{n++}})
 Object.assign(run.g,door())
 assert(run.human({kind:'play',id:'basic',x:1,y:0}));assert.equal(n,0)
 assert.equal(run.human({kind:'play',id:'pepper',x:1,y:1}),'');assert.equal(n,1)
 const other=session({side:'p',seed:'93'.padStart(32,'0'),level:3,beforeCommand:()=>{throw Error()}})
 Object.assign(other.g,door())
 assert.equal(other.human({kind:'play',id:'pepper',x:1,y:1}),'')
 assert.deepEqual(other.g,run.g)
})
