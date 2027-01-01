// node --test test/v2/interactions.mjs
// 隔离单路交锋。保留出牌费用、手牌冷却、攻击动作、旗靶和草坪车，排除生产和授棋。
import {test} from 'node:test'
import assert from 'node:assert/strict'
import {createMatch,act,advance} from '../../shared/match.js'
import {CARDS,FRONT,TICK_RATE as HZ} from '../../shared/cards.js'
import {setupField} from '../../shared/battle.js'
import {summoned,disarm,attackable,wound} from '../../shared/field.js'
import {lob} from '../../shared/plants.js'
import {relation} from '../../shared/draft.js'

function board(plants,zombies,budget=1000){
  const g=createMatch('star-rule-check')
  g.phase='battle'
  g.p.deck.push(...plants)
  g.z.deck.push(...zombies)
  setupField(g)
  g.tick=g.start+40*HZ
  g.skyCS=g.star.next=1e8
  g.units=[]
  g.p.money=budget
  g.z.money=1000
  return g
}
function buy(g,id,x=FRONT,y=2){
  const before=g.units.length
  assert.equal(act(g,CARDS[id].side,{kind:'play',id,x,y}),'',id+' @ '+g.tick)
  return g.units[before]
}
function until(g,done,limit=60*HZ){
  const begin=g.tick
  while(g.phase==='battle'&&g.tick-begin<limit&&!done())advance(g)
  assert.ok(done(),'等待超时，当前帧 '+g.tick)
  return g.tick-begin
}

test('织布机从边线实际走入两路各六列，成熟土豆雷在被碾前引爆',()=>{
  for(const y of [1,2])for(let x=0;x<FRONT;x++){
    const g=board(['mine'],['loom']),mine=buy(g,'mine',x,y)
    advance(g,17*HZ)
    assert.ok(mine.armed)
    const u=buy(g,'loom')
    until(g,()=>!mine.hp)
    const distance=(u.x-x)*80
    assert.ok(distance>90&&distance<=99,'落点 '+[x,y]+'，引爆距离 '+distance)
    assert.equal(u.hp,CARDS.loom.hp-1800)
    assert.equal(g.z.stat.broken,0)
    assert.ok(g.events.some(a=>a.kind==='blast'&&a.key==='mine'&&a.x===x&&a.y===y))
  }
})

test('在途草坪车只清除已落地的织布机',()=>{
  for(const delay of [0,60]){
    const g=board([],['loom']),u=buy(g,'loom')
    advance(g,delay)
    // 两次均由另一只普通僵尸先触车，车辆经过右边界的时刻分居落地前后。
    const trigger=summoned(g,'basic',-.31,2)
    advance(g,85)
    assert.equal(trigger.hp,0)
    assert.equal(g.z.stat.broken,1)
    assert.equal(g.carts[2],0)
    assert.equal(u.hp,delay?0:CARDS.loom.hp)
    if(!delay)assert.ok(attackable(g,u))
  }
})

// 双路交错提前布雷，每颗都等真实冷却。织布机进场后才补窝瓜和输出。
function defendLoom(budget,n,shots){
  const g=board(['mine','squash',...shots],['loom'],budget)
  g.z.money=CARDS.loom.cost
  for(let i=0;i<n;i++){
    const mine=buy(g,'mine',i+1,1+i%2)
    advance(g,i+1<n?g.p.cd.mine-g.tick:17*HZ+1)
    assert.ok(mine.armed)
  }
  // Measure deployment at full price after both sides have just spent
  // their heavy discounts. The standard timers and guards stay active.
  g.p.heavyAt=g.z.heavyAt=g.tick
  const start=g.tick,u=buy(g,'loom')
  buy(g,'squash',3)
  if(shots.includes('seeker')){
    advance(g,90)
    buy(g,'seeker',0,1)
  }else{
    advance(g,5)
    buy(g,'citron',0)
    if(shots.includes('pea')){
      advance(g,5)
      buy(g,'pea',0,1)
    }
  }
  assert.equal(g.p.stat.spent,budget)
  assert.equal(g.p.money,0)
  assert.equal(g.z.stat.spent,550)
  let last
  until(g,()=>{
    if(u.hp===0)return true
    last=u.hp
    return false
  })
  return {elapsed:g.tick-start,last,cart:g.z.stat.broken}
}
test('475 阳光三雷、窝瓜、柚子与豌豆能保车，省掉豌豆后还差 200 伤害',()=>{
  const win=defendLoom(475,3,['citron','pea'])
  assert.equal(win.cart,0)
  assert.equal(win.elapsed,24*HZ)
  const miss=defendLoom(425,3,['citron'])
  assert.equal(miss.cart,1)
  assert.equal(miss.last,200)
})
test('525 阳光三雷、窝瓜与石楠花能保车，少埋一雷则交车',()=>{
  const win=defendLoom(525,3,['seeker'])
  assert.equal(win.cart,0)
  assert.equal(win.elapsed,20.5*HZ)
  const miss=defendLoom(475,2,['seeker'])
  assert.equal(miss.cart,1)
  assert.equal(miss.last,1350)
})

test('首辆阴霾装甲车对第六列大嘴花，早一帧被打死，晚一帧遭碾压',()=>{
  // 固定第一名阴霾兵的枪机相位。只测这辆直出的车，其它序号的射击间隔不同。
  assert.equal(relation('bite','hazeArmor'),1)
  for(const [delay,hp] of [[0,0],[137,0],[138,6],[207,300],[217,286],[218,0]]){
    const g=board(['bite'],['hazeArmor']),car=buy(g,'hazeArmor')
    advance(g,delay)
    const plant=buy(g,'bite',5)
    until(g,()=>!car.hp||!plant.hp)
    assert.equal(plant.hp,hp,'补种帧 '+delay)
    assert.equal(car.hp,hp?0:CARDS.hazeArmor.hp)
    if(hp)assert.equal(plant.chew-g.tick,40*HZ)
    else assert.equal(g.events.some(e=>e.kind==='hCrush'&&e.uid===car.uid),delay===218)
    assert.equal(g.z.stat.broken,0)
  }
})

test('大嘴花可吞造冰车、跳跳和独轮车，投石车能先在远处砸死它',()=>{
  for(const id of ['icecar','pogo','coaster','catapult']){
    const g=board(['bite'],[id]),plant=buy(g,'bite',5),u=buy(g,id)
    until(g,()=>!u.hp||!plant.hp)
    const eat=id!=='catapult'
    assert.equal(plant.hp,eat?CARDS.bite.hp:0,id)
    assert.equal(u.hp,eat?0:CARDS[id].hp,id)
    if(eat)assert.equal(plant.chew-g.tick,40*HZ)
    assert.equal(relation('bite',id),eat?1:-1,id)
  }
})

test('单墙能耗完融合僵尸三撞，剩余耐久与图鉴克制方向一致',()=>{
  for(const id of ['nut','tall']){
    const g=board([id],['fusion']),wall=buy(g,id,4),u=buy(g,'fusion')
    advance(g,40*HZ)
    assert.equal(u.crushes,3)
    assert.equal(wall.hp,CARDS[id].hp-3000)
    const x=u.x
    advance(g,5*HZ)
    assert.equal(u.x,x)
    assert.equal(g.z.stat.broken,0)
    assert.equal(relation(id,'fusion'),1)
  }
})

for(const id of ['pogo','coaster']){
  test(CARDS[id].name+'翻过普通双墙和成熟雷，第二格高坚果能断跳',()=>{
    for(const rear of ['nut','mine','tall']){
      const g=board(rear==='nut'?['nut']:['nut',rear],[id])
      const front=buy(g,'nut',5)
      if(rear==='nut')advance(g,g.p.cd.nut-g.tick)
      const back=buy(g,rear,4)
      if(rear==='mine'){
        advance(g,17*HZ)
        assert.ok(back.armed)
      }
      const u=buy(g,id)
      if(rear==='tall'){
        until(g,()=>u.lost,10*HZ)
        assert.ok(g.events.some(e=>e.kind==='bonk'&&e.uid===u.uid&&e.aim===back.uid))
        assert.ok(u.x>back.x&&u.x<front.x)
        advance(g,25*HZ)
        assert.equal(u.biting,back.uid)
        assert.ok(back.hp>0&&back.hp<CARDS.tall.hp)
        assert.equal(g.z.stat.broken,0)
      }else{
        until(g,()=>g.z.stat.broken===1)
        assert.equal(back.hp,CARDS[rear].hp)
        assert.ok(!u.lost)
      }
      assert.equal(front.hp,CARDS.nut.hp)
    }
  })
  test(CARDS[id].name+'失械后被怀表回拨，醒来的磁力菇保留吸取机会',()=>{
    const g=board(['magnet','coffee'],[id,'pocketwatch'])
    const magnet=buy(g,'magnet',5)
    buy(g,'coffee',5)
    advance(g,41)
    const rider=summoned(g,id,6,2),watch=summoned(g,'pocketwatch',6,2)
    watch.ring=g.tick+12
    advance(g)
    assert.ok(disarm(g,rider))
    // 先扣一发豌豆的血量，确保不是整个回拨没有生效而碰巧保留了失械。
    assert.equal(wound(g,rider,20,'p'),20)
    advance(g,12)
    assert.ok(watch.spent&&rider.lost&&rider.spent)
    assert.equal(rider.hp,CARDS[id].hp)
    advance(g,4)
    assert.ok(!magnet.asleep)
    assert.equal(magnet.cd,g.tick+1)
    const bucket=summoned(g,'bucket',6.5,2)
    advance(g)
    assert.ok(bucket.lost)
    assert.equal(magnet.cd-g.tick,15*HZ)
  })
}

test('黄油不定身融合僵尸，叠寒冰菇也不会让带跳具单位吃额外冻伤',()=>{
  for(const id of ['fusion','pogo','coaster','basic']){
    const g=board(['freeze','coffee'],[id]),shroom=buy(g,'freeze',0)
    buy(g,'coffee',0)
    until(g,()=>!shroom.asleep)
    const u=summoned(g,id,6,2)
    lob(g,'p','butter',0,2,u,40,1)
    advance(g)
    assert.equal(u.hp,CARDS[id].hp-40)
    const butter=u.butterUntil
    if(id==='fusion')assert.ok(!butter&&!u.stun)
    else assert.equal(butter-g.tick,4*HZ)
    until(g,()=>!shroom.hp,2*HZ)
    if(id==='fusion'){
      assert.ok(u.x<5.5&&!u.stun&&!u.slow)
    }else{
      assert.equal(u.slow-g.tick,20*HZ)
      if(id==='basic')assert.ok(u.stun-g.tick>=4*HZ&&u.stun-g.tick<=6*HZ)
      else assert.equal(u.stun,butter)
    }
    assert.equal(CARDS[id].hp-u.hp,id==='basic'?60:40,id)
  }
})
