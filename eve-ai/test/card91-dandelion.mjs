// 平地普通蒲公英。受击体固定不动，只推进发射当帧和后续弹道。
// 1.3 普通种子矩形 27×40，偏心 (1.5,30)，普通地面胶囊宽 40，格宽 80。
import test from 'node:test'
import A from 'node:assert/strict'
import {createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {fire,projectileTurn} from '../shared/plant-flight.js'

function scene(lane,x,neighbors=[]){
  const g=createMatch('mirror/16200000',{tarot:false})
  g.phase='battle'
  g.start=g.tick=100
  setupField(g)
  A.deepEqual([g.p.money,g.z.money],[100,100])
  const p=summoned(g,'dandelion',1,2)
  const troops=[summoned(g,'football',x,lane),...neighbors.map(([tx,y])=>summoned(g,'basic',tx,y))]
  const hp=troops.map(v=>v.hp)
  fire(g,p,0,lane)
  const origin=g.shots[0].x
  let frames=0
  while(g.shots.length&&frames<240){
    projectileTurn(g)
    g.tick++
    frames++
  }
  const impact=g.events.find(v=>v.kind==='splat'&&v.uid===troops[0].uid)
  return {impact,origin,frames,damage:troops.map((v,i)=>hp[i]-v.hp)}
}

test('普通种子升向相邻行能接触距离 0.45 格的目标，溅射限定在选中的行',()=>{
  for(const [y,n,x] of [[1,6,1.6004],[3,7,1.6497]]){
    const a=scene(y,1.45,[[2.35,y],[1.7,2]])
    A.ok(a.impact)
    A.equal(a.frames,n)
    A.ok(Math.abs(a.impact.x-x)<1e-4)
    A.deepEqual(a.damage,[60,60,0])
  }
})
test('相距 0.25 格时相邻行仍擦过，同行能直接接触',()=>{
  for(const y of [1,3])A.deepEqual(scene(y,1.25).damage,[0])
  const a=scene(2,1.25)
  A.deepEqual(a.damage,[60])
  A.equal(a.frames,1)
  A.equal(a.origin,1.25)
})
test('爆心位于触点脚线，同一格内的受击体跨界才命中，不能吸到目标脚下',()=>{
  const a=scene(2,4.65,[[4.70,2],[4.8,2],[5.19,2]])
  A.ok(a.impact)
  A.ok(Math.abs(a.impact.x-(4.65-(1.5+27/2+20)/80))<1e-8)
  A.equal(Math.round(a.impact.x),4)
  A.deepEqual(a.damage,[60,60,0,0])
})
test('触点过界后，脚下格内的同行目标被炸，邻行目标不受伤',()=>{
  const a=scene(2,4.95,[[5.19,2],[5.19,3]])
  A.ok(a.impact)
  A.equal(Math.round(a.impact.x),5)
  A.deepEqual(a.damage,[60,60,0])
})