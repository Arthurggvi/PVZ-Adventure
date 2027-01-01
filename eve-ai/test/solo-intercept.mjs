import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch,act,advance} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {TICK_RATE as H} from '../shared/cards.js'
import {drop} from '../shared/drops.js'
import {inspect} from '../solo/board.js'
import {player,decision} from '../solo/player.js'
import {coverCost} from '../solo/intent.js'
import {forecast} from '../solo/finance.js'
import {approach,fits,mineLimit} from '../solo/intercept.js'

const y=2
function setup(enemy,deck,wait=0,cart=0){
  const g=createMatch('test',{fixed:true})
  g.start=g.tick=100
  g.phase='battle';setupField(g);g.units=[];g.carts[y]=cart
  Object.assign(g.p,{money:300,deck:['sun',...deck],cd:{}})
  Object.assign(g.z,{money:600,deck:['grave',enemy],cd:{}})
  const place=(id,x,side='p')=>{
    assert.equal(act(g,side,{kind:'play',id,x,y}),'')
    return g.units.at(-1)
  }
  const v=place(enemy,6,'z')
  advance(g,wait*H)
  const ai={...player('p',3,'demo'),at:0,turn:'battle'}
  const choice=()=>decision(g,ai)
  const reserve=()=>coverCost(g,'p',inspect(g),forecast(g,'z',6),6)
  const lane=()=>inspect(g).rows[y]
  return {g,v,place,choice,reserve,lane}
}
const hand=['mine','iceberg','pepper','nut','pea','squash','snow']

for(const [key,time] of [['ski',0],['ski',6],['hazeFlame',0],['hazeFlame',6],['hazeLine',12]]){
  test(key+' at '+time+'s: the first defence can clear the lane on its own',()=>{
    const {g,v,choice,reserve}=setup(key,hand,time)
    const before=structuredClone(g)
    const pick=reserve()
    assert.ok(pick.amount>0)
    const c=choice()
    assert.deepEqual(g,before)
    assert.equal(c?.kind,'play')
    assert.equal(c.y,y)
    assert.equal(act(g,'p',c),'')
    advance(g,22*H)
    assert.ok(v.hp<=0||!g.units.includes(v),JSON.stringify(c))
    assert.ok(!g.winner)
  })
}
test('the last mine window closes, but an already armed promotion reopens it',()=>{
  const {g,v,choice,lane,reserve}=setup('ski',['mine'],4)
  assert.equal(mineLimit(g,lane()),-1)
  assert.equal(reserve(),null)
  g.p.levels.mine=2
  assert.equal(reserve().counter,'mine')
  const c=choice()
  assert.equal(c?.id,'mine')
  assert.equal(act(g,'p',c),'')
  advance(g,6*H)
  assert.ok(v.hp<=0)
})
test('a frozen victim needs supporting fire and the correct susceptibility',()=>{
  for(const k of ['ski','hazeLine']){
    const {g,v,place,lane}=setup(k,['iceberg','repeat'],10)
    const check=()=>{const r=lane();return fits(g,r,approach(g,r),'iceberg',0)}
    assert.equal(check(),false)
    place('repeat',0)
    assert.equal(check(),k==='hazeLine')
    if(k==='hazeLine'){
      v.level=4;v.hardLeft=0;v.guardUntilCC=g.tick+H
      assert.equal(check(),false)
    }
  }
})
test('an active kill shield outlasts an immediate pepper but not a correctly timed mine',()=>{
  const {g,v,lane}=setup('ski',['pepper','mine'])
  v.chariotUntil=g.tick+1.5*H
  const r=lane(),m=approach(g,r)
  assert.equal(fits(g,r,m,'pepper',0),false)
  assert.equal(fits(g,r,m,'pepper',1.5),true)
  assert.equal(fits(g,r,m,'mine',0),true)
})
test('a ready mower does not save a valuable shooter from a piercing burst',()=>{
  const {g,v,place,choice}=setup('hazeFlame',['iceberg','repeat','squash','bite'],4,1)
  const shooter=place('repeat',1)
  const cmd=choice()
  assert.equal(cmd.y,y)
  assert.equal(act(g,'p',cmd),'')
  advance(g,10*H)
  assert.ok(v.hp<=0&&shooter.hp>0)
  assert.equal(g.carts[y],1)
})
for(const enemy of ['ski','hazeFlame']){
  test(enemy+': hold a short visible payout for a reachable clear',()=>{
    const {g,choice}=setup(enemy,['iceberg','pea','bite','squash','snow','pepper'],2)
    g.p.money=75
    drop(g,'p',50,120,240)
    const cmd=choice()
    assert.ok(!cmd||cmd.id==='iceberg',JSON.stringify(cmd))
    if(cmd)assert.equal(act(g,'p',cmd),'')
    advance(g,H)
    assert.equal(g.p.money,125)
    const answer=choice()
    assert.ok(['squash','bite','pepper'].includes(answer?.id),JSON.stringify(answer))
    assert.equal(act(g,'p',answer),'')
  })
}
