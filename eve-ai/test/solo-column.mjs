// Overtime. Four artillery crews in each file with no runner ever sent.
// Keep the original collision cover, but don't count gunners as mower bait.
import assert from 'node:assert/strict'
import {createMatch,act} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {front,price} from '../shared/tarot.js'
import {ROWS,TICK_RATE as H,SUDDEN,FRONT} from '../shared/cards.js'
import {planFor} from '../shared/waves.js'
import {summoned,roomLeft} from '../shared/field.js'
import {initZombie} from '../shared/zombie-placement.js'
import {player,decision} from '../solo/player.js'
import {inspect} from '../solo/board.js'
import {frontCount} from '../solo/zombies.js'
import {siege,funded,fullFront} from '../solo/siege.js'
function field(){
  const g=createMatch('siege',{fixed:true})
  g.z.deck=['grave','paper','frostimp','football','rocketimp','explorer','hazeRadio']
  g.z.tarot=g.p.tarot='death'
  g.phase='battle';g.start=g.tick=100
  setupField(g)
  g.tick+=SUDDEN+600*H;g.sudden=true;g.overtime=8
  g.z.money=3150;g.p.money=25
  g.units=[]
  g.z.ability=g.p.ability=g.tick+12*H
  for(let y=0;y<ROWS;y++){
    for(const x of [0,1,2,3,4])summoned(g,x===4?'nut':x%2?'corn':'cabbage',x,y)
    for(let i=0;i<4;i++){
      const u=summoned(g,'hazeRadio',8,y)
      initZombie(g,u,8,y,{})
      u.born=g.tick-H
      u.haze.mode=i<2?'call':'walk'
    }
  }
  return g
}
const bot=()=>({...player('z',3,'push'),at:0,turn:'battle'})
{
 const g=field()
 const {rows}=inspect(g)
 for(const r of rows){
   assert.equal(r.mobs.length,4)
   assert.equal(frontCount(g,r),0)
   assert(r.cover>=4000)
 }
 const f=rows[1]
 const moved=summoned(g,'football',FRONT,1)
 initZombie(g,moved,FRONT,1,{})
 moved.born=g.tick-1
 assert.equal(frontCount(g,inspect(g).rows[1]),1)
 f.p.forEach(u=>u.hp=0)
 f.mobs.forEach(u=>u.haze.mode='walk')
 assert.equal(frontCount(g,f),4)
 assert.equal(frontCount(g,rows[0]),0)
}
{
 const g=field()
 assert(funded(g))
 g.sudden=false
 assert(!funded(g))
 g.sudden=true;g.z.money=149
 assert(!funded(g))
 g.z.money=3150
 const agents=bot()
 const cmd=decision(g,agents)
 assert.equal(cmd.kind,'play')
 assert(!['grave','hazeRadio'].includes(cmd.id))
 assert.equal(cmd.x,front(g,'z',cmd.y,cmd.id))
 const paid=price(g,'z',cmd.id)
 assert.equal(act(g,'z',cmd),'')
 assert.equal(g.z.money,3150-paid)
}
{
 const g=field()
 const b=bot()
 for(const k of g.z.deck)if(!['grave','hazeRadio'].includes(k))g.z.cd[k]=g.tick+1
 const list=[]
 siege(g,inspect(g),b,list)
 assert.equal(list.length,0)
 g.z.cd.football=g.tick
 g.carts[4]=0
 b.front=null
 siege(g,inspect(g),b,list)
 assert.equal(list.length,1)
 assert.equal(list[0].cmd.id,'football')
 assert.equal(list[0].cmd.y,4)
 const wrong=[]
 siege(g,inspect(g),{...b,level:2},wrong)
 assert(!wrong.length)
}
{
 const g=field(), wave=planFor('flag',FRONT).ranks.length
 for(let i=4;i<wave;i++)summoned(g,'basic',FRONT,0)
 for(const y of [1,2])summoned(g,'basic',FRONT,y)
 g.carts[2]=0
 const offers=()=>[
   ...[0,1,2,3].map(y=>({cmd:{kind:'play',id:'paper',x:FRONT,y}})),
   {cmd:{kind:'play',id:'bungee',x:1,y:0}},
   {cmd:{kind:'skill',sign:'bishop',x:2,y:0}}
 ]
 const screen=()=>{
   const choices=offers()
   fullFront(g,inspect(g),choices)
   return choices.map(a=>a.cmd.id==='paper'?a.cmd.y:a.cmd.id||a.cmd.kind)
 }
 const reserve=4*wave+ROWS
 while(roomLeft(g)>reserve+1)g.jobs.push({kind:'march'})
 assert.deepEqual(screen(),[0,1,2,3,'bungee','skill'])
 assert(funded(g))
 g.jobs.push({kind:'march'})
 assert.equal(roomLeft(g),reserve)
 assert(!funded(g))
 assert.deepEqual(screen(),[2,3,'bungee','skill'])
 g.sudden=false
 assert.deepEqual(screen(),[0,1,2,3,'bungee','skill'])
}
console.log('Artillery cover, overtime budget, legal finishing file and cooldowns OK')