import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch,act,advance} from '../shared/match.js'
import {setupField,cooldown} from '../shared/battle.js'
import {TICK_RATE as HZ,CARDS} from '../shared/cards.js'
import {clockPrice,promotionPreview} from '../shared/career-time.js'
import {promotions} from '../shared/chess.js'
import {promotedPrice} from '../shared/promotions.js'
import {pack,unpack,unpackRoom} from '../solo/tape.js'

function game(key,tarot){
  const g=createMatch('career-roundtrip')
  g.phase='battle';g.z.deck.push(key)
  if(tarot)g.z.tarot=tarot
  setupField(g);g.units=[];g.z.money=4000
  g.tick=g.start+300*HZ
  return g
}
test('皇帝越界部署阴霾旗帜，沿用压制编队，复盘保留升变波次',()=>{
  const g=game('hazeFlag','emperor')
  g.z.levels={hazeFlag:4}
  const clone=JSON.parse(JSON.stringify(g))
  const cmd={kind:'play',id:'hazeFlag',x:5,y:2}
  assert.equal(act(g,'z',cmd),'')
  assert.equal(act(clone,'z',unpackRoom(pack(g.tick,cmd),clone)),'')
  const march=g.jobs.filter(a=>a.kind==='march')
  assert.equal(march.length,23)
  assert.ok(march.every(a=>a.order==='LIGHT'&&a.level===4))
  assert.deepEqual(march.filter(a=>a.key==='hazeArmor').map(a=>a.y).sort(),[0,1,2,3,4])
  advance(g,70);advance(clone,70)
  assert.equal(JSON.stringify(clone),JSON.stringify(g))
})
test('惊喜盒的引爆列可在训练和房间往返，兼容早期带空纵坐标的记录',()=>{
  const id='parcel',cmd={kind:'play',id,x:8,y:2,tx:1}
  const g=game(id);g.z.levels={parcel:2}
  const row=pack(g.tick,cmd)
  assert.equal(row.length,6)
  for(const r of [row,[...row,null]]){
    assert.deepEqual(unpack(r),cmd)
    assert.deepEqual(unpackRoom(r,g),cmd)
  }
  assert.equal(unpack([...row,1]),undefined)
  assert.equal(unpack([...row.slice(0,-1),9]),undefined)
  assert.equal(unpack([...row.slice(0,2),'flyer',8,2,3]),undefined)
  assert.equal(act(g,'z',unpack(row)),'')
  assert.equal(g.units[0].center,1)
})
test('中局预估与真实完成帧的折扣、存量和冷却一致，预估过程无副作用',()=>{
  for(const key of ['clockbucket','mainspring','basic','loom']){
    const g=game(key)
    for(const [lv,sec] of [10,20,40,80].entries()){
      const original=structuredClone(g)
      const {before,after}=promotionPreview(g,'z',key)
      assert.deepEqual(g,original)
      assert.equal(before.tick,g.tick+sec*HZ)
      assert.equal(before.tick,after.tick)
      g.z.training={lv,key,until:g.tick+sec*HZ}
      g.tick+=sec*HZ
      promotions(g)
      assert.deepEqual(after.z,g.z)
      assert.equal(promotedPrice(after,'z',key),promotedPrice(g,'z',key))
      assert.equal(cooldown(after,key),cooldown(g,key))
      if(key==='clockbucket'&&!lv)assert.equal(promotedPrice(after,'z',key),clockPrice(CARDS.clockbucket.cost,1,0))
      g.tick+=HZ*43
    }
    assert.equal(promotionPreview(g,'z',key),null)
  }
})
