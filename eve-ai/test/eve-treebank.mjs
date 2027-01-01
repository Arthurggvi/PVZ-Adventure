import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {scoreField,positionTree,investigate} from '../evaluation/search.js'
import {visiblePosition} from '../evaluation/observe.js'
import {position} from '../evaluation/position.js'
import {openingBoard} from '../tools/eve-opening-value.mjs'
import {mapTree} from '../tools/eve-treebank.mjs'
import {scale} from '../solo/equity-input.js'
const scorer=scoreField(position)
function make(){
  const g=createMatch('public',{tarot:false})
  g.start=g.tick=560
  g.phase='battle'
  Object.assign(g.p,{deck:['sun','pea','nut','cherry','snow','repeat','corn'],tarot:'death'})
  Object.assign(g.z,{deck:['grave','basic','cone','bucket','football','dancer','ladder'],tarot:'star'})
  setupField(g)
  return g
}
test('completed draft projects a real opening without consulting private offers',()=>{
  const g=make(),first=scorer(visiblePosition(g))
  const raw=JSON.stringify(g)
  const projected=openingBoard(g)
  assert.deepEqual(projected.p.deck,g.p.deck)
  assert.equal(projected.p.money,100)
  assert.equal(projected.z.money,100)
  assert.equal(scorer(projected),first)
  assert.equal(JSON.stringify(g),raw)
  g.z.reserve=['imp'];g.p.offers=['emperor'];g.rng=77
  assert.deepEqual(openingBoard(g),projected)
  g.z.deck.pop()
  assert.equal(openingBoard(g),null)
})
test('cached quantized tree resolves to browser forecasts including terminal branches',()=>{
  for(const age of [0,300,540]){
    const g=make()
    g.tick+=age*20
    if(age){
      summoned(g,'football',age===300?2:0,0)
      g.carts[0]=0
      g.guard=undefined
    }
    const view=visiblePosition(g)
    const rows=[]
    const tree=positionTree(view,(v,o)=>{
      const x=scorer.vector(v,o)
      const quantized=Int16Array.from(x,q=>Math.round(Math.max(-31,Math.min(31,q))*scale))
      rows.push(Float64Array.from(quantized,q=>q/scale))
      return rows.length-1+10
    })
    const {ledger,...assessment}=mapTree(tree,i=>scorer.vectors(rows[i]))
    assert.deepEqual(assessment,investigate(view,scorer))
  }
})
