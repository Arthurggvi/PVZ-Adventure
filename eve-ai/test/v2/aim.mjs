import test from 'node:test'
import assert from 'node:assert/strict'
import {CARDS,COLS,TARGET_HP} from '../../shared/cards.js'
import {createMatch} from '../../shared/match.js'
import {summoned} from '../../shared/field.js'
import {discharge} from '../../shared/plant-effects.js'
import {fire,lob,projectileTurn} from '../../shared/plant-flight.js'
import {plantTurn,spell} from '../../shared/plants.js'

// 只推进弹道，固定攻防双方，不引入整局出牌和经济假设。
function finish(g){
  for(let i=0;i<90&&g.shots.length;i++){g.tick++;projectileTurn(g)}
  assert.equal(g.shots.length,0)
}

test('索敌 · 芦苇先打远处邻行僵尸，下次出手才可拆近碑',()=>{
  const g=createMatch(),u=summoned(g,'reed',2,2),grave=summoned(g,'grave',3,2)
  const z=summoned(g,'basic',6,1)
  z.hp=1
  discharge(g,u)
  assert.equal(z.hp,0)
  assert.equal(grave.hp,CARDS.grave.hp)
  discharge(g,u)
  assert.equal(grave.hp,CARDS.grave.hp-CARDS.reed.damage)
})

test('索敌 · 回程、接触和周期放电不能在击杀最后一敌后补打碑靶',()=>{
  for(const key of ['boom','electric']){
    const g=createMatch(),u=summoned(g,key,2,2),grave=summoned(g,'grave',4,2)
    const z=summoned(g,'basic',5,2)
    z.hp=1
    fire(g,u)
    finish(g)
    assert.equal(z.hp,0,key)
    assert.equal(grave.hp,CARDS.grave.hp,key)
    assert.equal(g.targets[2],TARGET_HP,key)
  }
})

test('索敌 · 苹果离手后补兵，快照恢复后三路仍共用一次锁敌',()=>{
  const g=createMatch(),u=summoned(g,'apple',2,2)
  summoned(g,'grave',7,2)
  u.cd=0
  plantTurn(g,u)
  const release=g.jobs.shift()
  g.tick=release.t
  spell(g,release)
  assert.equal(g.shots.length,3)
  const h=JSON.parse(JSON.stringify(g))
  const z=summoned(h,'basic',COLS,1)
  z.hp=1
  finish(h)
  assert.equal(z.hp,0)
  assert.equal(h.units.find(v=>v.key==='grave').hp,CARDS.grave.hp)
  assert.ok(h.targets.every(hp=>hp===TARGET_HP))
})

test('索敌 · 投手致死一击不溅射邻路墓碑',()=>{
  for(const key of ['melon','winter','pepperpult']){
    const g=createMatch(),z=summoned(g,'basic',5,2),grave=summoned(g,'grave',5,1)
    z.hp=1
    lob(g,'p',key,2,2,z,CARDS[key].damage,1)
    finish(g)
    assert.equal(z.hp,0,key)
    assert.equal(grave.hp,CARDS.grave.hp,key)
  }
})

test('索敌 · 无关路、潜地和未进场单位不影响空线回旋镖打靶',()=>{
  const g=createMatch(),u=summoned(g,'boom',2,2)
  summoned(g,'basic',3,1)
  summoned(g,'digger',4,2).burrow=true
  summoned(g,'basic',5,2,100)
  fire(g,u)
  finish(g)
  assert.equal(g.targets[2],TARGET_HP-CARDS.boom.damage*2)
})
