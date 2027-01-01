// Targeted Adventure 1.3 mechanics and attribution checks. No balance simulation.
import assert from 'node:assert/strict'
import test from 'node:test'
import {readyTouchPlants} from '../shared/touch-ready.js'
import { CARDS,PICKS,TICK_RATE as Hz } from '../shared/cards.js'
import { units,seconds,scales } from '../shared/promotion-book.js'
import { promotedPrice,promotedCooldown,bodyMax } from '../shared/promotions.js'
import { act,advance,createMatch } from '../shared/match.js'
import { setupField } from '../shared/battle.js'
import { summoned,wound,disarm,freeze,plantAt,byId } from '../shared/field.js'
import { disarmActions } from '../shared/promotion-control.js'
import { harvest } from '../shared/drops.js'
import { afterPlant,produce,mature } from '../shared/plant-placement.js'
import { initZombie } from '../shared/zombie-placement.js'
import { biteAmount,tierSpeed } from '../shared/promotion-zombie.js'
import { push } from '../shared/zombie-skills.js'
import { attackRate,burn,chill,ignitePoints } from '../shared/promotion-status.js'
import { discharge } from '../shared/plant-effects.js'
function board(){
  const g=createMatch('promotion-rules',{fixed:true})
  for(const side of ['p','z'])g[side].deck.push(...PICKS[side])
  setupField(g);g.phase='battle';g.p.cd={};g.z.cd={}
  g.p.money=g.z.money=5000
  g.units.length=0
  return g
}
function spawn(g,key,level=0,x=3,y=2){return summoned(g,key,x,y,0,level)}
function play(g,key,level=0,x=3,y=2){
  const side=CARDS[key].side
  g[side].levels[key]=level
  assert.equal(act(g,side,{kind:'play',id:key,x,y}),'',key)
  return g.units.findLast(v=>v.key===key)
}
test('Adventure cards use the approved rank book and only supported routes promote',()=>{
  assert.deepEqual(seconds,[10,20,40,80])
  assert.equal(Object.keys(units).length,117+readyTouchPlants.length)
  for(const key of readyTouchPlants)assert.equal(units[key].mode,'career',key)
  assert.equal(Object.values(units).filter(v=>v.career).length,52)
  assert(Object.values(units).every(u=>u.steps.length===4&&u.steps.every(s=>s.special)))
  for(const k of Object.keys(CARDS))if(CARDS[k].boss)assert(!units[k])
  assert.equal(Object.values(units).filter(v=>v.mode==='special').length,20)
  assert.equal(Object.values(units).filter(v=>v.mode==='book').length,47)
  for(const [key,q] of Object.entries(units)){
    assert.equal(q.cost,CARDS[key].cost)
    assert.equal(q.cd,CARDS[key].cd)
    const g=board()
    for(let n=1;n<=4;n++){
      const u=spawn(g,key,n)
      assert.equal(u.level,q.steps.length?n:undefined,key)
      if(!q.steps.length)continue
      const step=q.steps[n-1]
      if(q.z&&key!=='statue'){
        const s=step.stats
        const armor=key==='frostimp'?s.body:s.gear&&u.helmet?s.gear[u.helmet-1]:s.hits||s.armor
        assert.equal(u.hp,s.body+armor,key)
        assert.equal(u.deathHP,s.death,key)
        if(!step.special)assert.equal(step.desc,'无等阶技能')
      }
      assert.ok(Number.isFinite(u.hp)&&u.hp>0,key)
    }
  }
})
test('new placements snapshot rank. Sunflower and grave share price, harvest and aura',()=>{
  for(const [side,k] of [['p','sun'],['z','grave']]){
    const g=board(),x=side==='p'?2:7,old=spawn(g,k,0,x,0)
    const farm=play(g,k,4,x,2)
    assert.equal(old.hp,CARDS[k].hp)
    assert.equal(farm.hp,CARDS[k].hp*1.5)
    assert.equal(promotedPrice(g,side,k),25)
    for(let i=0;i<9;i++){
      farm.cd=g.tick;harvest(g,farm)
      assert.equal(g.drops.at(-1).amount,50+Math.min(100,15*i))
    }
    const friend=spawn(g,side==='p'?'pea':'basic',0,x+1)
    const enemy=spawn(g,side==='p'?'basic':'pea',0,x+2)
    assert.equal(wound(g,friend,40,enemy.side,'direct',enemy),20)
    assert.equal(wound(g,enemy,40,side,'direct',friend),80)
  }
})
test('max bucket deflects only while the bucket is worn, protects once per hit',()=>{
  const g=board(),v=spawn(g,'basic',0,4),tank=spawn(g,'bucket',4)
  const hp=tank.hp
  wound(g,v,100,'p')
  assert.equal(v.hp,270);assert.equal(tank.hp,hp-50)
  disarm(g,tank)
  assert.equal(v.guardHp,200);assert.equal(tank.guardHp,200)
  wound(g,v,100,'p')
  assert.equal(v.guardHp,135);assert.equal(tank.guardHp,200)
  assert.equal(tank.hp,2700)
  const second=spawn(g,'bucket',4,4)
  wound(g,v,100,'p')
  assert.ok(second.hp<second.maxHp)
})
test('screen resistance does not protect the body on real or penetrating hits',()=>{
  const g=board(),u=spawn(g,'door',4),gear=u.armor
  wound(g,u,100,'p','under')
  assert.equal(u.armor,gear);assert.equal(u.hp-u.armor,u.bodyMax-100)
  wound(g,u,100,'p','pierce')
  assert.equal(u.armor,gear-20);assert.equal(u.hp-u.armor,u.bodyMax-200)
  wound(g,u,100,'p')
  assert.equal(u.armor,gear-40);assert.equal(u.hp-u.armor,u.bodyMax-200)
})
test('survivability and control follow native multipliers, generic units have no borrowed traits',()=>{
  const g=board(),u=spawn(g,'basic',4),v=spawn(g,'nut')
  assert.equal(biteAmount(g,u,v,100),500)
  freeze(g,u,40);assert.equal(u.stun-g.tick,32)
  advance(g,33)
  assert.equal(push(g,u,3,4),true)
  assert.equal(u.shift.tx-u.shift.ax,1.25)
  const clock=spawn(g,'clockbucket',4,7)
  assert.equal(wound(g,clock,100,'p'),30)
  disarm(g,clock)
  assert.equal(clock.guardHp,undefined)
  const worker=spawn(g,'loom',4)
  assert.equal(push(g,worker,1,5),false)
})
test('gear effects fire at drop, scaling honors fixed shells and summoned children',()=>{
  const g=board(),cone=spawn(g,'cone',4),friend=spawn(g,'basic',0,4)
  disarm(g,cone);assert.equal(tierSpeed(g,friend),2)
  const paper=spawn(g,'paper',4,7)
  disarm(g,paper)
  assert.equal(paper.guardHp,500);assert.equal(wound(g,paper,900,'p'),0)
  assert.equal(biteAmount(g,paper,friend,100),5000)
  const s=spawn(g,'statue',4,7)
  assert.equal(s.hp,6000)
  wound(g,s,4000,'p')
  assert.ok(g.units.some(v=>v.key==='basic'&&v.level===4&&v.hp===2700))
  const lead=spawn(g,'caveman',3,8)
  initZombie(g,lead,8,2)
  const cargo=g.units.filter(v=>v.stone===lead.uid)
  assert.equal(cargo.length,3)
  assert.ok(cargo.every(v=>v.armor===3000&&bodyMax(v)===1350))
  const imp=spawn(g,'frostimp',3)
  assert.equal(imp.hp,370*scales[3].hp*2)
  assert.equal(imp.armor,370*scales[3].hp)
})
test('special zombie abilities trigger without recursion',()=>{
  const g=board(),bomb=spawn(g,'imp',4),victim=spawn(g,'nut')
  wound(g,bomb,100000,'p')
  assert.equal(victim.hp,CARDS.nut.hp-1800)
  const children=g.units.filter(v=>v.key==='imp'&&v.hp>0)
  assert.equal(children.length,2)
  assert.ok(children.every(v=>v.level===3))
  const ball=spawn(g,'balloon',4,6)
  for(let i=0;i<4;i++)wound(g,ball,9999,'p')
  assert.equal(ball.armor,1);assert.ok(ball.air)
  wound(g,ball,9999,'p')
  assert.equal(ball.air,false)
  advance(g,33)
  assert.equal(ball.hp,0)
})
test('plant route activation and daytime mushrooms do not rely on deck state later',()=>{
  for(const key of ['puff','fume','sunshroom','magnet','scaredy','hypno','doom']){
    const g=board(),u=play(g,key,1)
    assert.equal(u.asleep,false,key)
  }
  const g=board(),u=play(g,'freeze',4)
  assert.equal(u.asleep,true)
  play(g,'coffee',2)
  advance(g,55)
  assert.equal(u.asleep,false)
  g.p.levels.mine=1
  assert.equal(promotedPrice(g,'p','mine'),Math.max(0,CARDS.mine.cost-25))
  assert.equal(promotedCooldown(g,'mine'),Math.ceil(CARDS.mine.cd*Hz*.75))
  g.p.levels.split=4
  assert.equal(promotedPrice(g,'p','split'),CARDS.split.cost+100)
  const repeat=spawn(g,'repeat',4)
  assert.equal(attackRate(g,repeat),1.2)
})
test('potato wakes immediately and kills on contact. Delayed cherry keeps credit',()=>{
  const g=board(),u=play(g,'mine',4)
  assert.equal(u.armed,true)
  const imp=spawn(g,'imp'),other=spawn(g,'basic',0,4,3)
  advance(g,1)
  assert.equal(imp.hp,0);assert.equal(other.hp,0)
  assert.equal(g.drops.filter(d=>d.amount===50).length,2)
  const bomb=play(g,'cherry',4)
  spawn(g,'basic')
  const cd=g.p.cd.cherry
  advance(g,Hz)
  assert.equal(bomb.hp,0);assert.equal(g.p.cd.cherry,cd-Hz)
  const next=spawn(g,'basic')
  advance(g,11)
  assert.equal(next.hp,0)
  assert.equal(promotedPrice(g,'p','cherry'),CARDS.cherry.cost-50)
})
test('resilience, bulk, negative immunity and shield break effects combine',()=>{
  const g=board(),front=play(g,'tall',4),back=spawn(g,'pea',0,2)
  assert.equal(front.hp,3*CARDS.tall.hp)
  wound(g,back,99999,'z','crush')
  assert.equal(front.hp,.9*front.maxHp);assert.equal(back.hp,CARDS.pea.hp)
  const pea=spawn(g,'pea',0,1,4)
  play(g,'pumpkin',4,1,4)
  const enemy=spawn(g,'basic',0,2,4)
  assert.equal(pea.shell,CARDS.pumpkin.hp*2)
  wound(g,pea,pea.shell/2,'z')
  assert.equal(pea.hp,CARDS.pea.hp);assert.equal(pea.shell,0)
  assert.equal(enemy.stun,7*Hz)
})
test('native damage-over-time and delayed detonation survive a JSON boundary',()=>{
  const g=board(),p=spawn(g,'pepperpult',4),v=spawn(g,'basic',4,7)
  burn(g,v,p,2)
  ignitePoints(g,v,p,10)
  chill(g,v,p,10)
  const clone=JSON.parse(JSON.stringify(g))
  advance(g,11);advance(clone,11)
  assert.equal(v.hp,byId(clone,v.uid).hp)
  assert.equal(v.hp,v.maxHp-20-180-40)
})
test('promoted reeds hitting active zombies preserve the structure lock',()=>{
  const g=board(),p=spawn(g,'reed',4),grave=spawn(g,'grave',0,6)
  spawn(g,'bucket',0,6.5);spawn(g,'bucket',0,7,3)
  const targets=[...g.targets]
  discharge(g,p)
  advance(g,10)
  assert.equal(grave.hp,CARDS.grave.hp)
  assert.deepEqual(g.targets,targets)
})
test('mirror copies cannot reproduce, farm, call reinforcements or pay a death bounty',()=>{
  for(const key of ['dancer','neondancer','fusion','caveman','restorer','statue','imp','punch','bobsled','flag','giant','atlas','mushroom','balloon']){
    const g=board()
    g.p.tarot='chariot';g.z.tarot='death'
    const u=summoned(g,key,6,2,0,4,true)
    initZombie(g,u,6,2)
    assert.equal(g.jobs.length,0,key)
    if(key==='dancer'||key==='neondancer'||key==='punch'){
      u.call=1;u.fireAt=1
      advance(g,4)
    }
    if(key==='fusion')wound(g,u,750,'p')
    wound(g,u,100000,'p','direct',{uid:1000,key:'pea'})
    assert.equal(g.units.length,1,key)
    assert.equal(g.p.stat.kills,0,key)
    assert.equal(g.p.stat.earned+g.z.stat.earned,0,key)
    assert.equal(g.jobs.length,0,key)
  }
  for(const key of ['sun','grave','sunshroom','twin','bloom','puff','nut']){
    const g=board(),u=summoned(g,key,3,2,0,4,true)
    afterPlant(g,u)
    u.cd=0
    if(CARDS[key].economy)harvest(g,u)
    else produce(g,u)
    mature(g,u)
    wound(g,u,100000,'z')
    assert.equal(g.units.length,1,key)
    assert.equal(g.jobs.length,0,key)
    assert.equal(g.drops.length,0,key)
  }
})
test('knight disarm interrupts a windup without deleting launched shots or resource timers',()=>{
  const g=board(),u=spawn(g,'giant',2,4)
  u.hold=100;u.action='smash'
  g.jobs.push({uid:u.uid,zombie:true,kind:'smash',t:35},{uid:u.uid,kind:'impLand',t:10})
  disarmActions(g,u,40)
  assert.equal(g.jobs.length,1)
  assert.equal(g.jobs[0].kind,'impLand')
  assert.equal(u.hold,0)
  const before=u.x
  advance(g,1)
  assert.ok(u.x<before)
})
