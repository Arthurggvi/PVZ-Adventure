// 只重现给定接触、落地和时钟边界，不用人机胜率替代原档规则。
import assert from 'node:assert/strict'
import test from 'node:test'
import {CARDS,PICKS,TICK_RATE as HZ} from '../shared/cards.js'
import {units} from '../shared/promotion-book.js'
import {createMatch,advance} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned,byId,vanish,wound,iceShell} from '../shared/field.js'
import {harvest} from '../shared/drops.js'
import {afterPlant,produce,mature} from '../shared/plant-placement.js'
import {breathe,special,specialJob,stepOnMine} from '../shared/plant-effects.js'
import {attackRate,reflect,stun} from '../shared/promotion-status.js'
import {disarmActions} from '../shared/promotion-control.js'
import {tickPromotions,restorePlants} from '../shared/promotion-tick.js'
import {promotedCooldown,promotedPrice} from '../shared/promotions.js'
import {litBy} from '../shared/promotion-light.js'
import {fire} from '../shared/plant-flight.js'
import {tierBlast} from '../shared/promotion-zombie.js'
import {spell} from '../shared/plants.js'

function board(){
  const g=createMatch('support-13',{fixed:true})
  for(const side of ['p','z'])g[side].deck.push(...PICKS[side])
  setupField(g);g.phase='battle';g.p.cd={};g.z.cd={}
  g.units.length=0;g.events.length=0
  return g
}
const spawn=(g,key,level=0,x=3,y=2)=>summoned(g,key,x,y,0,level)
function plant(g,key,level=0,x=3,y=2){
  const u=spawn(g,key,level,x,y)
  afterPlant(g,u)
  return u
}
function resolve(g,to){
  while(g.tick<to){
    g.tick++
    for(const a of [...g.jobs])if(a.t===g.tick){
      g.jobs.splice(g.jobs.indexOf(a),1)
      spell(g,a)
    }
  }
}
const copy=g=>JSON.parse(JSON.stringify(g))

test('十一张补全路线的植物逐转部署，生命与卡牌冷却按当前转数结算',()=>{
  for(const key of ['twin','gloom','winter','gatling','rock','bloom','pokra','iceberg','sunbean','endurian','guardnut']){
    const g=board()
    assert.equal(units[key].steps.length,4,key)
    for(let n=1;n<=4;n++){
      const u=spawn(g,key,n)
      assert.equal(u.level,n,key)
      if(key==='gloom')assert.equal(u.maxHp,[0,600,1200,1800,3300][n])
    }
  }
})

test('向日葵与墓碑共享每次产出与同排相邻光环，独立守护坚果只按实际本体损失发盾',()=>{
  for(const [key,friend,foe] of [['sun','pea','basic'],['grave','basic','pea']]){
    const g=board(),farm=spawn(g,key,4),u=spawn(g,friend,0,2),v=spawn(g,foe,0,7)
    for(let i=0;i<9;i++){farm.cd=0;harvest(g,farm)}
    assert.deepEqual(g.drops.map(d=>d.amount),[50,65,80,95,110,125,140,150,150])
    assert.equal(wound(g,v,12,u.side,'direct',u),24)
    assert.equal(wound(g,u,12,v.side,'direct',v),6)
  }
  const g=board(),nut=spawn(g,'guardnut'),pea=spawn(g,'pea',0,1)
  wound(g,nut,199,'z');assert.equal(pea.guardHp,20)
  wound(g,nut,1,'z');assert.equal(pea.guardHp,40)
})

test('坚果满一秒无伤才得甲，保龄球跨快照继承，三转高坚果先代后排再封顶',()=>{
  const g=board(),nut=spawn(g,'nut',4),a=spawn(g,'pea',0,2)
  assert.equal(nut.hp,2*CARDS.nut.hp)
  g.tick=HZ;tickPromotions(g);assert.equal(nut.guardHp,100)
  wound(g,nut,139,'z');assert.equal(a.guardHp,20)
  wound(g,nut,1,'z');assert.equal(a.guardHp,40)
  vanish(g,nut,'dig')
  const h=copy(g)
  assert.equal(h.jobs.filter(j=>j.effect==='bowling').length,1)
  const tall=spawn(g,'tall',4)
  wound(g,a,50000,'z','crush')
  assert.equal(tall.hp,.9*CARDS.tall.hp*3)
  assert.equal(a.guardHp,40)
  tall.stun=999;tickPromotions(g);assert.equal(tall.stun,0)
})

test('南瓜从套壳时起独立计时，睡菇续血，双倍转移不溢出，破壳冻结与冷却只触发一次',()=>{
  const g=board(),host=plant(g,'freeze'),z=spawn(g,'basic',0,4.35,1)
  host.hp-=10;assert.ok(host.asleep)
  g.tick=7;plant(g,'pumpkin',4)
  g.p.cd.pumpkin=127
  wound(g,host,100,'z')
  g.tick=20;tickPromotions(g);assert.equal(host.shell,7800)
  g.tick=27;tickPromotions(g);assert.equal(host.shell,7880);assert.equal(host.hp,293)
  const lamp=spawn(g,'plantern',0,2),guard=spawn(g,'tall',3,4)
  wound(g,host,50000,'z')
  assert.equal(host.hp,293);assert.equal(host.shell,0)
  assert.equal(lamp.hp,300);assert.equal(guard.hp,CARDS.tall.hp*3)
  assert.equal(z.stun,27+7*HZ);assert.equal(g.p.cd.pumpkin,77)
})

test('路灯照明和护爆范围不同，旧状态受抑制但不丢失，四转按暖光代死',()=>{
  const g=board(),lamp=spawn(g,'plantern',4),v=spawn(g,'pea',0,1)
  assert.ok(litBy(lamp,v));assert.ok(!litBy(lamp,{x:0,y:2}))
  v.hp=100;v.stun=60
  g.tick=20;tickPromotions(g)
  assert.equal(v.hp,103);assert.equal(v.stun,0)
  lamp.ladderMute=1;g.tick++;tickPromotions(g);assert.equal(v.stun,60)
  delete lamp.ladderMute
  wound(g,v,1000,'z','blast',13)
  assert.equal(lamp.hp,0);assert.equal(v.hp,30);assert.equal(v.inv,g.tick+5*HZ)
})

test('多盏净化灯暂存新冰壳与控制，灭灯按剩余时间恢复，普通梯移除后不再封印',()=>{
  const g=board(),left=spawn(g,'plantern',3,1),right=spawn(g,'plantern',3),v=spawn(g,'pea',0,2)
  assert.ok(iceShell(g,v));assert.ok(!iceShell(g,v));assert.equal(v.iceShell,0)
  assert.ok(stun(g,v,10));v.ladder=true;v.ladderMute=1
  g.jobs.push({kind:'plantShot',uid:v.uid,t:50})
  disarmActions(g,v,40)
  assert.ok(g.jobs.some(a=>a.uid===v.uid))
  g.tick=5;tickPromotions(g)
  assert.equal(v.stun,0);assert.equal(v.ladderMute,0)
  vanish(g,left);v.ladder=false;g.tick=15;tickPromotions(g)
  assert.equal(v.iceShell,0);assert.ok(!v.disarmUntil)
  vanish(g,right);g.tick=16;tickPromotions(g)
  assert.equal(v.iceShell,3000);assert.equal(v.disarmUntil,40)
  assert.ok(!v.stun&&!v.ladderMute&&!v.suppressed)
})

test('路灯死亡所在爆炸仍保护整片九宫格，不借护甲支付，不阻挡另一炸源',()=>{
  const g=board(),lamp=spawn(g,'plantern',2),a=spawn(g,'pea',0,2),b=spawn(g,'pea',0,4)
  lamp.hp=15;lamp.guardHp=500
  wound(g,a,400,'z','blast',101)
  wound(g,b,400,'z','blast',101)
  assert.equal(lamp.hp,0);assert.equal(lamp.guardHp,500)
  assert.equal(a.hp,300);assert.equal(b.hp,300)
  wound(g,b,400,'z','blast',102);assert.equal(b.hp,0)
})

test('火龙草逐列推进且离场不撤火，血炎叠乘穿甲，斩戈不处决首领',()=>{
  const g=board(),src=spawn(g,'snap',4,1),targets=[2,3,4,5].map(x=>spawn(g,'bucket',0,x))
  breathe(g,1,2,null,false,src)
  assert.deepEqual(targets.map(v=>CARDS.bucket.hp-v.hp),[124,0,0,0])
  assert.deepEqual([g.events.at(-1).columns,g.events.at(-1).palette],[4,3])
  vanish(g,src)
  resolve(g,4);assert.equal(CARDS.bucket.hp-targets[1].hp,124)
  const h=copy(g)
  resolve(g,12);resolve(h,12)
  assert.deepEqual(targets.map(v=>CARDS.bucket.hp-v.hp),[124,124,124,124])
  assert.ok(targets.every(v=>v.armor===1100))
  assert.deepEqual(copy(g).units,h.units)
  const b=board(),z=spawn(b,'basic',0,2),boss=spawn(b,'blackGeneral',0,2,1)
  z.hp=50;boss.hp=500
  breathe(b,1,2,null,false,spawn(b,'snap',3,1))
  assert.equal(z.hp,0);assert.equal(boss.hp,454)
})

test('窝瓜王取代母砸，六次独立换靶，死目标不再吸引下一发，余震落在原格',()=>{
  const g=board(),u=spawn(g,'squash',4),z=spawn(g,'icecar',0,4)
  specialJob(g,{kind:'squashAim',x:4,y:2},u)
  assert.equal(u.hp,0);assert.equal(z.hp,CARDS.icecar.hp)
  resolve(g,4)
  assert.equal(z.hp,CARDS.icecar.hp-900)
  vanish(g,z)
  const other=spawn(g,'basic',0,2,3)
  resolve(g,5)
  const next=g.events.filter(e=>e.kind==='squashFall').at(-1)
  assert.deepEqual([next.x,next.y],[2,3])
  const h=copy(g)
  resolve(g,30);resolve(h,30)
  assert.equal(other.hp,0)
  assert.equal(g.events.filter(e=>e.kind==='squashFall').length,6)
  assert.equal(g.events.filter(e=>e.kind==='blast').length,6)
  assert.deepEqual(g.events.filter(e=>e.kind==='quake').map(e=>[e.x,e.y,e.t]),[[3,2,30]])
  assert.deepEqual(copy(g).events,h.events)
})

test('樱桃、辣椒和小窝瓜遵守每枚首领伤害上限，魅惑抵线爆炸独立按300点',()=>{
  for(const key of ['cherry','pepper','squash','hypno']){
    const g=board(),boss=spawn(g,'blackGeneral',0,4)
    if(key==='hypno'){
      const ally=spawn(g,'basic',0,4)
      ally.side='p';ally.hypnoBlast=true
      tierBlast(g,ally,1000)
    }else if(key==='squash'){
      specialJob(g,{kind:'squashAim',x:4,y:2},spawn(g,key,3))
      resolve(g,4)
    }else special(g,spawn(g,key,4))
    assert.equal(CARDS.blackGeneral.hp-boss.hp,key==='hypno'?300:key==='squash'?540:2700,key)
  }
})

test('大嘴花抛飞限面前三列，落地穿透，延迟击杀继续扣当前咀嚼',()=>{
  const g=board(),u=spawn(g,'bite',4,2),eaten=spawn(g,'basic',0,3)
  const delayed=spawn(g,'basic',0,5,1),behind=spawn(g,'basic',0,1,1)
  specialJob(g,{kind:'bite'},u)
  assert.equal(eaten.hp,0);assert.equal(u.chew,19*HZ)
  assert.equal(delayed.shift.end,9);assert.equal(behind.shift,undefined)
  resolve(g,8);assert.ok(delayed.hp>0)
  resolve(g,9);assert.equal(delayed.hp,0);assert.equal(u.chew,18*HZ)
  const b=board(),v=spawn(b,'bite',3,2),q=spawn(b,'basic',0,5)
  spawn(b,'basic',0,3);specialJob(b,{kind:'bite'},v)
  delete q.shift;resolve(b,9);assert.equal(q.hp,CARDS.basic.hp)
})

test('地刺只按本体已损生命补刀，残缺头盔不得计入',()=>{
  const g=board(),u=spawn(g,'spike',3),v=spawn(g,'bucket')
  v.armor-=500;v.hp-=539
  const hp=v.hp
  specialJob(g,{kind:'caltrop'},u)
  assert.equal(hp-v.hp,41);assert.equal(attackRate(g,u),2)
})

test('土豆地雷贴身触发，毁灭菇无坑，首领受十字和邻格两次 5% 伤害',()=>{
  const g=board(),m=plant(g,'mine',4),imp=spawn(g,'imp'),other=spawn(g,'basic',0,4,3)
  assert.ok(stepOnMine(g,m,imp));assert.equal(other.hp,0)
  assert.equal(g.drops.filter(d=>d.amount===50).length,2)
  const h=board(),d=plant(h,'doom',4)
  assert.equal(d.asleep,false)
  spawn(h,'basic');special(h,d)
  const boss=spawn(h,'blackGeneral',0,4)
  resolve(h,1)
  assert.equal(CARDS.blackGeneral.hp-boss.hp,180)
  assert.ok(!h.zones.some(z=>z.kind==='crater'))
})

test('毁灭菇十字击杀再次引爆，二跳幸存者承受恐惧，每名死者只有一次连锁',()=>{
  const g=board(),src=plant(g,'doom',3,1,2)
  const first=spawn(g,'basic',0,1,2),second=spawn(g,'basic',0,7,2)
  const third=spawn(g,'basic',0,7,0),survivor=spawn(g,'bucket',0,7,4)
  special(g,src)
  assert.equal(first.hp,0);assert.ok(second.hp>0)
  resolve(g,1)
  assert.equal(second.hp,0);assert.ok(third.hp>0)
  resolve(g,2)
  assert.equal(third.hp,0);assert.ok(survivor.hp>0)
  assert.equal(survivor.fragile,100);assert.equal(survivor.fearUntil,g.tick+5*HZ)
  resolve(g,6);assert.ok(!g.jobs.some(a=>a.effect==='doom'))
})

test('冻原结算在基础冻伤之后，Real 绕二类不绕一类，受冻者深寒时长24秒',()=>{
  const g=board(),u=spawn(g,'freeze',4),a=spawn(g,'bucket',0,5),b=spawn(g,'door',0,6)
  special(g,u)
  assert.equal(a.armor,CARDS.bucket.armor-101)
  assert.equal(b.armor,CARDS.door.armor)
  assert.equal(b.hp,CARDS.door.hp-101)
  assert.equal(a.slow,24*HZ);assert.equal(a.fragile,50)
  assert.ok(g.suspendWave>=6*HZ)
})

test('辣椒地火从半秒首次结算，四转翻倍，跳起不触地，火焰死亡按一格半径传播',()=>{
  const g=board(),u=spawn(g,'pepper',4)
  special(g,u)
  const z=spawn(g,'icecar',0,5),air=spawn(g,'balloon',0,4)
  air.air=1
  g.tick=9;tickPromotions(g);assert.equal(z.hp,CARDS.icecar.hp)
  g.tick=10;tickPromotions(g);assert.equal(z.hp,CARDS.icecar.hp-80)
  assert.equal(z.burn.factor,2);assert.equal(air.hp,CARDS.balloon.hp)
  const b=board(),src=spawn(b,'pepper',3)
  const adjacent=spawn(b,'basic',0,4),diagonal=spawn(b,'basic',0,4,3)
  wound(b,spawn(b,'basic'),1800,'p','ash',src)
  assert.ok(adjacent.burn);assert.ok(!diagonal.burn)
})

test('蒜毒按整秒直扣原受害者，不转护卫。技能护甲计金叶不计阳光',()=>{
  const g=board(),u=spawn(g,'garlic',4),q=spawn(g,'basic',0,4.3),bucket=spawn(g,'bucket',4,5)
  u.guardHp=90;wound(g,u,90,'z')
  assert.equal(g.p.goldenLeaves,2);assert.ok(!g.drops?.length)
  wound(g,u,90,'z');assert.equal(g.p.goldenLeaves,4);assert.equal(g.drops.at(-1).amount,25)
  const hp=bucket.hp
  g.tick=60;tickPromotions(g);assert.equal(q.garlicPoison,1)
  g.tick=80;tickPromotions(g)
  assert.equal(q.hp,CARDS.basic.hp-5);assert.equal(bucket.hp,hp)
})

test('阳光菇优惠不无限连锁，扩散不占普通格，四转成长减半冷却',()=>{
  const g=board(),a=plant(g,'sunshroom',4,2)
  assert.equal(g.p.cd.sunshroom,0);assert.equal(a.asleep,false)
  g.p.cd.sunshroom=100;plant(g,'sunshroom',4,1)
  assert.equal(g.p.cd.sunshroom,100);assert.ok(!g.p.rebate.sunshroom)
  a.cd=0;produce(g,a);assert.equal(g.drops.at(-1).amount,23)
  mature(g,a);assert.equal(g.p.cd.sunshroom,50)
  assert.equal(g.units.filter(v=>v.spread&&v.x===1&&v.y===2).length,1)
  a.cd=0;produce(g,a);assert.equal(g.drops.at(-1).amount,38)
})

test('吞碑回收读取该株冻结费用，不读新卡阶与临时折扣。四转不会原地循环吞碑',()=>{
  const g=board(),sun=plant(g,'sun',1),u=plant(g,'gravebuster',4)
  g.p.levels.sun=4;g.p.rebate={sun:50}
  assert.equal(u.eat,sun.uid)
  special(g,u)
  assert.deepEqual(g.drops.map(d=>d.amount),[50,125])
  resolve(g,1)
  assert.ok(g.units.some(v=>v.hp>0&&v.level===4&&v.key!=='gravebuster'))
})

test('咖啡按唤醒前状态合并支付，睡菇只扣20%，清醒扣30%，死者不领盾',()=>{
  const g=board(),v=spawn(g,'pea'),sleep=plant(g,'freeze',0,2),weak=spawn(g,'pea',0,4)
  weak.hp=90;g.p.cd.coffee=200
  plant(g,'coffee',4)
  assert.equal(weak.hp,0);assert.equal(weak.guardHp,undefined)
  assert.equal(v.hp,210);assert.equal(v.guardHp,2000);assert.equal(v.coffeeEnd,200)
  assert.equal(sleep.hp,240);assert.ok(sleep.waking>0);assert.equal(g.p.cd.coffee,300)
})

test('魅惑按脚点取九格，死亡时再选最近四名合格者。磁力菇吸满十三件再按实际耐久送甲',()=>{
  const g=board(),near=spawn(g,'basic',0,4.4)
  const host=plant(g,'hypno',4);assert.ok(near.hypnoBlast)
  const others=[5,6,7,8,8.1].map(x=>spawn(g,'basic',0,x))
  wound(g,host,900,'z')
  assert.deepEqual(others.map(v=>v.side),['p','p','p','p','z'])
  const h=board(),magnet=plant(h,'magnet',4,1),friend=spawn(h,'pea',0,2)
  for(let i=0;i<14;i++)spawn(h,'bucket',0,7,i%5)
  special(h,magnet)
  assert.equal(magnet.cd,27*HZ)
  assert.equal(magnet.metalGift,13*CARDS.bucket.armor)
  h.tick=magnet.cd;tickPromotions(h);assert.equal(friend.guardHp,13*CARDS.bucket.armor)
})

test('三叶草风距与降冷却，保护伞反弹独立扣本体、护爆和攻速光环不叠加',()=>{
  const g=board(),wind=spawn(g,'blover',4),z=spawn(g,'basic',0,1)
  g.p.cd.pea=300;special(g,wind)
  assert.equal(z.shift.tx,7);assert.equal(g.p.cd.pea,200)
  const h=board(),a=spawn(h,'umbrella',4),u=spawn(h,'pea',0,2)
  spawn(h,'umbrella',3,1);a.guardHp=100
  assert.equal(attackRate(h,u),1.3)
  const ball={x:3.5,y:2,dx:-.4,dy:0,side:'z',key:'carbon',damage:80}
  assert.equal(reflect(h,ball),true);assert.equal(ball.side,'p')
  assert.equal(a.hp,CARDS.umbrella.hp-12);assert.equal(a.guardHp,100)
  wound(h,u,2000,'z','blast',10);assert.equal(u.hp,300)
})

test('火炬洛基在同一场景快照内稳定选择原生弹种',()=>{
  const g=board(),pea=spawn(g,'pea',0,0)
  spawn(g,'torch',4,1);spawn(g,'bucket',0,5)
  pea.cd=1000;fire(g,pea)
  const h=copy(g)
  advance(g,6);advance(h,6)
  assert.ok(g.shots.some(a=>a.loki))
  assert.deepEqual(copy(g).shots,copy(h).shots)
})

test('逆时草还原历史攻击时钟、壳与成长，清撤后来种下的新株，成熟任务不会重复',()=>{
  const g=board(),old=plant(g,'sunshroom',2)
  g.p.levels.thyme=2
  old.cd=73
  plant(g,'pumpkin',3)
  tickPromotions(g)
  const initial=old.growAt
  g.tick=30;old.cd=900;old.shell=12;old.hp=20
  const fresh=plant(g,'pea',0,1);tickPromotions(g)
  g.tick=100;tickPromotions(g)
  restorePlants(g,spawn(g,'thyme',2,5))
  assert.equal(old.hp,300);assert.equal(old.cd,173)
  assert.equal(old.shell,8000);assert.equal(old.shellMax,8000)
  assert.equal(old.growAt,initial+100);assert.equal(fresh.hp,0)
  assert.equal(g.jobs.filter(a=>a.kind==='mature'&&a.uid===old.uid).length,1)
  assert.equal(byId(g,old.uid),old)
  assert.equal(promotedCooldown(g,'thyme'),Math.ceil(CARDS.thyme.cd*1.2*HZ))
  assert.equal(promotedPrice(g,'p','thyme'),CARDS.thyme.cost+100)
})
