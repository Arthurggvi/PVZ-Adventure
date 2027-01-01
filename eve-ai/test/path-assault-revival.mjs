import test from 'node:test'
import assert from 'node:assert/strict'
import {lane,play,plant,alive,deterministic,until} from './path-assault-fixture.mjs'
import {advance} from '../shared/match.js'
import {summoned,defeat,wound,roomLeft,job} from '../shared/field.js'
import {spotError} from '../shared/battle.js'
import {dukeAction} from '../shared/white-duke.js'

function tracked(){
  const g=lane('watch-assault')
  g.z.deck.push('pocketwatch','whiteDuke')
  return g
}
function recall(g,u){
  defeat(g,u,'p','direct')
  assert(g.watchDead.some(q=>q.line===u.uid),u.key)
  summoned(g,'pocketwatch',u.x,u.y,0,1)
  advance(g)
  const v=g.units.find(v=>v.line===u.uid)
  assert(v,'watch '+u.key)
  assert(!g.casualties?.some(a=>a.uid===u.uid))
  return v
}

test('怀表与白爵士 · 恢复全明星上一轮冲撞的剩余冷却，不送额外冲撞',()=>{
  for(const watch of [true,false]){
    const g=tracked(),u=play(g,'allstar',4)
    u.x=6.2;plant(g,6,2,'nut',20000)
    advance(g,8)
    const left=u.tackleReady-g.tick
    assert(left>0&&left<40)
    let v
    if(watch)v=recall(g,u)
    else{
      defeat(g,u,'p','direct')
      const duke=play(g,'whiteDuke',0,7,1)
      dukeAction(g,duke,'opening')
      v=g.units.find(a=>a.line===u.uid)
      assert(v&&v.whiteFire)
      assert(!g.watchDead.some(a=>a.line===u.uid))
    }
    assert.equal(v.charge,0)
    assert.equal(v.tackleReady-v.born,left)
    advance(g,left-1);assert.equal(v.charge,0)
    advance(g);assert.equal(v.tackleReady,undefined)
  }
})
test('怀表 · 冰队小鬼保持携带身体与雪甲层数，舞团复生后不重复占位',()=>{
  const g=tracked()
  play(g,'caveman',3)
  const block=alive(g,'frostimp')[0]
  wound(g,block,block.armor,'p')
  advance(g,2)
  const other=recall(g,block)
  assert.equal(other.bodyMax,block.bodyMax)
  assert.equal(other.maxHp,block.maxHp)
  assert.equal(other.armor,block.armor)
  wound(g,other,other.armor,'p');assert.equal(other.snowLayers,2)
  const h=tracked(),head=play(h,'neondancer',4)
  advance(h,32)
  const target=alive(h,'neonbackup')[0]
  defeat(h,target,'p','direct')
  const leader=recall(h,head)
  assert.equal(leader.call-leader.born,head.call-(h.tick-1))
  advance(h,105);assert.equal(alive(h,'neonbackup').length,8)
  assert(alive(h,'neonbackup').every(u=>u.boss===head.uid))
})
test('怀表 · 摄影师曝光冷却、猎人弹仓和炮台开炮时间均续接',()=>{
  for(const key of ['hunter','paparazzo','punch']){
    const g=tracked(),u=play(g,key,3)
    for(const x of [4,3,2])plant(g,x,2,'pea',3000)
    advance(g,key==='punch'?60:48)
    const timer={hunter:'volley',punch:'fireAt',paparazzo:'focus'}[key]
    const left=Math.max(0,u[timer]-g.tick)
    const v=recall(g,u)
    assert.equal(v[timer]-v.born,left)
    if(key==='hunter'){
      assert.equal(v.burst,1);assert.equal(v.firstSnow,true)
    }
    if(key==='punch')assert.equal(v.shots,1)
    deterministic(g,33)
  }
})
test('控制 · 冲撞在判定帧被缴械仍能恢复，点火暂停不提前失去无敌',()=>{
  const g=lane(),u=play(g,'allstar',4),p=plant(g,6)
  u.x=6.2;advance(g)
  const hp=p.hp
  u.disarmUntil=g.tick+10
  advance(g,4);assert.equal(p.hp,hp);assert.equal(u.tackleReady-g.tick,40)
  until(g,()=>p.hp<hp-1000,70)
  const h=lane(),r=play(h,'rocketimp',2)
  advance(h,33);r.stun=h.tick+42;advance(h,40)
  assert.equal(wound(h,r,25,'p'),0)
  until(h,()=>!r.thrust)
  assert.equal(r.inv-h.tick,20)
  advance(h,20);assert.equal(wound(h,r,25,'p'),25)
})
test('容量 · 旗手和伴舞预约计入额外部署所需的空位',()=>{
  const g=lane()
  while(g.units.length<116)summoned(g,'basic',8,1)
  for(let i=0;i<13;i++)job(g,i%2?'march':'encore',30,{})
  assert.equal(roomLeft(g),1)
  for(const key of ['caveman','neongiant','neondancer','atlas','statue','frostimp','rocketimp']){
    g.z.levels[key]=4
    assert.equal(spotError(g,'z',key,7,1),'场上已满')
  }
  assert.equal(spotError(g,'z','basic',7,1),'')
})
