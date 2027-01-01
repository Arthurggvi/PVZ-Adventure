import test from 'node:test'
import assert from 'node:assert/strict'
import {lane,play,plant,alive,close,deterministic,until} from './path-assault-fixture.mjs'
import {act,advance} from '../shared/match.js'
import {CARDS} from '../shared/cards.js'
import {spotError} from '../shared/battle.js'
import {summoned,wound,disarm,iceShell,crackIce,slow} from '../shared/field.js'
import {tierSpeed} from '../shared/promotion-zombie.js'
import {bodyMax,tierOf} from '../shared/promotions.js'
import {bitePace} from '../shared/path-assault.js'

test('普通僵尸 · 四阶冷却和独立付费，四转连续放三次后逐次补回',()=>{
  for(let level=1;level<=4;level++){
    const g=lane(),v=play(g,'basic',level)
    assert.equal(g.z.cycle.basic,level>=3?50:100)
    if(level===4){
      play(g,'basic',level);play(g,'basic',level)
      assert.equal(g.z.resupply.count,0)
      const cmd={kind:'play',id:'basic',x:6,y:2}
      advance(g,49);assert.match(act(g,'z',cmd),/冷却/)
      advance(g);assert.equal(g.z.resupply.count,1)
      assert.equal(act(g,'z',cmd),'');assert.equal(g.z.stat.spent,4*CARDS.basic.cost)
    }
    const n=g.z.money
    wound(g,v,100000,'p','ash')
    assert.equal(g.z.money-n,level===1?0:25)
    wound(g,summoned(g,'basic',4,2,0,level),100000,'p','ash')
    assert.equal(g.z.money-n,level===1?0:25)
  }
})
test('普通僵尸 · 太阳实际付款与零费、力量封顶、怀表复生不给第二次退款',()=>{
  for(const discount of [8,28,-1]){
    const g=lane()
    g.z.tarot=discount<0?'strength':'sun';g.z.discounts={basic:discount}
    const u=play(g,'basic',2),paid=g.z.stat.spent
    const n=g.z.money
    wound(g,u,10000,'p')
    assert.equal(g.z.money-n,Math.min(25,paid))
    const r=summoned(g,'basic',5,1,0,2,false,u.uid)
    wound(g,r,10000,'p')
    assert.equal(g.z.money-n,Math.min(25,paid))
  }
})
test('探险家 · 三秒、六秒与熄火，连续两格只封真正焚毁的地格',()=>{
  for(const level of [1,2,3,4]){
    const g=lane(),u=play(g,'explorer',level)
    const x=u.x;advance(g,60)
    close(x-u.x,1.5,.013)
    assert.equal(tierSpeed(g,u),level>=3?2:1)
    u.x=5.9
    const a=plant(g,5,2,'pea'),b=plant(g,4,2,'pea')
    advance(g)
    assert.equal(a.hp===0,level>=2)
    assert.equal(b.hp===0,level===4)
    if(level===2)assert.equal(u.x,5.9)
    if(level===3)assert(u.x<5.9)
    if(level===4){
      assert.match(spotError(g,'p','pea',5,2),/坑洞/)
      assert.match(spotError(g,'p','pea',4,2),/坑洞/)
      advance(g,119);assert(spotError(g,'p','pea',5,2))
      advance(g);assert.equal(spotError(g,'p','pea',5,2),'')
    }
  }
  const g=lane(),u=play(g,'explorer',4)
  u.x=5.1
  const a=plant(g,5),b=plant(g,4)
  b.inv=g.tick+10
  advance(g);assert.equal(a.hp,0);assert.equal(g.zones.length,1)
  slow(g,u,30);assert.equal(u.charge,0)
  advance(g,12);assert.ok(b.hp>0)
})
test('穴居 · 开场三块冰已推出，本体阵亡不影响滑行；二转濒死仍推且先跟进',()=>{
  const g=lane(),u=play(g,'caveman',1)
  const blocks=alive(g,'frostimp'),x=blocks.map(v=>v.x)
  assert.equal(blocks.length,3)
  wound(g,u,1e6,'p','ash');advance(g,14)
  blocks.forEach((v,i)=>close(x[i]-v.x,2))
  const h=lane(),q=play(h,'caveman',2)
  q.hp=q.deathHP+1
  advance(h,14)
  const tail=alive(h,'frostimp')[0];q.x=tail.x+.79
  advance(h);assert.equal(q.action,'push')
  const before=q.x,t0=tail.x
  advance(h,28)
  close(t0-tail.x,2);assert(q.x<before)
})
test('穴居 · 碎冰释放同阶小鬼并补到尾部，上限为三块，独立自走冰每五秒再加一块',()=>{
  const g=lane(),u=play(g,'caveman',3)
  advance(g,14)
  for(let i=0;i<4;i++){
    const block=alive(g,'frostimp').find(v=>v.stone)
    assert(block)
    wound(g,block,block.armor,'p')
    assert.equal(block.stone,undefined);assert.equal(block.snowLayers,1)
    assert.equal(block.armor,block.bodyMax);assert.equal(block.level,3)
    if(i<3)until(g,()=>alive(g,'frostimp').length>=4+i)
  }
  assert.equal(u.iceReplaced,3);assert.equal(alive(g,'frostimp').length,6)
  const h=lane(),q=play(h,'caveman',4),x=q.x
  advance(h,14)
  const tail=alive(h,'frostimp')[0]
  const sx=tail.x
  advance(h,10);assert(tail.x<sx);close(q.x,x)
  // 该行守军清掉第一波及破冰增援，避免空跑撞车、扫掉召援者。
  for(let i=0;i<65;i++){
    for(const v of alive(h,'frostimp'))wound(h,v,1e6,'p','ash')
    advance(h)
  }
  assert.equal(q.iceReplaced,3)
  const id=h.uid
  advance(h,11);assert(h.uid>id);assert.equal(q.x,x)
  assert.equal(q.nextIce,q.born+200)
  deterministic(h,12)
})
test('雪人小鬼 · 一层、二层雪甲均转移溢伤；四转第二名延迟一秒，雪甲不阻止移动与啃咬',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),v=play(g,'frostimp',lv)
    assert.equal(g.z.cycle.frostimp,(lv>=2?25:50)*20)
    const copies=alive(g,'frostimp')
    assert.equal(copies.length,lv===4?2:1)
    if(lv===4){assert.equal(copies[1].born-v.born,20);assert.equal(copies[1].armor,v.armor)}
    assert.equal(v.armor,bodyMax(v))
    const p=plant(g,5);advance(g,88);assert(v.x<6&&p.hp<CARDS.nut.hp&&v.biting)
    const max=v.bodyMax,n=max+37
    assert.equal(wound(g,v,n,'p'),n)
    assert.equal(v.armor,lv>=3?max-37:0)
    if(lv>=3){assert.equal(v.hp,max*2-37);wound(g,v,max,'p');assert.equal(v.hp,max-37)}
  }
  const g=lane(),q=play(g,'caveman',4),v=alive(g,'frostimp')[0]
  const cold=v.armor,n=cold+v.bodyMax*2+9
  assert.equal(wound(g,v,n,'p'),n)
  assert.equal(v.armor,0);assert.equal(v.hp,v.bodyMax-9)
  assert.equal(q.iceReplaced,1)
})
test('全明星 · 每档从实际冲撞帧计时，可再次冲撞同一个目标',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'allstar',lv),p=plant(g,5,2,'nut',1e6)
    u.x=5.2
    advance(g,5)
    assert.equal(p.hp,1e6-1500)
    const gap=(6-lv)*20
    assert.equal(u.tackleReady-g.tick,gap)
    advance(g,gap-1);assert(!u.charge)
    advance(g);assert.equal(u.action,'tackle')
    const hp=p.hp;advance(g,4);assert.equal(hp-p.hp,1500)
  }
})
test('猎人 · 近距离、整行和首发多目标，冰封本体倍率 2/3/4/6，友方破壳后恢复',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'hunter',lv)
    const plants=[5,4,1,0].map(x=>plant(g,x,2,'nut',50000))
    advance(g,59)
    const frozen=plants.filter(p=>p.iceShell>0)
    assert.equal(frozen.length,[0,1,2,2,3][lv])
    const v=plants[0],hp=v.hp
    wound(g,v,100,'z','direct',u)
    assert.equal(hp-v.hp,[0,200,300,400,600][lv])
    assert.equal(v.iceShell,3000)
    wound(g,v,3000,'p','direct',plants[1])
    assert.equal(v.iceShell,0)
    assert.equal(wound(g,v,100,'z'),100)
    advance(g,38)
    assert.equal(plants[0].iceShell,3000)
    if(lv>=3)assert(plants[2].iceShell>0)
  }
})
test('猎人 · 同帧雪弹不争抢目标，四转第四轮无装填间隔',()=>{
  const g=lane(),u=play(g,'hunter',4)
  summoned(g,'hunter',6,2,30,4)
  for(let i=0;i<6;i++)plant(g,i)
  advance(g,45)
  assert.equal(new Set(g.shots.filter(a=>a.key==='snowball').map(a=>a.aim)).size,6)
  advance(g,14)
  for(let i=0;i<3;i++){
    for(const v of g.units)if(v.iceShell)crackIce(g,v,3000)
    advance(g,38)
    assert.equal(g.units.filter(v=>v.iceShell).length,6)
  }
  assert(u.volley<=g.tick)
})
test('滑雪 · 普通跳跃、冰面免费跳跃、二次越障与落地冲刺',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'ski',lv)
    u.x=5.1;plant(g,5);plant(g,3)
    advance(g)
    assert(u.jump?.ski);assert.equal(u.jump.end-g.tick,lv>=2?18:44)
    advance(g,lv>=2?18:44)
    close(u.x,3.1)
    if(lv===1)assert(u.hold>g.tick)
    if(lv===2){advance(g);assert.equal(u.biting,g.units[2].uid)}
    if(lv===3){advance(g);assert.equal(u.skiUsed,2)}
    if(lv===4){advance(g);assert(u.biting);assert.equal(bitePace(g,u),2)}
  }
  const g=lane(),u=play(g,'ski',4),p=plant(g,5)
  u.x=5.1;iceShell(g,p);advance(g,19)
  assert(!u.skiUsed);advance(g,9);close(u.x,2.1);assert(!u.skiDash)
})
test('火箭小鬼 · 推力、提前截停、防护和双发时间轴',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'rocketimp',lv)
    advance(g,41)
    close(u.x,lv>=3?2:4);assert(!u.thrust)
    assert.equal(wound(g,u,10,'p'),lv>=2?0:10)
    advance(g,21);assert.equal(wound(g,u,10,'p'),10)
    const c=alive(g,'rocketimp')
    assert.equal(c.length,lv===4?2:1)
    if(lv===4)assert.equal(c[1].born-u.born,12)
  }
  const g=lane(),u=play(g,'rocketimp',4);plant(g,5)
  advance(g,37);assert(u.biting&&u.x>=5&&u.x<=5.46)
  const fast=lane(),r=play(fast,'rocketimp',3),target=plant(fast,5)
  fast.quickChime=r.born+100;r.x=5.53;advance(fast,31)
  assert.equal(r.biting,target.uid);assert(r.x>=5&&r.x<=5.46)
})
test('蘑菇 · 本体首发、施放者生命回复、独立菌体与三株沿途上限',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'mushroom',lv)
    u.x=6
    const p=plant(g,5,3,'nut',20000),far=plant(g,4,3,'nut',20000)
    const ally=summoned(g,'cone',6,1,0,4)
    ally.hp-=2000;const hp=ally.hp
    advance(g)
    assert.equal(p.hp,19900);assert.equal(far.hp,lv===4?19900:20000)
    assert.equal(ally.hp-hp,Math.ceil(u.bodyMax*.05))
    advance(g,lv===1?59:29);assert.equal(p.hp,19800)
    u.x=6;advance(g,lv===1?60:30);assert.equal(p.hp,19700)
    wound(g,u,1e7,'p')
    assert.equal(alive(g,'fungus')[0].mist,lv)
    advance(g,6)
    assert(alive(g,'fungus')[0].cd>g.tick)
  }
  const g=lane(),u=play(g,'mushroom',4)
  advance(g,320);assert.equal(u.spawnedFungi.length,3)
  assert.equal(alive(g,'fungus').length,3)
  wound(g,u,1e7,'p');assert.equal(alive(g,'fungus').length,4)
})
test('石像 · B-I 列可部署，原格不清场，第三阶实弹止于壳，第四阶一击穿四层',()=>{
  const g=lane()
  g.z.levels.statue=1
  for(let x=0;x<9;x++)for(let y=0;y<5;y++)assert.equal(!!spotError(g,'z','statue',x,y),x===0)
  const p=plant(g,3),u=play(g,'statue',4,3)
  assert.equal(p.hp,CARDS.nut.hp)
  const statues=alive(g,'statue')
  assert.equal(statues.length,2);assert(u.x<statues[1].x)
  for(const s of statues){
    assert.equal(s.hp,2*tierOf(s).shell)
    wound(g,s,s.hp+900,'p','blast')
  }
  assert.equal(alive(g,'basic').length,4)
  assert(alive(g,'basic').every(v=>v.level===4&&!v.basicRefund))
  for(const key of ['fume','boom','electric','cactus'])for(const lv of [2,3]){
    const h=lane(),wall=summoned(h,'statue',3,2,0,lv)
    const a={key,source:0,side:'p',x:2.4,y:2,lane:2,dx:.6,speed:.6,dy:0,t:h.tick,origin:2.4,damage:25,through:[],turn:9,sparkAt:1e6}
    h.shots.push(a);advance(h)
    assert(wall.hp<wall.maxHp,key)
    assert.equal(h.shots.includes(a),lv===2,key)
  }
})
test('大型融合 · 不减速、原受伤分裂、0.8 秒重击与每次仅一个额外分裂',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'fusion',lv);u.x=5.2
    const targets=[1,2,3].map(y=>plant(g,5,y,'nut',2e4))
    advance(g)
    assert.equal(targets[1].hp,19000)
    assert.equal(targets[0].hp,lv===4?19000:20000)
    if(lv===1){assert(u.jump?.rebound);advance(g,13);close(u.x,7.2)}
    else{
      // 对撞击产生的跟班单独冻结，隔离本体 0.8 秒冲击的伤害。
      for(let t=1;t<=48;t++){
        for(const child of alive(g,'basic'))child.stun=g.tick+100
        advance(g)
        if(t===15)assert.equal(targets[1].hp,19000)
      }
      assert.equal(targets[1].hp,16000)
      assert.equal(alive(g,'basic').length,lv>=3?4:0)
      assert(alive(g,'basic').every(v=>v.level===lv))
    }
    wound(g,u,700,'p')
    assert.equal(alive(g,'basic').length,lv>=3?5:1)
    for(const p of targets)p.hp=0
    u.crushes=7;const x=u.x;advance(g,20)
    close(x-u.x,CARDS.fusion.speed)
  }
})
test('火箭 · 固定同阶铁桶，首次破甲自动补充，点火有时限且不能越过植物',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'rocket',lv),gear=tierOf(u).gear[1]
    assert.equal(u.helmet,2);assert.equal(u.armor,gear)
    assert.equal(tierSpeed(g,u),lv>=2?2:1);assert.equal(bitePace(g,u),lv>=2?2:1)
    wound(g,u,gear+9,'p');assert.equal(u.armor,lv>=3?gear-9:0)
    if(lv>=3){disarm(g,u);assert(!u.armor)}
    u.x=5.12;plant(g,5,2,'nut',1e6)
    advance(g,60);assert(u.x>=5&&u.biting)
    assert.equal(tierSpeed(g,u),lv>=3?2:1)
    advance(g,60);assert.equal(tierSpeed(g,u),lv===4?2:1)
  }
})
