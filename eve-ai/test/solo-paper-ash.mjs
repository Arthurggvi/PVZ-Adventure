// Unit checks for the single-counter response. All actions start from synthetic public fixtures.
import assert from 'node:assert/strict'
import test from 'node:test'
import {createMatch,act,advance} from '../shared/match.js'
import {setupField,priceError,spotError} from '../shared/battle.js'
import {CARDS as C,TICK_RATE as H} from '../shared/cards.js'
import {inspect} from '../solo/board.js'
import {perception} from '../solo/perception.js'
import {paperTurn} from '../solo/paper.js'
const answer='squash',paper='neonpaper'
const play=(id,x,y)=>({kind:'play',id,x,y})
const old=play('explorer',6,1)
function fixture(){
 const g=createMatch('window-synthetic',{tarot:false})
 g.phase='battle';g.tick=0;g.start=0
 g.p.tarot='sun'
 g.z.tarot='death'
 g.p.deck=['sun','pea','bloom','snap','puff','electric','squash']
 g.z.deck=['grave','basic','bobsled','hazeLine','explorer','football',paper]
 setupField(g)
 assert.equal(g.p.money,100);assert.equal(g.z.money,100)
 advance(g,40*H)
 assert.equal(act(g,'z',play('grave',8,0)),'')
 assert.equal(act(g,'p',play('pea',4,2)),'')
 assert.equal(act(g,'p',play(answer,5,0)),'')
 assert.equal(priceError(g,'z',paper),'')
 const v=perception(g,'z'),o=inspect(v)
 return {g,v,o}
}
test('a paid and cooling counter presents a legal opportunity off its own lane',()=>{
 const {g,v,o}=fixture()
 const copy=structuredClone(v)
 const next=paperTurn(v,o,old)
 assert.deepEqual(next,play(paper,6,2))
 assert.equal(spotError(g,'z',paper,next.x,next.y),'')
 assert.equal(act(structuredClone(g),'z',next),'')
 assert.deepEqual(v,copy)
})
test('neither initial cooldown nor a ready counter qualifies',()=>{
 const {v,o}=fixture()
 v.p.stat.byCard[answer]=0
 assert.equal(paperTurn(v,o,old),old)
 v.p.stat.byCard[answer]=1
 v.p.cd[answer]=v.tick
 assert.equal(paperTurn(v,o,old),old)
})
test('a shot beyond the next reset does not justify replacing the command',()=>{
 const {v,o}=fixture()
 v.p.cd[answer]=v.tick+8*H
 assert.equal(paperTurn(v,o,old),old)
})
test('extra hard answers, different tarots and custom settings keep the command',()=>{
 const {v,o}=fixture()
 const changes=[
  q=>q.p.deck[3]='cherry',q=>q.p.deck[3]='iceberg',q=>q.p.deck[3]='melon',q=>q.p.deck[3]='bite',
  q=>q.p.deck[5]='sun',q=>q.z.deck.pop(),q=>q.sudden=true,
  q=>q.spar={style:'auto'},q=>q.p.tarot='star',q=>q.z.tarot='star',q=>q.z.tarot='sun'
 ]
 for(const mutate of changes){
  const q=structuredClone(v)
  mutate(q)
  assert.equal(paperTurn(q,o,old),old)
 }
})
test('imminent losses, skills, farms and basic pressure take precedence',()=>{
 const {v,o}=fixture()
 for(const cmd of [null,{kind:'skill',sign:1},play('grave',8,2),play('basic',6,2),play(paper,6,2)]){
  assert.equal(paperTurn(v,o,cmd),cmd)
 }
 o.finish=3
 assert.equal(paperTurn(v,o,old),old)
})
test('a visible trap, an active mower or an existing shield blocks the file',()=>{
 const {v,o}=fixture()
 const r=o.rows[2]
 r.cart=-v.tick
 assert.equal(paperTurn(v,o,old),old)
 r.cart=1
 r.p.push({key:answer,hp:300,x:5})
 assert.equal(paperTurn(v,o,old),old)
 r.p.pop()
 r.mobs.push({key:paper,armor:1})
 assert.equal(paperTurn(v,o,old),old)
})
test('publicly visible funds can defer one payment only after the first farms',()=>{
 const {v,o}=fixture()
 v.z.money=C[paper].cost-25
 v.drops.push({side:'z',fly:v.tick*5+20,amount:25})
 assert.equal(paperTurn(v,o,old),null)
 o.graves=2
 assert.equal(paperTurn(v,o,old),old)
})
test('a distant own cooldown prevents waiting',()=>{
 const {v,o}=fixture()
 v.z.money=C[paper].cost-25
 v.z.cd[paper]=v.tick+8*H
 v.drops.push({side:'z',fly:v.tick*5+20,amount:25})
 assert.equal(paperTurn(v,o,old),old)
})
test('the old no-ash strategy remains in charge on its original hand',()=>{
 const {v,o}=fixture()
 v.p.deck[v.p.deck.length-1]='snow'
 assert.deepEqual(paperTurn(v,o,old),play(paper,6,2))
})
test('hidden rolls, unseen arrivals and non-public crop timers cannot select the file',()=>{
 const {g,v,o}=fixture()
 const q=structuredClone(g)
 q.seed=1637;q.rng=3753;q.skyCS=45
 q.units.push({uid:200000,hp:300,x:5,y:2,key:answer,type:'p',side:'p',born:q.tick,visibleAt:q.tick+1})
 const screen=perception(q,'z')
 assert.equal(screen.units.length,v.units.length)
 for(const u of screen.units)if(u.key==='grave'){u.pulseSeed=53;u.cd=q.tick+3}
 assert.deepEqual(paperTurn(screen,inspect(screen),old),paperTurn(v,o,old))
})
