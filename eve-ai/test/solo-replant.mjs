import assert from 'node:assert/strict'
import {createMatch,act,advance} from '../shared/match.js'
import {FRONT,SUDDEN,TICK_RATE as H} from '../shared/cards.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {decision,player} from '../solo/player.js'
import {inspect} from '../solo/board.js'
import {perception} from '../solo/perception.js'
import {rearrange} from '../solo/replant.js'

function position(){
 const g=createMatch('blocked/winning/file',{fixed:true})
 g.phase='battle'
 g.start=g.tick=100
 g.p.deck=['sun','corn','iceberg','snap','nut','blover','sunshroom']
 g.z.deck=['grave','football','frostimp','rocketimp','bobsled','icecar','explorer']
 setupField(g)
 g.units.length=0
 g.tick+=SUDDEN+H
 g.sudden=true
 g.p.stat.broken=2
 g.targets=[0,0,160,200,40]
 g.p.money=570
 g.p.levels.corn=4
 for(let x=0;x<FRONT;x++)summoned(g,x<4?'sun':x===4?'iceberg':'nut',x,3)
 g.p.ability=g.tick+120
 const b=player('p',3,'open')
 return {b,g}
}
function ask(g,b,list=[]){
 const v=perception(g,'p')
 const before=structuredClone(g),a=rearrange(v,b,inspect(v),list)
 assert.deepEqual(g,before)
 return a
}
{
 const {b,g}=position()
 b.turn='battle'
 const x=decision(g,b)
 assert.deepEqual(x,{kind:'dig',x:0,y:3})
 assert.equal(act(g,'p',x),'')
 const t=g.tick,cash=g.p.money
 let cmd
 do{
   advance(g)
   cmd=decision(g,b)
   assert(g.tick-t<=H)
 }while(!cmd)
 assert.deepEqual(cmd,{kind:'play',id:'corn',x:0,y:3})
 assert.equal(g.p.money>=cash,true)
 const before=g.p.money
 assert.equal(act(g,'p',cmd),'')
 assert.equal(before-g.p.money,50)
 assert(!b.replant)
}
for(const change of [
 g=>g.p.money=100,
 g=>g.p.cd.corn=g.tick+5,
 g=>g.targets[3]=0,
 g=>g.units[0].hp=0,
 g=>g.units.forEach(u=>u.shell=200),
 g=>g.units.forEach(u=>u.iceShell=300),
 g=>{for(let x=2;x<=3;x++)g.units[x].key='nut'},
 g=>{g.sudden=false;summoned(g,'grave',8,3)},
 g=>{g.sudden=false;summoned(g,'football',5,3)},
 g=>{g.sudden=false;g.p.stat.broken=0},
 g=>{g.p.deck[1]='scaredy'}
]){
 const {b,g}=position()
 change(g)
 assert.equal(ask(g,b),undefined,change.toString())
}
{
 const {b,g}=position()
 assert.equal(ask(g,b,[{cmd:{kind:'skill'}}]),undefined)
 const c=ask(g,b)
 assert.equal(act(g,'p',c),'')
 advance(g)
 summoned(g,'nut',c.x,c.y)
 assert.equal(ask(g,b),undefined)
 assert(!b.replant)
}
{
 const {b,g}=position()
 g.units[0].key='puff'
 g.units[0].asleep=true
 summoned(g,'grave',8,3)
 summoned(g,'football',7,3)
 assert.deepEqual(ask(g,b),{kind:'dig',x:0,y:3})
}
console.log('PASS shovel, paid replacement, deadline and blocked-square guards')
