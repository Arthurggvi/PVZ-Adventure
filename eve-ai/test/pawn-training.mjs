import assert from 'node:assert/strict'
import {test} from 'node:test'
import {createMatch,act} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {TICK_RATE as HZ} from '../shared/cards.js'
import {useStar,starsFor,available,promotions} from '../shared/chess.js'
const board=(face=[1,2,5])=>{
  const g=createMatch('new-rules',{fixed:true})
  g.p.deck=['sun','nut','pea','repeat','coffee','guardnut','puff']
  g.z.deck=['grave','basic','cone','bucket','imp','paper','flag']
  setupField(g);g.phase='battle';g.units=[];g.p.cd={};g.z.cd={}
  g.p.money=g.z.money=3500
  g.tick=g.star.next;useStar(g);g.star.face=face
  return g
}
const skill=(g,k,options={},s='p')=>act(g,s,{kind:'skill',wave:starsFor(g,s).wave,sign:k,...options})

test('兵 · 双方连续四轮，第四次升变跨轮保持锁定，4 分 35 秒同时生效',()=>{
  const g=board()
  const pair=[['p','pea'],['z','bucket']]
  for(const [i,due] of [70,125,190,275].entries()){
    if(i){g.tick=g.star.next;useStar(g)}
    assert.equal(g.tick-g.start,(60+45*i)*HZ)
    g.star.face=[1,2,5]
    for(const [side,key] of pair){
      assert.equal(skill(g,5,{key},side),'')
      assert.equal(g[side].training.until-g.start,due*HZ)
    }
    if(i===3){
      g.tick=g.star.next;useStar(g);g.star.face=[1,2,5]
      for(const [side,key] of pair){
        assert(!available(g,side,5))
        assert(skill(g,5,{key},side))
        assert.equal(g[side].training.until-g.start,due*HZ)
      }
    }
    g.tick=g.start+due*HZ-1;promotions(g)
    for(const [side,key] of pair)assert.equal(g[side].levels?.[key]||0,i)
    g.tick++;promotions(g)
    for(const [side,key] of pair){
      assert.equal(g[side].levels[key],i+1)
      assert(!g[side].training)
    }
  }
  assert.equal(skill(g,5,{key:'nut'},'p'),'')
  assert.equal(skill(g,5,{key:'basic'},'z'),'')
})
