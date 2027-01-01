// Public emergence, route coverage and bounded patience use the real tick loop.
import assert from 'node:assert/strict'
import {act,advance,createMatch} from '../shared/match.js'
import {ROWS,TICK_RATE as HZ} from '../shared/cards.js'
import {setupField} from '../shared/battle.js'
import {decision,player} from '../solo/player.js'
import {perception} from '../solo/perception.js'

for(const id of ['corn','pea','cabbage']){
  let opening
  for(const lane of [null,...Array.from({length:ROWS},(_,i)=>i)]){
    const g=createMatch('response/order',{fixed:true})
    g.phase='battle'
    g.start=g.tick=100
    g.p.deck=['sun',id,'repeat','bloom','gatling','magic','blover']
    g.z.deck=['grave','rocketimp','football','explorer','hazeLine','jack','door']
    setupField(g)
    const b=player('p',3,'demo'),plays=[]
    const play=(s,cmd)=>assert.equal(act(g,s,cmd),'')
    if(lane!==null)play('z',{kind:'play',id:'rocketimp',x:6,y:lane})
    let visible
    for(;g.tick<g.start+30*HZ;advance(g,1)){
      const v=perception(g,'p')
      if(v.units.some(u=>u.key==='rocketimp'))visible??=g.tick-g.start
      const cmd=decision(g,b)
      if(cmd){
        play('p',cmd)
        plays.push([g.tick-g.start,cmd.id,cmd.x,cmd.y])
      }
    }
    opening??=plays[0]
    assert.deepEqual(plays[0],opening)
    assert.equal(plays[0][1],'sun')
    const [time,gun,,y]=plays[1]
    assert.equal(gun,id)
    if(lane===null){
      if(id!=='cabbage')assert(time<=3*HZ)
      continue
    }
    assert(time>=visible)
    assert.equal(y,lane)
    assert.equal(g.carts[lane],1)
  }
}
console.log('plant public opening OK')
