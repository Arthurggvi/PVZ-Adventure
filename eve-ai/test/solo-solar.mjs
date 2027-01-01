import assert from 'node:assert/strict'
import test from 'node:test'
import {createMatch} from '../shared/match.js'
import {CARDS as C,slots} from '../shared/cards.js'
import {opening} from '../solo/opening.js'
import {solar,disrupt,tempoPair} from '../solo/solar.js'
import {commitments} from '../solo/commitments.js'

function pick(hand=[],barred=[],customize=()=>{}){
  const g=createMatch('plant-ledger',{tarot:false})
  g.p.tarot='sun';g.z.tarot='star'
  g.turn='p';g.draftAction='pick'
  g.p.bans.push(...barred)
  g.p.deck.push(...hand)
  g.z.deck.push('basic','rocketimp')
  customize(g)
  const moves=opening(g,'p',3,()=>.5,null,7,null,0)
  commitments(g,'p',moves)
  const before=structuredClone(moves),frozen=structuredClone(g)
  solar(g,'p',moves)
  assert.deepEqual(g,frozen)
  assert.deepEqual(moves.map(m=>m.id).sort(),before.map(m=>m.id).sort())
  assert(moves.every((q,i)=>Number.isFinite(q.score)&&(!i||q.score<=moves[i-1].score)))
  const at=(a,k)=>a.find(m=>m.id===k)?.score
  return {g,moves,before,bump:k=>at(moves,k)-at(before,k)}
}
test('the paired rebate is rate-limited and needs a ready producer or ranged mushroom',()=>{
  assert(tempoPair(C.sunshroom)>tempoPair(C.scaredy))
  assert(tempoPair(C.scaredy)>0)
  for(const k of ['puff','coffee','freeze','doom','pepper','melon','pea','twin'])assert.equal(tempoPair(C[k]),0,k)
  assert(tempoPair({...C.sunshroom,cd:30})<tempoPair(C.sunshroom))
  assert.equal(tempoPair({...C.sunshroom,initial:60}),0)
})
test('the root stays responsive to bans and actual free slots',()=>{
  const p=pick([],['scaredy'])
  assert(p.bump('sunshroom')>0)
  assert(!p.moves.some(m=>m.id==='scaredy'))
  const h=pick([],['sunshroom'])
  assert(h.bump('scaredy')>0)
  const coffee=pick([],['coffee'])
  assert(coffee.bump('pea')>0)
  assert(!coffee.moves.some(m=>m.id==='coffee'))
  assert.equal(coffee.bump('scaredy'),0)
  const full=pick(['corn','pea','nut','snap','cabbage'])
  assert.equal(slots(full.g,'p')-full.g.p.deck.length,1)
  assert.deepEqual(full.before,full.moves)
  const last=pick(['sunshroom','pea','nut','snap','cabbage'])
  assert(last.bump('coffee')>0)
  assert.equal(last.moves[0].id,'coffee')
})
test('the estimates adapt to complementary control, coverage and denial',()=>{
  const setup=pick(['sunshroom','coffee'])
  for(const k of ['repeat','snow','snap'])assert(setup.bump(k)>0)
  const denied=pick(['sunshroom','coffee'],['repeat','snow'])
  assert(!denied.moves.some(a=>a.id==='repeat'||a.id==='snow'))
  assert(denied.bump('snap')>0&&denied.bump('magic')>0)
  const notTwice=pick(['sunshroom','coffee','snap','repeat','snow'])
  assert(notTwice.bump('pea')<=setup.bump('pea'))
})
test('normal denials, style settings and other tarots use their own plans',()=>{
  for(const fn of [g=>{g.p.tarot='star'},g=>{g.p.tarot='death'},g=>{g.draftAction='ban'},g=>{g.spar={bot:'p',style:'rush',income:80,bans:6,aiBans:4}}]){
    const state=pick(['sunshroom'],[],fn)
    assert.deepEqual(state.before,state.moves)
  }
})

test('closing both openers enables upgrade and cycle coverage with real prerequisites',()=>{
  const closed=['scaredy','sunshroom']
  const first=pick([],closed)
  assert(first.bump('pea')>0&&first.bump('bloom')>0)
  assert(!first.moves.some(q=>q.id==='electric'))
  const armed=pick(['pea'],closed)
  for(const k of ['puff','bloom','snap','snow','electric'])assert(armed.bump(k)>0,k)
  const thin=pick(['pea','snap','bloom'],[...closed,'electric','snow'])
  assert(!thin.moves.some(q=>q.id==='electric'||q.id==='snow'))
  assert(thin.bump('puff')>0)
  const locked=pick(['scaredy','repeat','corn'],['coffee','pea'])
  assert(!locked.moves.some(q=>q.id==='coffee'||q.id==='electric'))
  assert(locked.bump('bloom')>0)
})
test('only consider the first two bans vs a visible Sun and keep all other legal choices',()=>{
  const menu=(p='sun',z='star',deck=[],bans=[],style='auto')=>{
    const g=createMatch('veto-reply',{tarot:false})
    g.p.tarot=p;g.z.tarot=z
    g.p.deck.push(...deck)
    g.p.bans.push(...bans)
    if(style!=='auto')g.spar={bot:'z',style,bans:4,aiBans:4}
    const a=opening(g,'z',3,()=>.5,null,7,null,0),old=structuredClone(a)
    const state=structuredClone(g)
    disrupt(g,'z',a)
    assert.deepEqual(g,state)
    assert.deepEqual(a.map(q=>q.id).sort(),old.map(q=>q.id).sort())
    return a.filter(q=>q.score>old.find(m=>q.id===m.id).score).map(q=>q.id).sort()
  }
  for(const t of ['star','death','sun'])assert.deepEqual(menu('sun',t),['scaredy','sunshroom'])
  assert.deepEqual(menu('sun','star',[],['sunshroom']),['scaredy'])
  for(const args of [['star'],['sun','world'],['sun','star',['pea','corn','snap']],['sun','death',[],['coffee']],['sun','star',[],[],'guard']])
    assert.deepEqual(menu(...args),[])
})
