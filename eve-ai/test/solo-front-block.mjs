import assert from 'node:assert/strict'
import {act,advance,createMatch} from '../shared/match.js'
import {setupField,priceError,spotError} from '../shared/battle.js'
import {TICK_RATE as H} from '../shared/cards.js'
import {perception} from '../solo/perception.js'
import {inspect} from '../solo/board.js'
import {triage} from '../solo/triage.js'

function position(tarot='death'){
  const g=createMatch('free-block',{fixed:true})
  g.phase='battle'
  g.tick=g.start=100
  g.p.tarot=tarot
  g.z.tarot='death'
  g.p.deck=['sun','sunshroom','cabbage','corn','repeat','nut','iceberg']
  g.z.deck=['grave','paper','rocketimp','frostimp','football','explorer','basic']
  setupField(g)
  play(g,'p','sun',1,0)
  return g
}
function play(g,s,id,x,y){
  assert.equal(act(g,s,{kind:'play',id,x,y}),'')
}
const bid=(id,x,y,score=100)=>({score,cmd:{kind:'play',id,x,y}})
function offer(g,actions){
  const v=perception(g,'p'),before=JSON.stringify(v)
  const out=structuredClone(actions)
  triage(v,inspect(v),out)
  assert.equal(JSON.stringify(v),before)
  for(const {cmd:c,score} of out){
    assert(Number.isFinite(score))
    if(c.kind!=='play')continue
    assert.equal(priceError(v,'p',c.id),'')
    assert.equal(spotError(v,'p',c.id,c.x,c.y),'')
  }
  return out
}
const quiet=[bid('sunshroom',1,2)]
for(const tarot of ['star','world','chariot']){
  const g=position(tarot)
  assert.deepEqual(offer(g,quiet),quiet)
}
{
  const g=position()
  assert.deepEqual(offer(g,quiet),[])
  advance(g,3*H)
  assert.deepEqual(offer(g,quiet),[])
  g.p.deck[g.p.deck.indexOf('cabbage')]='coffee'
  assert.deepEqual(offer(g,quiet),quiet)
}
{
  const g=position()
  g.p.levels.sunshroom=1
  assert.deepEqual(offer(g,quiet),quiet)
}
{
  const g=position()
  g.p.stat.broken=2
  assert.deepEqual(offer(g,quiet),quiet)
}
{
  const g=position()
  g.tick+=101*H
  assert.deepEqual(offer(g,quiet),quiet)
}
{
  const g=position()
  g.p.deck[g.p.deck.indexOf('sunshroom')]='puff'
  g.tick+=11*H
  const puff=[bid('puff',1,2)]
  assert.deepEqual(offer(g,puff),[])
  g.sudden=true
  assert.deepEqual(offer(g,puff),puff)
}
{
  const g=position()
  play(g,'z','paper',6,4)
  advance(g,H)
  g.carts[4]=0
  g.units.find(u=>u.key==='paper').x=.65
  assert(inspect(perception(g,'p')).threat<9)
  assert.deepEqual(offer(g,quiet),quiet)
}
for(const y of [0,1,2,3,4]){
  const g=position()
  play(g,'z','paper',6,y)
  assert(!perception(g,'p').units.some(u=>u.key==='paper'))
  assert.deepEqual(offer(g,quiet),[])
  advance(g,H)
  const a=offer(g,quiet)
  assert.equal(a[0].cmd.x,5)
  assert.equal(a[0].cmd.y,y)
  const salt=structuredClone(g)
  salt.rng=91
  salt.seed=73
  salt.skyCS=g.tick*5+891
  for(const v of salt.units)if(v.key==='sun'||v.key==='grave')v.cd=salt.tick+60
  assert.deepEqual(offer(salt,quiet),a)
  play(g,'p','sunshroom',5,y)
  // A sacrificial sleeper does not end the useful life of the shooter.
  // Give the exposed farm credit. An unoccupied lane needs no such boost.
  const safe=y===2?4:2
  const row=y===1||y===3?1:0
  const shots=offer(g,[bid('corn',0,safe,190),bid('corn',row,y,100)])
  assert.equal(shots[0].cmd.y,[0,1,3].includes(y)?y:safe)
  const initial=g.p.cd.sunshroom
  while(!g.p.proc&&g.tick<=initial+2*H)advance(g,1)
  assert.equal(g.p.proc?.n,25)
  assert.equal(g.p.cd.sunshroom,Math.max(g.p.proc.at,initial-H))
}
{
  const g=position()
  play(g,'z','paper',6,1)
  play(g,'z','rocketimp',6,2)
  advance(g,H)
  const chosen=offer(g,quiet)[0].cmd
  assert.equal(chosen.y,1)
  const skill={score:400,cmd:{kind:'skill',sign:0}}
  assert.deepEqual(offer(g,[skill,...quiet]),[skill,...quiet])
  play(g,'p','sunshroom',chosen.x,chosen.y)
}
{
  const g=position()
  play(g,'z','paper',6,2)
  advance(g,H)
  g.zones.push({kind:'crater',x:5,y:2,end:g.tick+4*H})
  assert.deepEqual(offer(g,quiet),[])
  const other=offer(g,[...quiet,bid('corn',0,2,90)])
  assert.deepEqual(other,[bid('corn',0,2,90)])
}
console.log('Death public blocker, farm cover, legal square, refund and two lanes OK')
