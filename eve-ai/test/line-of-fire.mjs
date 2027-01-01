import test from 'node:test'
import assert from 'node:assert/strict'
import {CARDS,TARGET_HP} from '../shared/cards.js'
import {createMatch} from '../shared/match.js'
import {summoned} from '../shared/field.js'
import {fire,projectileTurn} from '../shared/plant-flight.js'
import {plantTurn,spell} from '../shared/plants.js'
function advance(g,n=90){
  for(let i=0;i<n;i++){
    g.tick++
    const jobs=g.jobs.filter(j=>j.t<=g.tick)
    g.jobs=g.jobs.filter(j=>j.t>g.tick)
    for(const j of jobs)spell(g,j)
    projectileTurn(g)
  }
}
function row(k='repeat',level=0){
  const g=createMatch('row-collision'),u=summoned(g,k,1,2)
  u.cd=0;u.level=level
  const z=summoned(g,'basic',8,2),grave=summoned(g,'grave',6,2)
  return {g,u,grave,z}
}
test('单发、双发、机枪与三线逐颗碰撞，火炬不提供穿透',()=>{
  for(const k of ['pea','repeat','gatling','three','split','snow'])for(const torch of [false,true]){
    const {g,u,z,grave}=row(k)
    if(torch)summoned(g,'torch',3,2)
    fire(g,u)
    advance(g)
    assert.ok(grave.hp<CARDS.grave.hp,k+' torch='+torch)
    assert.equal(z.hp,CARDS.basic.hp,k)
    assert.equal(g.targets[2],TARGET_HP)
  }
})
test('三线正常起手，三路分别命中前排僵尸、墓碑、旗靶',()=>{
  const {g,u,z,grave}=row('three')
  const v=summoned(g,'basic',4,1)
  plantTurn(g,u)
  advance(g)
  assert.equal(v.hp,CARDS.basic.hp-CARDS.three.damage)
  assert.equal(grave.hp,CARDS.grave.hp-CARDS.three.damage)
  assert.equal(z.hp,CARDS.basic.hp)
  assert.equal(g.targets[3],TARGET_HP-CARDS.three.damage)
})
test('第一发打碎碑，第二发才能打中后排。离手后新放的碑照样挡火豆',()=>{
  const {g,u,z,grave}=row()
  grave.hp=1
  summoned(g,'torch',3,2)
  plantTurn(g,u)
  advance(g)
  assert.equal(grave.hp,0)
  assert.equal(z.hp,CARDS.basic.hp-Math.round(CARDS.repeat.damage*1.4))
  const s=row()
  s.grave.hp=0
  summoned(s.g,'torch',3,2)
  fire(s.g,s.u)
  advance(s.g,15)
  const h=JSON.parse(JSON.stringify(s.g))
  const stone=summoned(h,'grave',6,2)
  advance(h)
  assert.ok(stone.hp<CARDS.grave.hp)
  assert.equal(h.units.find(v=>v.uid===s.z.uid).hp,CARDS.basic.hp)
})
test('转职双发与一阶豌豆普通主弹仍受阻，实际穿透弹才穿碑',()=>{
  for(const [k,lv] of [['repeat',3],['repeat',4],['pea',1]]){
    const {g,u,grave}=row(k,lv)
    fire(g,u);advance(g)
    assert.ok(grave.hp<CARDS.grave.hp,k+lv)
  }
  for(const [k,lv] of [['pea',2],['fume',0],['boom',0],['electric',0]]){
    const {g,u,z,grave}=row(k,lv)
    u.x=4
    fire(g,u);advance(g)
    assert.ok(z.hp<CARDS.basic.hp,k)
    assert.equal(grave.hp,CARDS.grave.hp,k)
    assert.equal(g.targets[2],TARGET_HP,k)
  }
})
