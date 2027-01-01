import assert from 'node:assert/strict'
import {createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {GOAL,TICK_RATE as H,BASE} from '../shared/cards.js'
import {inspect} from '../solo/board.js'
import {lastTarget} from '../solo/last-target.js'

function demo(row,change=()=>{}){
 const g=createMatch('target-window-'+row,{fixed:true})
 g.start=100;g.tick=100;g.phase='battle'
 setupField(g)
 g.units=[]
 g.tick+=127*H
 g.p.money=142
 g.z.money=76
 g.p.deck=['sun','repeat']
 g.z.deck=['grave']
 g.p.cd={sun:g.tick+65,repeat:g.tick+4}
 g.p.tarot=g.z.tarot='sun'
 g.p.discounts={sun:4,repeat:16}
 g.z.discounts={grave:12}
 g.p.stat.broken=GOAL-1
 g.targets.fill(200)
 g.targets[row]=80
 g.targets[(row+1)%5]=0
 g.targets[(row+2)%5]=0
 change(g)
 const all=g.targets.map((_,y)=>({cmd:{kind:'play',id:BASE.z,x:8,y},score:0}))
 const copy=structuredClone(g)
 lastTarget(g,inspect(g),all)
 assert.deepEqual(g,copy)
 assert(all.every(x=>Number.isFinite(x.score)))
 return all.map(x=>x.score)
}
for(let r=0;r<5;r++){
 const alert=demo(r)
 assert(alert[r]>0)
 assert(alert[r]>Math.max(...alert.filter((v,i)=>i!==r)))
 for(const block of [g=>g.p.cd.repeat=g.tick+H*11,g=>g.z.cd.grave=g.tick+1,g=>g.p.stat.broken--,
   g=>{g.p.deck=['sun','gatling'];g.p.cd.gatling=g.tick}])
   assert.equal(demo(r,block)[r],0)
}
console.log('PASS all five files, reload, ready, upgrade prerequisites and no observation mutations')
