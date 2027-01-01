import test from 'node:test'
import assert from 'node:assert/strict'
import {player,think,decision} from '../solo/player.js'
import {session} from '../solo/session.js'
import {checkpoint,resumeDraft} from '../solo/resume-draft.js'
import {createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {visiblePosition} from '../evaluation/observe.js'
import {position} from '../evaluation/position.js'
import {investigate,scoreField,matrixValue} from '../evaluation/search.js'
import {encode,dimensions} from '../evaluation/input.js'
import {rating} from '../evaluation/calibration.js'
const field=()=>{
  const g=createMatch('measure',{tarot:false})
  g.phase='battle'
  g.p.deck=['sun','pea','nut','cherry','snow','repeat','corn']
  g.z.deck=['grave','basic','cone','bucket','football','dancer','ladder']
  setupField(g)
  g.tick=g.start+1800
  return g
}
test('simultaneous replies account for mixing and dominated options',()=>{
  assert.equal(matrixValue([[1,-1],[-1,1]]),0)
  assert.equal(matrixValue([[2,-4]]),-4)
  assert.equal(matrixValue([[-2],[4]]),4)
  assert.equal(matrixValue([[1,2],[3,4]]),3)
  assert(Math.abs(matrixValue([[3,0],[0,1]])-.75)<1e-8)
})
test('public search is seed-blind, causal and independent of the viewer',()=>{
  const g=field()
  const c=summoned(g,'sun',3,2)
  const u=summoned(g,'basic',6,3,75)
  const a=visiblePosition(g)
  assert(!a.units.some(d=>d.uid===u.uid))
  g.p.offers=['star'];g.z.reserve=['grave'];g.seed=11111;g.rng=9;g.skyCS=32;g.botSkyCS=4
  c.cd+=170;c.cropOffset=22;u.y=0;u.x=5
  const b=visiblePosition(g)
  assert.deepEqual(a,b)
  const before=JSON.stringify(b)
  const input=encode(b)
  assert.equal(input.length,dimensions)
  assert(input.every(Number.isFinite))
  const f=scoreField(position)
  const result=investigate(a,f)
  assert.deepEqual(investigate(b,f),result)
  assert.equal(JSON.stringify(b),before)
  assert(result.runs>=2&&result.runs<=8)
  assert(result.low<=result.forward+1e-6&&result.high>=result.forward-1e-6)
  const {p,z}=rating(position.calibration,result)
  assert(p>0&&z>0&&p+z===100)
  assert.throws(()=>scoreField({...position,meta:{rules:'unknown'}}))
})
test('counterfactual forecasts distinguish exposed finishing lanes',()=>{
  const f=scoreField(position)
  const a=field(),b=field()
  for(const game of [a,b]){game.guard=undefined;game.units=[]}
  a.carts[0]=0
  summoned(a,'football',0,0)
  for(let i=0;i<5;i++)summoned(b,'repeat',2,i)
  const t=g=>rating(position.calibration,investigate(visiblePosition(g),f)).p
  assert(t(b)>t(a))
})
for(const side of ['p','z'])test('recover the same opening at the ready barrier, '+side,()=>{
  const opts={side,seed:'75'.padStart(32,'0'),level:3,record:false,tuning:{bans:12,aiBans:0}}
  const run=session(opts),bot=player(side,2,'visitor'),input=[],g=run.g
  const move=cmd=>{assert.equal(run.human(cmd),'');input.push([g.tick,'act',cmd])}
  while(g.phase!=='ready'){
    const cmd=decision(g,bot)
    if(cmd)move(cmd)
    while(run.waitingForPlayer())move(think(g,bot))
    if(g.phase!=='ready')run.step()
    assert(g.tick<1500)
  }
  const payload=JSON.parse(JSON.stringify(checkpoint(g,input)))
  const other=session(opts)
  assert(resumeDraft(other,payload))
  assert.deepEqual(other.g,run.g)
  assert(!resumeDraft(session(opts),{...payload,at:1e7}))
  assert(!resumeDraft(session(opts),{...payload,input:[]}))
  assert(!resumeDraft(session(opts),{...payload,lineup:[]}))
  assert(!resumeDraft(session(opts),payload,{rev:1}))
  for(let i=0;i<100;i++){run.step();other.step()}
  assert.deepEqual(other.g,run.g)
  assert.equal(other.finished(),null)
})
