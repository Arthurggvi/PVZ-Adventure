import assert from 'node:assert/strict'
import test from 'node:test'
import {CARDS as C,ROWS,TICK_RATE as H,START_FUNDS} from '../shared/cards.js'
import {createMatch} from '../shared/match.js'
import {priceError,spotError} from '../shared/battle.js'
import {wound,summoned} from '../shared/field.js'
import {paperDraft,paperTurn} from '../solo/paper.js'

const id='neonpaper'
const attack={kind:'play',id:'explorer',x:6,y:2}
function draft(){
  const g=createMatch('paper-test',{tarot:false})
  g.draftAction='pick'
  g.p.tarot='sun'
  g.p.deck=['sun','pea','electric','bloom','snap','puff']
  g.z.tarot='death'
  g.z.deck=['grave','basic','hazeLine','explorer','bobsled','football']
  return g
}
function fixture(){
  const g=draft()
  g.z.deck.push(id)
  g.p.deck.push('snow')
  g.z.money=C[id].cost
  g.phase='battle'
  g.tick=25*H
  g.skyAt=g.tick*5
  const rows=Array.from({length:ROWS},(_,y)=>({y,cart:1,flag:200,fire:y===2?25:0,
    load:0,finish:10,open:false,p:[],mobs:[]}))
  const o={rows,finish:10,graves:5,age:25}
  return {g,o}
}
const menu=()=>[{id:'icecar',score:80},{id:'digger',score:58},{id,score:-50}]

test('an exposed low-hit hand earns a search prior while the legal pool stays fixed',()=>{
  const g=draft(),m=menu(),old=structuredClone(g)
  paperDraft(g,m)
  assert.equal(m[0].id,id)
  assert.equal(m.find(v=>v.id==='icecar').score,80)
  assert.deepEqual(m.map(v=>v.id).sort(),menu().map(v=>v.id).sort())
  assert.deepEqual(g,old)
  const missing=menu().slice(0,2)
  paperDraft(g,missing)
  assert.deepEqual(missing,menu().slice(0,2))
})
test('earlier picks, bans, unrelated hands and custom tactics keep the original ordering',()=>{
  const edits=[
    g=>g.z.deck.pop(),g=>g.draftAction='ban',g=>g.p.tarot='death',g=>g.z.tarot='tower',
    g=>g.spar={style:'rush'},g=>g.spar={style:'guard'},g=>g.p.deck=['sun','pea','bloom','snap','puff']
  ]
  for(const edit of edits){
    const g=draft(),m=menu()
    edit(g);paperDraft(g,m)
    assert.deepEqual(m,menu())
  }
})
test('an exposed hard answer blocks both adjustments',()=>{
  for(const k of ['squash','bite','cherry','pepper','melon']){
    const g=draft(),m=menu()
    g.p.deck[5]=k
    paperDraft(g,m)
    assert.deepEqual(m,menu())
    const x=fixture()
    x.g.p.deck[6]=k
    assert.equal(paperTurn(x.g,x.o,attack),attack)
  }
})
test('a threatened row receives a legal deployment',()=>{
  const {g,o}=fixture(),before=structuredClone(g)
  const cmd=paperTurn(g,o,attack)
  assert.deepEqual(cmd,{kind:'play',id,x:6,y:2})
  assert.equal(priceError(g,'z',cmd.id),'')
  assert.equal(spotError(g,'z',cmd.id,cmd.x,cmd.y),'')
  assert.deepEqual(g,before)
})
test('active mowers and lanes already screened are skipped',()=>{
  const {g,o}=fixture()
  o.rows[2].cart=-8
  assert.equal(paperTurn(g,o,attack),attack)
  o.rows[2].cart=1
  o.rows[2].mobs.push({key:id,armor:C[id].armor})
  assert.equal(paperTurn(g,o,attack),attack)
  o.rows[3].open=true
  o.rows[3].cart=0
  assert.equal(paperTurn(g,o,attack).y,3)
})
test('skills, a previously chosen paper, sudden death and absent cards retain the normal action',()=>{
  const {g,o}=fixture()
  for(const cmd of [null,{kind:'skill',sign:1},{...attack,id}])assert.equal(paperTurn(g,o,cmd),cmd)
  g.sudden=true
  assert.equal(paperTurn(g,o,attack),attack)
  g.sudden=false;g.z.deck.pop()
  assert.equal(paperTurn(g,o,attack),attack)
})
test('keep the first farms and preserve an urgent last-target response',()=>{
  const {g,o}=fixture(),farm={kind:'play',id:'grave',x:8,y:2}
  o.graves=4
  assert.equal(paperTurn(g,o,farm),farm)
  g.p.stat.broken=2;o.rows[2].finish=4
  assert.equal(paperTurn(g,o,attack),attack)
})
test('wait for a nearby first payment only if protected public income can cover it',()=>{
  const {g,o}=fixture()
  g.z.money=75
  assert.equal(paperTurn(g,o,attack),attack)
  g.z.money=125
  g.drops.push({side:'z',fly:g.tick*5+20,amount:25})
  assert.equal(paperTurn(g,o,attack),null)
  const cheap={...attack,id:'basic'}
  assert.equal(paperTurn(g,o,cheap),cheap)
  g.z.stat.byCard[id]=1
  assert.equal(paperTurn(g,o,attack),attack)
})
test('long cooldowns, late turns and imminent losses cancel a wait',()=>{
  const {g,o}=fixture()
  g.z.money=125
  g.drops.push({side:'z',fly:g.tick*5+20,amount:25})
  g.z.cd[id]=g.tick+8*H
  assert.equal(paperTurn(g,o,attack),attack)
  g.z.cd[id]=0;o.age=43
  assert.equal(paperTurn(g,o,attack),attack)
  o.age=25;o.rows[2].finish=3.5
  assert.equal(paperTurn(g,o,attack),attack)
})
test('the tested rule mitigates small hits and retains a blast counter',()=>{
  const {g}=fixture(),v=summoned(g,id,6,2)
  const before=v.hp,armor=v.armor
  assert.equal(START_FUNDS,100)
  assert.equal(C[id].cost,150)
  assert.equal(wound(g,v,50,'p','direct'),0)
  assert.equal(wound(g,v,20,'p','direct'),0)
  assert.equal(v.hp,before);assert.equal(v.armor,armor)
  wound(g,v,1800,'p','blast')
  assert(v.hp<=0)
})
