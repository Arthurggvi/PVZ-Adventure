import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch,act,advance} from '../shared/match.js'
import {CARDS as C,TICK_RATE as H,FRONT} from '../shared/cards.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
function shot(k,seed=5) {
 const g=createMatch('field-shot/'+seed,{tarot:false})
 g.phase='battle'
 g.start=g.tick=1
 setupField(g)
 assert.deepEqual([g.p.money,g.z.money],[100,100])
 const d=C[k]
 g.p.deck.push(k);g.p.cd[k]=1;g.p.money=d.cost
 const y=2
 assert.equal(act(g,'p',{kind:'play',id:k,x:1,y}),'')
 const v=summoned(g,'basic',FRONT+1,y)
 v.hold=1e6
 const hp=v.hp,hits=[],ammo=new Set()
 for(let frame=0;frame<H*10&&hits.length<(k==='repeat'?2:1);frame++){
   const before=v.hp
   advance(g,1)
   for(const s of g.shots)if(s.side==='p')ammo.add(s.key)
   if(before>v.hp)hits.push(before-v.hp)
 }
 return [hits,[...ammo],hp-v.hp,v.butterUntil>g.tick]
}
test('基础射击落在实际目标上，连射保留两颗弹，普通豌豆不跟着涨伤害',()=>{
  assert.deepEqual(shot('pea'),[[20],['pea'],20,false])
  assert.deepEqual(shot('repeat'),[[23,23],['pea'],46,false])
  assert.deepEqual(shot('cabbage'),[[50],['cabbage'],50,false])
  assert.deepEqual(shot('magic'),[[40],['magic'],40,false])
  assert.deepEqual(shot('dandelion'),[[60],['dandelion'],60,false])
})
test('玉米粒、黄油分别结算，只有黄油能定身',()=>{
  assert.deepEqual(shot('corn',0),[[25],['kernel'],25,false])
  assert.deepEqual(shot('corn',2),[[40],['butter'],40,true])
})
test('五张输出牌保留原费用、冷却与射击节奏，升级卡和发育牌不跟随调整',()=>{
  assert.deepEqual(['corn','repeat','cabbage','dandelion','magic'].map(k=>{
    const d=C[k];return [d.cost,d.cd,d.initial,d.period]
  }),[[50,15,0,60],[125,15,0,30],[75,15,0,60],[100,15,0,40],[125,15,0,28]])
  assert.equal(C.gatling.damage,20)
  for(const d of [C.sun,C.grave])assert.deepEqual([d.cost,d.cd],[50,10])
})
