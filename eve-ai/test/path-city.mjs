import test from 'node:test'
import assert from 'node:assert/strict'
import {lane,play,plant,alive,close,deterministic,until} from './path-assault-fixture.mjs'
import {advance} from '../shared/match.js'
import {CARDS} from '../shared/cards.js'
import {summoned,wound,disarm,job} from '../shared/field.js'
import {tierSpeed} from '../shared/promotion-zombie.js'
import {bitePace} from '../shared/path-assault.js'

test('都市撑杆 · 半血保杆、越障投枪、不回击越过的植物，二转跳时、三转二跳、四转每跳三枪',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'neonpole',lv),a=plant(g,5),b=plant(g,4),c=plant(g,3)
    u.x=5.45
    wound(g,u,Math.ceil(u.hp/2),'p')
    assert(!u.spent);assert.equal(g.shots.length,0)
    advance(g,30)
    const duration=lv===1?58:24
    assert.equal(u.jump.end-g.tick,duration)
    assert.equal(g.shots[0].x,4.45)
    advance(g,duration)
    assert.equal(a.hp,CARDS.nut.hp);assert.equal(CARDS.nut.hp-b.hp,lv===4?1800:600)
    assert.equal(alive(g,'barrier').length,1)
    assert.equal(!!u.spent,lv<3)
    if(lv>=3){
      advance(g,25)
      assert.equal(alive(g,'barrier').length,2)
      assert.equal(CARDS.nut.hp-c.hp,lv===4?1800:600)
      assert(u.spent)
    }
    if(lv>=2){
      const x=u.x
      for(const v of [a,b,c])v.hp=0
      advance(g,20);close(x-u.x,CARDS.neonpole.speed)
    }
  }
})
test('都市报纸 · 首破立即冲锋，三秒自动撕报及同排/邻排增益，爆炸能穿保护',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'neonpaper',lv)
    const a=summoned(g,'basic',8,2),b=summoned(g,'basic',8,3)
    advance(g,30)
    if(lv===1)wound(g,u,u.armor+50,'p')
    else{advance(g,59);assert(u.armor>0);advance(g)}
    assert(u.lost&&u.rushAt===g.tick&&!(u.hold>g.tick))
    assert.equal(wound(g,u,100,'p'),0)
    assert.equal(tierSpeed(g,u),1)
    assert.equal(tierSpeed(g,a),lv>=3?2:1)
    assert.equal(tierSpeed(g,b),lv===4?2:1)
    assert.equal(bitePace(g,a),lv===4?2:1)
    const x=u.x
    advance(g,10);close(x-u.x,CARDS.neonpaper.speed*5.2/2)
    assert.equal(wound(g,u,100,'p','blast'),100)
    advance(g,lv===4?110:70)
    assert.equal(tierSpeed(g,a),1);assert.equal(bitePace(g,b),1)
  }
  const g=lane(),u=play(g,'neonpaper',4),p=plant(g,5)
  advance(g,30);u.x=5.1;wound(g,u,u.armor+50,'p');advance(g,3)
  assert(p.hp<CARDS.nut.hp)
})
test('都市舞王 · 立即出土，五秒补人，四阶跨五行，待复生者不会被重复补位',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'neondancer',lv)
    advance(g)
    const members=alive(g,'neonbackup')
    assert.equal(members.length,lv>=3?8:4)
    assert(members.every(v=>v.born===g.tick+30&&v.level===lv&&v.boss===u.uid))
    if(lv===4)assert.equal(new Set(members.map(v=>v.y)).size,5)
    advance(g,40)
    assert(members.every(v=>v.danceAt))
    if(lv===1)continue
    const old=members[0]
    if(lv===4){
      advance(g,15)
      wound(g,old,1e7,'p')
      assert.equal(g.jobs.filter(a=>a.kind==='encore').length,1)
      advance(g,5);assert.equal(alive(g,'neonbackup').length,7)
      advance(g,15)
      const mate=alive(g,'neonbackup').find(v=>v.recovered)
      assert(mate&&mate.boss===u.uid)
      wound(g,mate,1e7,'p')
      assert.equal(g.jobs.filter(a=>a.kind==='encore').length,0)
    }else wound(g,old,1e7,'p','devour')
    const count=members.length
    assert.equal(alive(g,'neonbackup').length,count-1)
    u.x=5.1
    for(let y=0;y<5;y++)plant(g,5,y,'nut',1e5)
    until(g,()=>alive(g,'neonbackup').length===count,62)
    assert.equal(g.tick,g.start+1+(lv===4?120:100))
    deterministic(g,25)
  }
})
test('都市气球 · 五击破裂、全程滑翔保护、换球再推进，最后一球落地',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'neonballoon',lv)
    assert.equal(tierSpeed(g,u),lv>=2?2:1)
    const n=lv===4?3:2
    for(let i=1;i<=n;i++){
      u.x=8
      for(let j=0;j<5;j++)wound(g,u,1000,'p')
      assert(u.jump?.glide);assert(!u.air)
      assert.equal(wound(g,u,100,'p'),lv>=3?0:20)
      advance(g,17);close(u.x,lv>=3?4:5)
      assert.equal(u.air,i<n)
      if(i<n){
        assert.equal(u.armor,5)
        if(lv===4){advance(g);close(u.x,3)}
      }
    }
  }
  const g=lane(),u=play(g,'neonballoon',4)
  u.x=4.1
  for(let j=0;j<5;j++)wound(g,u,1,'p')
  advance(g,18)
  assert.equal(u.hp,0);assert(g.carts[2]<0)
})
test('都市巨人 · 入场投送独立于三个生命阈值，二转双投相隔一格，四转优先三个后排落地即咬',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'neongiant',lv)
    const targets=[0,2,3,5].map(x=>plant(g,x,2,'nut',1e5))
    advance(g)
    const batch=alive(g,'imp')
    assert.equal(batch.length,lv===4?3:lv>=2?2:1)
    assert(batch.every(v=>v.level===lv&&v.jump?.imp))
    if(lv===2||lv===3)close(batch[1].jump.tx-batch[0].jump.tx,1)
    if(lv===4){
      assert.deepEqual(batch.map(v=>v.jump.tx),[0,2,3])
      until(g,()=>!batch[0].jump)
      assert.equal(batch[0].biting,targets[0].uid)
    }
    assert(!u.thrown)
    if(lv===2){
      const total=u.bodyMax
      for(let i=1;i<=3;i++){
        wound(g,u,Math.ceil(total*.30),'p')
        until(g,()=>u.thrown===i,40)
        assert.equal(alive(g,'imp').length,2*(i+1))
      }
    }
    if(lv===3){
      u.x=3.4
      advance(g,77)
      wound(g,u,Math.ceil(u.bodyMax*.31),'p')
      advance(g,22)
      assert.equal(u.thrown,1)
      assert.equal(alive(g,'imp').length,4)
      advance(g,28)
      assert.equal(u.thrown,1)
      assert.equal(alive(g,'imp').length,6)
      assert(alive(g,'imp').filter(v=>v.jump).every(v=>v.jump.tx<=u.x))
    }
  }
})
test('惊喜盒 · 拖动越障且点按遇敌开启，三转独立烟花、四转次爆和棋盘边缘',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'parcel',lv,6,2,{tx:3})
    const front=plant(g,5),center=plant(g,3,2,'nut',20000),side=plant(g,4,3,'nut',20000),rear=plant(g,1,2,'nut',20000)
    until(g,()=>u.bomb)
    assert.equal(Math.round(u.x),3)
    assert.equal(front.hp,CARDS.nut.hp)
    assert.equal(u.hold-g.tick,lv>=2?5:20)
    assert.equal(g.tick-u.born,lv>=2?72:144)
    if(lv>=3)wound(g,u,1e7,'p')
    advance(g,lv>=2?5:20)
    assert.equal(center.hp,11000)
    if(lv>=3)assert.equal(side.hp,18200)
    else{assert.equal(side.hp,20000);advance(g,22);assert.equal(side.hp,18200)}
    if(lv===4){advance(g,20);assert.equal(rear.hp,11000)}
  }
  const g=lane(),u=play(g,'parcel',2);plant(g,5)
  until(g,()=>u.bomb);assert.equal(Math.round(u.x),5)
  wound(g,u,1e7,'p');advance(g,6)
  assert.equal(alive(g,'nut')[0].hp,CARDS.nut.hp)
  const h=lane(),v=play(h,'parcel',4,6,2,{tx:1}),p=plant(h,0,2,'nut',20000)
  v.x=1.2;advance(h,55);assert.equal(p.hp,9200)
})
test('独轮车 · 取消失衡与起跳停顿，三转保留连跳，四转连跨三个格位，高坚果能截停',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'coaster',lv)
    u.x=5.6;plant(g,5);plant(g,4);plant(g,3)
    advance(g)
    if(lv===1){assert.equal(u.bounce.kind,'windup');advance(g,7)}
    assert(u.jump?.vault)
    close(u.jump.ax-u.jump.tx,lv===4?3:2)
    assert.equal(u.jump.end-u.jump.start,lv===4?10:16)
    advance(g,u.jump.end-u.jump.start)
    assert.notEqual(u.bounce.kind,'sway')
    if(lv===1)assert.equal(u.bounce.kind,'windup')
    if(lv===2||lv===3)assert(u.jump?.vault)
    if(lv===3){advance(g,13);assert.equal(u.chain,2)}
    if(lv>=3){
      const speed=1+.25*u.chain,x=u.x
      advance(g,40);close(x-u.x,2*CARDS.coaster.speed*speed);assert(u.chain)
    }
  }
  const g=lane(),u=play(g,'coaster',4);u.x=5.6
  plant(g,5);plant(g,4,2,'tall')
  advance(g,12);assert(u.lost)
})
test('摄影师 · 首次有效取景、邻行与全纵深，取消未射出的子弹但保留在途弹',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'paparazzo',lv)
    advance(g,30);assert(!g.events.some(e=>e.kind==='flash'))
    const a=plant(g,3,2,'pea',3000),b=plant(g,3,1,'pea'),c=plant(g,0,2,'pea')
    const sun=plant(g,4,2,'sun')
    job(g,'plantShot',9,{plant:true,uid:a.uid,x:a.x,y:a.y})
    const shot={key:'pea',side:'p',x:1,y:2,dx:.14,dy:0,lane:2,t:g.tick,damage:20}
    g.shots.push(shot)
    advance(g)
    assert.equal(a.dazzle-g.tick,lv===4?80:60)
    assert.equal(!!b.dazzle,lv>=2);assert.equal(!!c.dazzle,lv===4);assert(!sun.dazzle)
    assert(!g.jobs.some(j=>j.kind==='plantShot'&&j.uid===a.uid))
    assert(g.shots.includes(shot))
    assert.equal(u.focus-g.tick,lv>=3?100:240)
    u.x=lv===4?3:3.1
    advance(g,100)
    assert(a.hp>0)
    assert.equal(a.dazzle>g.tick,lv>=3)
  }
})
test('空中飞人 · 抓取与着陆停顿分离，三转八格、四转最近副目标，停控取较长值',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),p=plant(g,5,2,'sun'),b=plant(g,4,2,'pea'),c=plant(g,1,2,'pea')
    const victim=plant(g,2,3,'pea'),protectedOne=plant(g,1,3,'pea')
    protectedOne.stun=g.tick+1000
    const u=play(g,'flyer',lv,5,2,{tx:2,ty:4})
    const cast=lv>=2?25:55
    if(lv===4){assert.equal(alive(g,'flyer').length,2);assert.equal(alive(g,'flyer')[1].eat,b.uid)}
    advance(g,cast-1);assert.equal(p.x,5)
    advance(g);assert.equal(u.hp,0);assert.equal(p.x,2);assert.equal(p.y,4)
    assert.equal(!!b.fling,lv===4);assert(!c.fling)
    if(lv===4)assert.notEqual(b.y,2)
    advance(g,16)
    assert.equal(p.stun-g.tick,160)
    if(lv===4)assert.equal(b.stun-g.tick,160)
    if(lv>=3)assert.equal(victim.stun-g.tick,80)
    else assert(!victim.stun)
    assert(protectedOne.stun>g.tick+500)
    p.cd=g.tick+1;const base=g.p.money;advance(g,100)
    assert.equal(g.p.money,base)
  }
  const h=lane()
  for(let y=0;y<5;y++)for(let x=0;x<6;x++)plant(h,x,y)
  const u=play(h,'flyer',3,4,2);advance(h,25)
  assert(!alive(h,'nut').some(v=>v.uid===u.eat))
})
test('飞刀靶 · 单次伤害跨越所有阈值，致命打击仍反击，三转一刀最多三株，四转邻行',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'bull',lv)
    const grid=[1,2,3].map(y=>[5,4,3,2].map(x=>plant(g,x,y,'nut',1e5)))
    advance(g,30)
    wound(g,u,1e6,'p')
    assert.equal(u.hp,0)
    advance(g,20)
    const total=(lv===1?10:18)*600
    for(let y=0;y<grid.length;y++)for(let x=0;x<grid[y].length;x++){
      const expected=(lv===4||y===1)&&x<(lv>=3?3:1)?total:0
      assert.equal(1e5-grid[y][x].hp,expected)
    }
  }
})
test('大力士 · 首发瞄准稠密格，二转弹两次、四转弹到第一列，后续弹跳不再生成小鬼',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'atlas',lv)
    for(const x of [0,3,4,5])plant(g,x,2,'nut',1e5)
    const adjacent=plant(g,4,1,'nut',1e5)
    advance(g)
    const ball=alive(g,'imp')[0],center=alive(g,'nut').find(v=>v.x===4&&v.y===2)
    assert.equal(ball.jump.tx,4)
    advance(g,ball.jump.end-g.tick)
    assert.equal(1e5-center.hp,1200);assert.equal(1e5-adjacent.hp,420)
    const b=alive(g,'nut').find(v=>v.x===0)
    advance(g,20)
    assert.equal(g.events.filter(e=>e.kind==='smash'&&e.key==='atlas').length,lv===1?1:lv===4?3:2)
    assert.equal(1e5-b.hp,lv===4?1200:0)
    assert.equal(alive(g,'imp').length,1)
    if(lv>=3){
      u.x=5.4
      advance(g,36)
      assert.equal(alive(g,'imp').length,2)
    }
  }
})
test('人间大炮 · 对齐停车与首发时刻，取消随机故障，前后排及边行，已开炮的弹道独立',()=>{
  for(let lv=1;lv<=4;lv++){
    const g=lane(),u=play(g,'punch',lv,6,0)
    for(const y of [0,1,2])for(const x of [1,5])plant(g,x,y,'nut',1e6)
    assert.equal(u.fireAt-g.tick,57)
    advance(g,56);assert.equal(alive(g,'imp').length,0)
    advance(g)
    const batch=alive(g,'imp')
    assert.equal(batch.length,lv===4?4:lv===3?2:1)
    assert(batch.every(v=>[1,5].includes(v.jump.tx)&&v.level===lv&&v.y<2))
    if(lv>=3)assert.deepEqual(batch.slice(0,2).map(v=>v.jump.tx),[5,1])
    assert.equal(u.fireAt-g.tick,lv===4?60:lv>=2?100:300)
    if(lv===1){assert(u.misfire>=4);advance(g,600);assert.equal(u.shots,3);assert(u.embedded)}
    if(lv===2){advance(g,200);assert.equal(u.shots,3);assert(u.embedded)}
    if(lv>=3){
      disarm(g,u);deterministic(g,110)
      assert(!u.embedded);assert.equal(u.shots,1)
      assert(batch.every(v=>!v.jump))
    }
  }
  const g=lane(),u=play(g,'punch',4)
  advance(g,57);assert.equal(alive(g,'imp').length,6);assert.equal(u.shots,1)
})
