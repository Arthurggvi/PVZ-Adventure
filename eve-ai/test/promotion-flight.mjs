// One controlled volley per promotion family, with the real release frames,
// projectile collisions, damage hooks and a JSON round trip in flight.
import assert from 'node:assert/strict'
import {CARDS} from '../shared/cards.js'
import {act,advance,createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned,vanish} from '../shared/field.js'
import {fire,lob,projectileTurn} from '../shared/plant-flight.js'
import {matrix} from '../shared/promotion-flight.js'

function field(key,level=4){
  const g=createMatch('trajectory-'+key,{fixed:true})
  g.p.deck.push(key)
  g.p.levels[key]=level
  setupField(g)
  g.phase='battle'
  g.units.length=0
  g.p.money=1000
  g.p.cd[key]=0
  return g
}
function install(g,key){
  if(CARDS[key].requires)summoned(g,CARDS[key].requires,2,2)
  assert.equal(act(g,'p',{kind:'play',id:key,x:2,y:2}),'',key)
  const u=g.units.find(v=>v.hp>0&&v.key===key)
  assert.equal(u.level,4,key)
  return u
}
function dummy(g,x,y=2){
  const target=summoned(g,'basic',x,y)
  target.hp=target.bodyMax=target.maxHp=50000
  target.hold=1e6
  return target
}
const serialized=g=>JSON.stringify(g,(field,value)=>{
  if(typeof value==='number')assert.ok(Number.isFinite(value),field)
  return value
})
const keys='pea snow repeat three puff fume scaredy cactus star cabbage corn melon boom electric dandelion citron magic pomegranate pepperpult sap apple split seeker'.split(' ')
for(const key of keys){
  const g=field(key)
  install(g,key)
  dummy(g,3.75);dummy(g,4.5,1);dummy(g,4.5,3)
  const initial=key==='citron'?170:24
  advance(g,initial)
  const h=JSON.parse(serialized(g))
  advance(g,64);advance(h,64)
  assert.deepEqual(JSON.parse(serialized(g)),JSON.parse(serialized(h)),key+' replay')
  if(key==='sap')assert.ok(g.zones.filter(a=>a.kind==='sap'&&a.owner?.level===4).length>=3)
  else assert.ok(g.p.stat.damage>0,key+' must hit')
}
{
  const g=field('electric')
  const u=install(g,'electric')
  const z=dummy(g,4.5)
  fire(g,u);fire(g,u);fire(g,u)
  assert.ok(Math.abs(g.shots[0].dx-180*.8/(80*20))<1e-9)
  for(let i=0;i<3;i++)g.shots[i].x=3+2*i
  const before=z.hp
  matrix(g)
  assert.equal(before-z.hp,5,'one owner, overlapping beams')
}
{
  // A charged plasma shot only keeps the unspent part of its 800 damage.
  const g=field('citron',1)
  const u=summoned(g,'citron',1,2,0,1)
  const first=summoned(g,'basic',2,2)
  const second=dummy(g,4)
  fire(g,u)
  const pool=first.hp+second.hp
  for(let i=0;i<40&&g.shots.length;i++){g.tick++;projectileTurn(g)}
  assert.equal(first.hp,0)
  assert.equal(pool-first.hp-second.hp,800)
}
{
  const g=field('seeker')
  install(g,'seeker')
  dummy(g,7)
  advance(g,18)
  // plant_053_heath_seeker.gd _release_time: the last three slots pass
  // 0.90 s after distributing 26 darts over the three original markers.
  assert.equal(g.shots.length,23)
  advance(g,1)
  assert.equal(g.shots.length,26)
}
{
  const g=field('pea')
  const u=install(g,'pea')
  u.cd=0;u.prime=false
  advance(g)
  u.disarmUntil=g.tick+20
  advance(g,15)
  assert.equal(g.shots.length,0,'disarm cancels a pending release')
}
{
  const g=field('three')
  install(g,'three')
  const z=dummy(g,4,1)
  const grave=summoned(g,'grave',7,2)
  const hp=grave.hp,targets=g.targets.slice()
  advance(g,40)
  assert.ok(z.hp<50000)
  assert.equal(grave.hp,hp,'laser cannot bypass the troop on an adjacent lane')
  assert.deepEqual(g.targets,targets)
}
{
  const g=field('pea')
  install(g,'pea')
  const grave=summoned(g,'grave',5,2)
  const z=dummy(g,6)
  const hp=grave.hp
  advance(g,65)
  assert.ok(z.hp<50000)
  assert.equal(grave.hp,hp,'promoted penetrating peashooter must also lock the troop')
}
{
  const g=field('nut')
  const p=summoned(g,'nut',3,2),ally=summoned(g,'nut',3,3)
  const z=summoned(g,'catapult',7,2,0,3)
  lob(g,'z','ball',z.x,z.y,p,75,12,z.y,undefined,z.uid)
  vanish(g,z)
  const hp=ally.hp
  for(let i=0;i<12;i++){g.tick++;projectileTurn(g)}
  assert.equal(hp-ally.hp,1800,'basket splash retains upgrade even after shooter removal')
}
console.log('promotion-flight passed')
