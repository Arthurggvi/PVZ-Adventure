import test from 'node:test'
import assert from 'node:assert/strict'
import {readiness} from '../solo/readiness.js'
import {createMatch} from '../shared/match.js'
import {PICKS, CARDS as C} from '../shared/cards.js'
import {pickError} from '../shared/draft.js'

function scenario(){
  const g=createMatch('endgame',{tarot:false})
  g.draftAction='pick'
  g.p.deck=['sun','pea','sunbean','bloom','repeat','electric']
  g.z.deck=['grave','football','icecar','cone','bucket']
  return g
}
function evaluate(g,s='p'){
  const before=structuredClone(g)
  const moves=PICKS[s].filter(k=>!g[s].deck.includes(k)).map(id=>({id,score:10}))
  readiness(g,s,moves)
  assert.deepEqual(g,before)
  assert(moves.every(({score},i)=>Number.isFinite(score)&&(!i||score<=moves[i-1].score)))
  return Object.fromEntries(moves.map(({id,score})=>[id,score]))
}
test('Reserve an independent answer before three production cards lock at sudden death',()=>{
  const g=scenario()
  const scores=evaluate(g)
  for(const k of ['snow','pepperpult','citron']){
    assert.equal(pickError(g,'p',k),'')
    assert(scores[k]>scores.iceberg)
    assert(scores[k]>scores.gatling)
    assert(scores[k]>scores.twin)
  }
  assert(scores.twin<10)
  assert.equal(scores.scaredy,10)
  assert.equal(scores.winter,10)
  g.p.deck[2]='coffee'
  assert(evaluate(g).scaredy>scores.scaredy)
})
test('Only the final ordinary picks can change and explicit styles stay intact',()=>{
  const same=(g,s='p')=>assert(Object.values(evaluate(g,s)).every(score=>score===10))
  const g=scenario()
  same(g,'z')
  for(const style of ['rush','guard'])same({...g,spar:{bot:'p',style}})
  same({...g,draftAction:'ban'})
  for(const tarot of ['world','tower'])same({...g,p:{...g.p,tarot}})
  same({...g,p:{...g.p,deck:g.p.deck.slice(0,3)}})
  same({...g,p:{...g.p,deck:[...g.p.deck,'nut']}})
  assert(evaluate({...g,spar:{bot:'p',style:'auto'}}).snow>10)
})
test('Readiness does not reinstate a filtered option or mutate the legal set',()=>{
  const g=scenario()
  const moves=PICKS.p.filter(id=>!pickError(g,'p',id)).map(id=>({id,score:id==='snow'?-200:10}))
  assert(moves.every(q=>C[q.id].side==='p'))
  const keys=moves.map(q=>q.id).sort()
  readiness(g,'p',moves)
  assert.deepEqual(moves.map(q=>q.id).sort(),keys)
  assert.equal(moves.find(q=>q.id==='snow').score,-200)
})
