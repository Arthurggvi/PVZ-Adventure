import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch,advance} from '../shared/match.js'
import {TAROTS} from '../shared/tarot.js'
import {slots} from '../shared/cards.js'
import {openingBoard,openingTrust} from '../solo/opening-board.js'
import {visiblePosition} from '../solo/public-view.js'
import {equity} from '../solo/value.js'
import {withOpening,fitOpening} from '../tools/eve-opening-fit.mjs'

function play(p,z,legacy=false){
  const g=createMatch('opening-'+p+z,{tarot:false,legacyDraft:legacy})
  g.p.tarot=p
  g.z.tarot=z
  let left=40
  while(g.phase!=='battle'&&left-->0)advance(g,g.until-g.tick)
  assert.equal(g.phase,'battle')
  assert.equal(g.start,g.tick)
  for(const s of ['p','z'])assert.equal(g[s].deck.length,slots(g,s))
  return g
}
test('all paired tarot openings value the same public board as the first battle tick',()=>{
  for(const p of TAROTS)for(const z of TAROTS){
    const g=play(p,z)
    const h=openingBoard(g)
    assert.deepEqual(equity.vector(h),equity.vector(visiblePosition(g)),p+'/'+z)
    assert.equal(h.p.money,100);assert.equal(h.z.money,100)
    for(const s of ['p','z']){
      assert.deepEqual(h[s].deck,g[s].deck)
      assert.deepEqual(h[s].deck.map(k=>h[s].cd[k]-h.start),g[s].deck.map(k=>g[s].cd[k]-g.start))
    }
  }
  const old=play('','',true)
  assert.deepEqual(equity.vector(openingBoard(old)),equity.vector(visiblePosition(old)))
})
test('no private seed, world reserve, offers or arbiter fields participate',()=>{
  const g=play('world','strength')
  const sealed={p:{deck:g.p.deck,tarot:'world'},z:{deck:g.z.deck,tarot:'strength'}}
  const h=openingBoard(sealed)
  g.seed=42;g.rng=9;g.tick+=99;g.z.offers=['justice'];g.p.reserve=['pea']
  g.z.money=700;g.units.length=0
  assert.deepEqual(openingBoard(g),h)
  const prev=structuredClone(sealed)
  const leaf=openingTrust({share:1,z:[0,1,0]},equity,'z')
  assert.ok(Math.abs(leaf(sealed,-9)-equity.leaf(equity(h),0))<1e-12)
  assert.deepEqual(sealed,prev)
  sealed.z.deck.pop()
  assert.equal(openingBoard(sealed),null)
  assert.equal(leaf(sealed,.18),.18)
  assert.equal(openingTrust({},equity,'z'),null)
})
test('cache is per draft decision and preserves Strength lead order',()=>{
  const a=play('strength','world')
  const result=structuredClone(a)
  const p=result.p.deck
  ;[p[1],p[2]]=[p[2],p[1]]
  let runs=0
  const score=g=>{runs++;return g.p.deck[1]===a.p.deck[1]?1:-1}
  score.leaf=x=>x
  const judge=openingTrust({share:1,p:[.5,1,0]},score,'p')
  assert.equal(judge(a,2),2)
  assert.equal(judge(a,4),3)
  assert.equal(judge(result,2),0)
  assert.equal(runs,2)
})
test('small calibration packs retain parent search and fitted samples remain excluded from test',()=>{
  const parent={share:1,p:[.5,1,0],z:[.4,.9,0]},model={policy:{gain:50},meta:{seen:[11,19]}}
  const rows=Array.from({length:40},(_,i)=>({seed:20+5*Math.floor(i/2),y:i%2,p:0,z:.1,v:i%2?1:-1}))
  assert.equal(withOpening(model,[]),model)
  assert.deepEqual(withOpening(model,rows.slice(0,6),parent).policy.opening,parent)
  const next=withOpening(model,rows)
  assert.equal(next.meta.seen.length,22)
  assert.equal(next.meta.opening.games,40)
  assert.equal(next.policy.gain,model.policy.gain)
  for(const s of ['p','z'])assert.ok(next.policy.opening[s][1]>0)
  assert.deepEqual(model.meta.seen,[11,19])
  assert.throws(()=>fitOpening(rows,'x'))
  assert.throws(()=>fitOpening(rows.map(m=>({...m,v:NaN})),'p'))
})
