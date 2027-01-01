import test from 'node:test'
import A from 'node:assert/strict'
import {createMatch,act,advance} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {TICK_RATE as hz} from '../shared/cards.js'
import {iceShell,summoned} from '../shared/field.js'

function scene(id,x=4.4){
  const g=createMatch('mirror/16200000',{tarot:false})
  g.phase='battle';g.start=g.tick=100
  g.p.deck.push('iceberg','pumpkin')
  setupField(g)
  A.deepEqual([g.p.money,g.z.money],[100,100])
  advance(g,20*hz)
  A.equal(act(g,'p',{kind:'play',id:'iceberg',x:4,y:2}),'')
  const p=g.units.at(-1)
  const z=summoned(g,id,x,2)
  return {g,p,z}
}
test('悬停者和免冻步兵走过裸生菜，不会一直啃咬，也不消耗生菜',()=>{
  for(const id of ['rocketimp','rocket','ski','hunter','caveman']){
    const {g,p,z}=scene(id)
    advance(g,8*hz)
    A.ok(z.x<3.72,id)
    A.ok(!z.biting&&!p.lockOn&&!z.stun,id)
    A.equal(p.hp,300,id)
  }
})
test('南瓜照常挡路，破壳后免冻者走过，后来的普僵仍会触发',()=>{
  const {g,p,z}=scene('rocketimp')
  A.equal(act(g,'p',{kind:'play',id:'pumpkin',x:4,y:2}),'')
  advance(g,hz)
  A.ok(p.shell>0&&p.shell<4000)
  A.equal(z.biting,p.uid)
  advance(g,45*hz)
  A.ok(!p.shell&&p.hp>0&&z.x<3.72)
  const u=summoned(g,'basic',4.3,2)
  advance(g,1);A.equal(p.lockOn,u.uid)
  advance(g,hz/2);A.equal(u.stun-g.tick,10*hz)
})
test('猎人仍向生菜投冰，破冰后通过。滑雪仍跳过冰封生菜',()=>{
  const {g,p,z}=scene('hunter',6)
  advance(g,3*hz);A.equal(p.iceShell,3000)
  advance(g,50*hz)
  A.ok(!p.iceShell&&p.hp>0&&z.x<3.72)
  const h=scene('ski')
  A.ok(iceShell(h.g,h.p))
  advance(h.g,1);A.ok(h.z.jump?.ski)
})
test('暂不可冻的普僵不绕行，撑杆仍会起跳',()=>{
  const {g,p,z}=scene('basic')
  z.landingUntil=g.tick+hz
  advance(g,hz-1)
  A.ok(!p.lockOn&&z.biting===p.uid)
  advance(g,2);A.equal(p.lockOn,z.uid)
  const h=scene('pole')
  advance(h.g,1);A.ok(h.z.jump&&!h.p.lockOn)
})