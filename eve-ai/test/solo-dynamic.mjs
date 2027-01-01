// Small rule-boundary fixtures. No hand-coded winner predictions.
import test from 'node:test'
import assert from 'node:assert/strict'
import {CARDS as C,PICKS,BASE,TICK_RATE as HZ} from '../shared/cards.js'
import {createMatch,act,advance} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {COFFEE_TICKS} from '../shared/plant-placement.js'
import {SUN_DISCOUNT} from '../shared/tarot.js'
import {forecast,funds} from '../solo/finance.js'
import {playWindow} from '../solo/window.js'
import {scout,matchEdge} from '../solo/scouting.js'
import {readPosition,coverCost} from '../solo/intent.js'
import {inspect} from '../solo/board.js'
import {composition,marginal,curve} from '../solo/composition.js'
import {output,impactAt} from '../solo/output.js'
import {perception} from '../solo/perception.js'
import {lanes} from '../solo/lanes.js'
import {pressure} from '../solo/pressure.js'
import {policy} from '../solo/policy.js'
import {RULE_VERSION} from '../shared/version.js'

function board(deck=[],cash=1000){
  const g=createMatch('forecasts',{fixed:true})
  g.phase='battle';g.start=g.tick=100
  setupField(g);g.units=[];g.drops=[]
  Object.assign(g.p,{deck:['sun',...deck],money:cash,cd:{}})
  Object.assign(g.z,{deck:['grave','basic','balloon'],money:100,cd:{}})
  return g
}
const execute=(g,id)=>assert.equal(act(g,'p',{kind:'play',x:1,y:2,id}),'')
test('sleeping upgrade pays for the host and activation, not just the last two cards',()=>{
  const g=board(['gloom','coffee'])
  const t=COFFEE_TICKS/HZ
  assert.equal(forecast(g,'p',t).effective('gloom'),0)
  assert.equal(forecast(g,'p',t).both('gloom','coffee'),0)
  g.p.deck.push('fume')
  g.p.money=C.gloom.cost+C.fume.cost+C.coffee.cost-1
  assert.equal(forecast(g,'p',t).effective('gloom'),0)
  g.p.tarot='sun';g.p.discounts={}
  const paid=C.gloom.cost+C.fume.cost+C.coffee.cost-3*SUN_DISCOUNT
  g.p.money=paid
  assert.equal(forecast(g,'p',(COFFEE_TICKS-1)/HZ).effective('gloom'),0)
  assert.equal(forecast(g,'p',t).effective('gloom'),1)
  const path=playWindow(g,'p',t).options('gloom')[0]
  assert.deepEqual(path.steps.map(v=>v.id),['fume','gloom','coffee'])
  assert.equal(path.fee,paid)
  for(const step of path.steps)execute(g,step.id)
  assert.equal(g.p.money,0)
  const u=g.units.find(v=>v.key==='gloom'&&v.hp>0)
  assert.ok(u.asleep&&u.waking===g.tick+COFFEE_TICKS)
  advance(g,COFFEE_TICKS)
  assert.ok(!u.asleep)
})
test('upgrade inherits actual host state, including activation in progress',()=>{
  const g=board(['gloom'],C.gloom.cost)
  const u=summoned(g,'fume',1,2)
  const can=(ticks=0)=>forecast(g,'p',ticks/HZ).effective('gloom')
  assert.equal(can(),1)
  u.echo=true;assert.equal(can(),0)
  u.echo=false;u.iceShell=50;assert.equal(can(),0)
  u.iceShell=0;u.asleep=true;assert.equal(can(),0)
  u.waking=g.tick+16
  assert.equal(can(15),0)
  assert.equal(can(16),1)
  u.waking=0;u.asleep=false
  execute(g,'gloom')
  assert.equal(g.units.find(v=>v.key==='gloom').asleep,false)
})
test('early wake fits inside the upgrade cooldown, nextPlay and per-card delays apply',()=>{
  const g=board(['gloom','coffee'])
  const u=summoned(g,'fume',1,2)
  u.asleep=true
  g.spar={bot:'p',delay:3*HZ,income:100}
  g.p.nextPlay=g.tick+HZ
  g.p.cd.gloom=g.tick+4*HZ
  assert.equal(forecast(g,'p',3.95).effective('gloom'),0)
  assert.equal(forecast(g,'p',4).effective('gloom'),1)
  g.p.cd.coffee=g.tick+HZ+1
  assert.equal(forecast(g,'p',4).effective('gloom'),0)
  g.p.cd.coffee=g.tick
  g.p.deck.push('fume')
  g.units=[]
  assert.equal(forecast(g,'p',6.95).effective('gloom'),0)
  assert.equal(forecast(g,'p',7).effective('gloom'),1)
})
test('a future payout cannot fund an earlier required cast',()=>{
  const g=board(['fume','coffee'],0)
  g.drops.push({side:'p',amount:120,fly:(g.tick+2*HZ)*5})
  assert.equal(funds(g,'p',2).guaranteed,120)
  assert.equal(forecast(g,'p',4).effective('fume'),0)
  assert.equal(forecast(g,'p',5).effective('fume'),1)
})
test('reserve chooses a timely answer or none, and a missing CD means ready',()=>{
  const g=board(['scaredy','coffee'])
  const f=forecast(g,'z',5),o=inspect(g),r=o.rows[2]
  Object.assign(r,{open:true,lead:{key:'basic'},eta:1,mass:1})
  assert.equal(coverCost(g,'p',o,f,5),null)
  r.eta=8
  const q=coverCost(g,'p',o,f,5)
  assert.deepEqual(q.ids,['scaredy','coffee'])
  assert.equal(q.due,COFFEE_TICKS/HZ)
  assert.equal(q.amount,C.scaredy.cost+C.coffee.cost)
  g.spar={bot:'p',delay:3*HZ,income:100}
  assert.equal(coverCost(g,'p',o,f,5),null)
  g.p.levels.scaredy=1
  assert.equal(coverCost(g,'p',o,f,5).due,0)
})

test('even unseen cards and shortened hands have finite mechanics estimates for every side',()=>{
  for(const model of [lanes,pressure,policy])assert.equal(model.rules,RULE_VERSION)
  for(const s of ['p','z']){
    const g=board(['pea','nut'])
    const foe=s==='p'?'z':'p'
    g.spar={bot:s,delay:0,income:60,style:'guard'}
    const o=inspect(g),replies=forecast(g,foe,5)
    const intent=readPosition(g,s,o,replies)
    assert.ok(Object.values(intent).every(x=>typeof x!=='number'||Number.isFinite(x)))
    const publicHand=perception(g,s)
    const ctx=composition(publicHand,s,true)
    for(const id of PICKS[s]){
      const v=scout[id]
      assert.ok(v&&Number.isFinite(marginal(ctx,v)),id+' draft')
      assert.ok(Number.isFinite(curve(g,s,[BASE[s],id],g[foe].deck,'auto')),id+' finance')
      for(const k of PICKS[foe])assert.ok(Number.isFinite(matchEdge(id,k)),id+' vs '+k)
      if(s==='p'){
        assert.ok(Number.isFinite(impactAt(o,id,0)),id+' lane')
        assert.ok(Object.values(output[id]).every(n=>typeof n!=='number'||Number.isFinite(n)))
      }
    }
  }
})

import {player,decision} from '../solo/player.js'
import {initZombie} from '../shared/zombie-placement.js'
import {wind} from '../shared/zombie-skills.js'
import {defendDoor} from '../solo/rescue.js'
import {filesFor,timeToBreak,firingValue} from '../solo/output.js'
import {insurance,postponement} from '../solo/investment.js'
const bot=()=>({...player('p',3,'local-door'),at:0,turn:'battle',began:true,nextReview:1e6})
function threat(key,x,y,g){
  const u=summoned(g,key,x,y)
  initZombie(g,u,x,y,{})
  u.born=g.tick
  return u
}
test('wind-up and real airborne imp are projected past an existing wall',()=>{
  for(const after of [20,24]){
    const g=board(['sunshroom','nut'],0)
    g.carts[3]=0
    g.p.cd.nut=g.tick+100
    summoned(g,'nut',2,3)
    const u=threat('giant',4.96,3,g)
    u.hp=1040
    wind(g,u,'throw',28,'throwimp',21)
    advance(g,after)
    const field=inspect(g),r=field.rows[3]
    assert.ok(r.walls&&r.contact<1&&!r.wallAhead)
    assert.equal(!!r.toss,after===20)
    const copy=structuredClone(g),c=decision(g,bot())
    assert.deepEqual([c.id,c.x,c.y],['sunshroom',0,3])
    assert.equal(act(g,'p',c),'')
    advance(copy,100);advance(g,100)
    assert.equal(copy.winner,'z')
    assert.equal(g.winner,null)
  }
})
test('waits for a durable wall only if it beats landing and is funded',()=>{
  const g=board(['sunshroom','nut'],C.nut.cost)
  g.carts[3]=0
  const u=threat('giant',4.96,3,g)
  u.hp=1040
  wind(g,u,'throw',28,'throwimp',21)
  advance(g,20)
  const line=()=>[{score:95,cmd:{kind:'play',id:'sunshroom',x:0,y:3}}]
  for(const [remaining,money,n] of [[15,C.nut.cost,0],[70,C.nut.cost,1],[15,0,1]]){
    g.p.cd.nut=g.tick+remaining
    g.p.money=money
    const list=line()
    defendDoor(g,inspect(g),bot(),list)
    assert.equal(list.length,n)
  }
})
test('a paid diversion must leave money for both the clear and the next block',()=>{
  const g=board(['nut','pepper','cabbage'],75)
  g.carts[3]=0
  threat('basic',.44,3,g);threat('giant',5.15,3,g)
  g.p.cd.nut=g.tick+75
  const list=()=>[{score:128,cmd:{kind:'play',id:'cabbage',x:1,y:4}}]
  const before=structuredClone(g),b=bot()
  const v=list()
  defendDoor(g,inspect(g),b,v)
  assert.equal(v.length,1)
  assert.deepEqual(g,before)
  g.drops.push({side:'p',amount:125,fly:g.tick*5+50})
  const w=list()
  defendDoor(g,inspect(g),b,w)
  assert.equal(w.length,0)
  g.drops[0].amount=200
  const r=list()
  defendDoor(g,inspect(g),b,r)
  assert.equal(r.length,1)
})
test('payment forecasts separate scheduled income, Sun discount and gap limits',()=>{
  const g=board(['melon','pea','cabbage'],175)
  const plan={k:'melon',cost:200,dt:1,limit:6}
  const sheet={at:t=>({guaranteed:175+25*Math.floor(t),mean:175+25*Math.floor(t)})}
  const slip=postponement(g,'p',plan,'pea',sheet)
  assert.ok(slip>=2&&slip<2.4)
  assert.equal(insurance(g,'p',2,sheet,1,50),25)
  g.p.tarot='sun'
  assert.equal(insurance(g,'p',2,sheet,1,50),21)
  g.spar={bot:'p',delay:60,income:100}
  assert.ok(postponement(g,'p',plan,'pea',sheet)>=2)
})
test('single, independent and charged attacks keep distinct firing windows',()=>{
  assert.equal(filesFor('pea'),1)
  assert.equal(filesFor('three'),3)
  assert.equal(filesFor('apple'),3)
  assert.equal(filesFor('melon'),1)
  assert.equal(timeToBreak('citron',200),output.citron.delay)
  assert.ok(timeToBreak('citron',C.citron.damage+1)>output.citron.delay)
  const r={mobs:[{}],solid:0,flag:200,load:100,open:true,eta:3}
  assert.equal(firingValue('citron',r),0)
  assert.ok(firingValue('pea',r)>0)
})

import * as api from '../shared/cards.js'
import {price} from '../shared/tarot.js'
import {openingFiles,screenFiles,windowEnds} from '../solo/open-pressure.js'
import {describe,axes} from '../solo/action-features.js'
import {ranker} from '../solo/turn-model.js'
import {prefer,predictMove} from '../solo/turn-order.js'
import {purchaseTarget,comparePurchase,fundTurn} from '../solo/purchase.js'
import {siege} from '../solo/siege.js'
const move=(id,y,x=6,score=100)=>({score,cmd:{kind:'play',id,x,y}})
test('root comparison retains opposite files, even when the first elimination has one type',()=>{
  const g=board(['three','pea'],100)
  const list=Array.from({length:5},(_,i)=>move('basic',i))
  g.z.stat.byCard={}
  openingFiles(g,inspect(g),player('z',3,'first'),list)
  const order=list.slice().sort((a,b)=>b.score-a.score)
  assert.equal(Math.max(...list.map(a=>a.score)),100)
  assert.ok(order.every(q=>q.file))
  assert.ok([0,4].includes(order[0].cmd.y))
  const short=[order[0]]
  screenFiles(order,short)
  assert.deepEqual(short.map(a=>a.cmd.y).sort(),[0,4])
  const life=structuredClone(g)
  life.tick+=Math.ceil(HZ*(windowEnds+1))
  const late=[move('basic',0),move('basic',1)]
  openingFiles(life,inspect(life),player('z',3,'later'),late)
  assert.ok(late.every(q=>!q.file))
})
test('one wing under fire or covered by a trap must not become a forced opening',()=>{
  const g=board(['pea','mine'])
  summoned(g,'pea',1,0)
  const unit=summoned(g,'mine',3,4);unit.armed=true
  const list=[move('basic',0),move('basic',4),move('basic',2)]
  openingFiles(g,inspect(g),player('z',3,'covered'),list)
  assert.ok(!list[0].file&&!list[1].file)
  assert.ok(list[2].score>=list[0].score)
})
test('rank inputs and deterministic predictions are public for both seats and every unit',()=>{
  assert.equal(ranker.rules,RULE_VERSION)
  const g=board(['pea','iceberg','sunbean'],125)
  summoned(g,'pea',1,2);summoned(g,'basic',5,3)
  const e={...api,price}
  const twin=structuredClone(g)
  twin.seed=21;twin.rng=35687;twin.skyCS=1459
  for(const s of ['p','z']){
    const v=perception(g,s),q=perception(twin,s),o=inspect(v)
    for(const id of [...PICKS[s],null]){
      const c=id?move(id,1,s==='p'?2:6).cmd:null
      const x=describe(e,v,s,o,c)
      assert.equal(x.length,axes.length)
      assert.ok(x.every(Number.isFinite))
      assert.deepEqual(x,describe(e,q,s,inspect(q),c))
      assert.ok(Number.isSafeInteger(predictMove(s,x)))
    }
    const list=PICKS[s].slice(0,12).map((k,i)=>move(k,i%5,s==='p'?2:6))
    const before=JSON.stringify(v)
    prefer(v,s,o,list)
    assert.equal(JSON.stringify(v),before)
    assert.ok(list.every(r=>Math.abs(r.score-100)<=C[BASE[s]].cost))
  }
})
test('a paired savings forecast does not write speculative funds, RNG, cooldowns or actions to the board',()=>{
  const g=board(['pea'],50)
  g.tick+=25*HZ;g.skyAt=g.tick*5;g.z.money=175;g.z.deck=['grave','basic','giant'];g.z.cd={basic:0,giant:0,grave:0}
  g.drops=[{side:'z',fly:(g.tick+10)*5,amount:25,x:7,y:1,t:g.tick}]
  const x=perception(g,'z'),b=player('z',3,'saving')
  b.intent={riskTime:100,winTime:100,style:'auto',alert:0,lethal:0}
  const cmd=move('basic',1).cmd
  const o=inspect(x),before=JSON.stringify(x)
  const target=purchaseTarget(x,'z',o,b,cmd)
  assert.equal(target?.k,'giant')
  assert.ok(target.due>=.5)
  const a=comparePurchase(x,'z',cmd,target)
  if(a)assert.ok(Number.isFinite(a.gain)&&a.trials===2)
  assert.deepEqual(a,comparePurchase(x,'z',cmd,target))
  assert.equal(before,JSON.stringify(x))
  x.z.cd.giant=x.tick+HZ*40
  assert.equal(purchaseTarget(x,'z',o,b,cmd),undefined)
  b.purchase=target;b.intent.alert=1
  assert.equal(fundTurn(x,b,o,[],cmd),cmd)
  assert.equal(b.purchase,null)
})
test('repeated reinforcements cannot trigger an unavailable unit, fake pawn skill or override the deck',()=>{
  const g=board(['snap'])
  g.tick+=100*HZ;g.z.stat.byCard={flag:6};g.z.money=500
  const b=player('z',3,'wave')
  b.front={n:1,carts:0,t:g.start}
  summoned(g,'basic',5,2)
  const list=[move('basic',1)]
  siege(g,inspect(g),b,list)
  assert.ok(list.every(a=>g.z.deck.includes(a.cmd.id)&&Number.isFinite(a.score)))
  for(const a of list)assert.equal(act(structuredClone(g),'z',a.cmd),'')
})

import {payouts} from '../solo/payout.js'
import {contactTrap} from '../solo/board.js'
import {rivalBook} from '../solo/adapt.js'
import {historyPrior} from '../solo/rival-prior.js'
import {pickAxes,pickVector} from '../solo/pick-features.js'
test('burst income is available only at each physical collection deadline',()=>{
  const g=board(['bloom'],C.bloom.cost)
  execute(g,'bloom')
  const v=perception(g,'p'),schedule=payouts.bloom
  assert.equal(funds(v,'p',schedule.seconds).mean,schedule.total)
  let n=0
  for(let t=1;t<=schedule.seconds*HZ;t++){
    advance(g)
    const fresh=g.drops.filter(d=>d.side==='p')
    if(fresh.length>n){
      assert.deepEqual({tick:t,amount:fresh[n].amount},schedule.packets[n]);n++
    }
    if(t<schedule.seconds*HZ)assert.ok(g.p.money<schedule.total)
  }
  assert.equal(n,schedule.packets.length)
  assert.equal(g.p.money,schedule.total)
})
test('a mine arming on approach covers ground traffic, not airborne or guarded vaults',()=>{
  const g=board(['mine'])
  const mine=summoned(g,'mine',2,0)
  mine.armed=false;mine.cd=g.tick+8*HZ
  assert.equal(contactTrap(g,mine,{key:'basic'},7),false)
  assert.equal(contactTrap(g,mine,{key:'basic'},9),true)
  assert.equal(contactTrap(g,mine,{key:'balloon',air:true},10),false)
  assert.equal(contactTrap(g,mine,{key:'pole'},10),false)
  assert.equal(contactTrap(g,mine,{key:'pole',spent:true},10),true)
})
test('prior sessions keep the history aggregate separate from new observations',()=>{
  assert.equal(historyPrior.rules,RULE_VERSION)
  const old=JSON.stringify(historyPrior)
  const table={'p.first':{pea:9}}
  const merged=rivalBook({rev:41,table})
  assert.equal(merged.table['p.first'].pea,9)
  assert.equal(merged.rev,41)
  assert.equal(JSON.stringify(historyPrior),old)
  assert.equal(player('z',1,'entry').book,null)
  assert.deepEqual(player('z',3,'eve').book,rivalBook({rev:0,table:{}}))
})
test('draft pair inputs contain no future deals and cover both card pools',()=>{
  const g=board(['bloom','pea'])
  g.phase='draft';g.draftAction='pick'
  for(const s of ['p','z']){
    const x=composition(g,s,true)
    for(const k of PICKS[s]){
      const q=pickVector(g,s,x,k)
      assert.equal(q.length,pickAxes.length)
      assert.ok(q.every(Number.isFinite),k)
    }
  }
})

import {draftRanker} from '../solo/pick-model.js'
import {refinePicks} from '../solo/pick-order.js'
import {continuation} from '../solo/rollout.js'
import {ROOK,BISHOP,KING} from '../shared/chess.js'
test('zero cash still permits a skill in the pressure branch',()=>{
 const g=board([],0)
 g.z.money=0;g.z.ability=g.p.ability=0
 Object.assign(g.star,{face:[ROOK,BISHOP,KING],wave:1,tier:1,next:760})
 const source=summoned(g,'sun',0,1)
 for(const [key,x] of [['football',3],['bucket',4],['cone',5]]){
    const v=summoned(g,key,x,5-x);initZombie(g,v,x,5-x,{});v.born=g.tick
 }
 const old=JSON.stringify(g)
 const cmd=continuation(perception(g,'p'),'p',{},true,true)
 assert.deepEqual(cmd,{kind:'skill',sign:BISHOP,wave:1,uid:source.uid,x:2,y:3})
 assert.equal(JSON.stringify(g),old)
 assert.equal(act(g,'p',cmd),'')
})
test('learned picks can only rerank close candidates in supported slots and sides',()=>{
 assert.equal(draftRanker.rules,RULE_VERSION)
 const g=board(['pea','corn','snap'])
 g.phase='draft';g.draftAction='pick'
 g.z.deck.push('football')
 for(const s of ['p','z']){
   const x=composition(g,s,true)
   const ids=PICKS[s].filter(id=>!x.hand.includes(id))
   const test=opts=>{
     const list=ids.map((id,i)=>({id,score:i?10:-100})),base=structuredClone(list)
     refinePicks(g,s,{...x,...opts},list,21)
     assert.deepEqual(list.map(q=>q.id),ids)
     assert.equal(list[0].score,base[0].score)
     assert.ok(list.every((v,i)=>Math.abs(v.score-base[i].score)<=10.5))
     return list.some((v,i)=>v.score!==base[i].score)
   }
   assert.equal(test({space:4}),false)
   assert.equal(test({space:1,ban:true}),false)
   assert.equal(test({space:2}),!!draftRanker[s].support)
 }
})
