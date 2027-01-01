// Finish a development league game beyond the sampling horizon. The live
// game already runs until victory. Keep this diagnostic out of all fit scores.
// Never widen the upload protocol to replay a synthetic long battle.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {gzipSync} from 'node:zlib'
import {safe,engine,begin,roll,record,summary,sideOrder} from './eve-lab.mjs'
const [tag,round,candidate,deal,limit='144000',replacement]=process.argv.slice(2)
const i=+round,j=+candidate,seed=+deal,max=+limit
assert([i,j,seed,max].every(x=>Number.isSafeInteger(x)&&x>=0)&&max>29500)
const dir=safe(tag),read=(...p)=>JSON.parse(fs.readFileSync(path.join(dir,...p)))
const config=read('manifest.json'),state=read('epoch-'+i,'state.json')
const {flip,who,tp,tz}=state.all.find(q=>q.seed===seed)
assert(Object.hasOwn(state.candidates,j))
const original=await engine(tag),z=await engine(config.league[who])
const alt=replacement?await engine(replacement):original
assert.equal(original.RULE_VERSION,alt.RULE_VERSION)
const p=replacement?{...original,decision(g,b){
  return (g.phase==='battle'?alt:original).decision(g,b)
}}:original
assert.equal(p.RULE_VERSION,z.RULE_VERSION)
const w=state.candidates[j]
let g,ai
const d=roll(p,seed,flip,{other:z,brief:true,coach(match,bots){
  g=match;ai=bots
  if(w)ai.p.searchWeights=w
}})
assert(!d.w&&g.phase==='battle'&&g.tick===29500&&d.tp===tp&&d.tz===tz)
const shadow=begin(p,seed,flip)
for(const [s,t,...row] of d.moves){
  p.advance(shadow,t-shadow.tick)
  assert.equal(p.act(shadow,s,p.unpack([t,...row])),'')
}
p.advance(shadow,g.tick-shadow.tick)
function verify(){
  assert.equal(g.phase,shadow.phase)
  assert.equal(g.tick,shadow.tick)
  assert.deepEqual(g.targets,shadow.targets)
  assert.deepEqual(g.carts,shadow.carts)
  assert.deepEqual(g.units,shadow.units)
  for(const s of ['p','z'])assert.deepEqual(summary(g,s),summary(shadow,s))
}
verify()
const changes=[],accepted=[],rejected=[]
const horizon=()=>[g.tick,g.targets.slice(),g.carts.slice(),g.p.stat.kills,g.z.stat.kills,g.p.money,g.z.money]
for(;g.phase==='battle'&&g.tick<max;){
  if(g.tick%2400===0)changes.push(horizon())
  for(const s of sideOrder(seed,flip,g.tick)){
    if(g.phase==='over')break
    const cmd=(s==='p'?p:z).decision(g,ai[s])
    if(!cmd)continue
    const other=p.others(s),copy=structuredClone(cmd),err=p.act(g,s,cmd)
    assert.equal(p.act(shadow,s,structuredClone(copy)),err)
    if(err){rejected.push([s,g.tick,copy,err]);continue}
    accepted.push([s,g.tick,copy])
    p.observe(g,s,cmd,ai[other].habit)
  }
  p.advance(g,1);p.advance(shadow,1)
  if(g.tick%600===0)verify()
}
verify()
assert.equal(g.winner,shadow.winner)
assert.equal(g.reason,shadow.reason)
const archive={seed,i,j,flip,who,tp,tz,through:d.end,prefix:d.moves,accepted,rejected,changes}
const data=JSON.stringify(archive),digest=createHash('sha256').update(data).digest('hex')
const result={tag,i,j,seed,flip,replacement,start:d.start,end:g.tick,sec:(g.tick-g.start)/p.TICK_RATE,
  through:d.end,initial:d.moves.length,extra:accepted.length,illegal:d.err.length+rejected.length,
  finished:g.phase==='over',w:g.winner,reason:g.reason,final:horizon(),digest}
const name=path.join(dir,'epoch-'+i,'extra-'+j+'-'+seed+(replacement?'-'+replacement+'-continuation':''))
fs.writeFileSync(name+'.json.gz',gzipSync(data))
record(name+'.json',result)
console.log(JSON.stringify(result))
