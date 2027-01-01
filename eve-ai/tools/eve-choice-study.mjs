import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {safe,engine,begin,record} from './eve-lab.mjs'
import {verified} from './eve-audit.mjs'
import {choices} from './eve-choice-fit.mjs'
import {RULE_VERSION} from '../shared/version.js'

const args=process.argv.slice(2),quick=args.includes('--partial')
const tag=args.find(k=>!k.startsWith('--'))
const read=f=>JSON.parse(fs.readFileSync(f))
assert(args.every(k=>k===tag||k==='--partial'),'Expected a training archive and optional --partial')
const archive=safe(tag),file=path.join(archive,'audit.json')
const e=await engine(tag),meta=read(file)
assert.equal(meta.rules,RULE_VERSION);assert.equal(meta.ai,e.AI_VERSION)
const directory=path.join(archive,'redeal')
function audit(d,leg){
  const {seed,flip,side,from,to,old,w,errors,moves}=d
  assert.equal(errors,0)
  assert(w==='p'||w==='z')
  assert.equal(seed,leg.seed);assert.equal(flip,leg.flip)
  assert.equal(old,leg.w);assert.equal(from,leg['t'+side]);assert.notEqual(from,to)
  assert(moves.length>10)
  if(quick)return
  const g=begin(e,seed,flip)
  assert.deepEqual([g.p.offers,g.z.offers],leg.offers)
  let active=false
  for(const [actor,t,...data] of moves){
    assert(t>=g.tick&&t<=29500&&g.phase!=='over')
    if(t>g.tick)e.advance(g,t-g.tick)
    assert.equal(g.tick,t)
    const cmd=e.unpack([t,...data])
    if(!active&&g.phase==='battle'){
      assert.equal(g[side].tarot,to)
      const rival=e.others(side)
      assert.equal(g[rival].tarot,leg['t'+rival])
      active=true
    }
    assert(!e.act(g,actor,cmd))
  }
  assert(active)
  if(g.phase!=='over'&&g.tick<29500)e.advance(g,29500-g.tick)
  assert.equal(g.winner,w)
}
const seen=new Set(),rows=[]
let miss=0
for(const r of verified(tag)){
  for(const s of ['p','z']){
    const idx=Number(s==='z'),base=r['t'+s],menu=r.offers[idx],id=r.seed+'/'+s
    assert(menu.includes(base))
    const y={[base]:+(r.w===s)}
    for(const a of menu)if(a!==base){
      const k=[s,base,a,r.seed,r.flip].join('-')+'.json'
      const f=path.join(directory,k)
      if(!fs.existsSync(f))continue
      const d=read(f)
      if(d.errors||!d.w)continue
      assert.equal(d.to,a);assert.equal(d.side,s)
      audit(d,r);y[a]=+(d.w===s)
    }
    if(Object.keys(y).length<3){miss++;continue}
    seen.add(id)
    rows.push({fold:Math.floor(r.seed/5)%5,side:s,base,y})
  }
}
assert(rows.length,'Need complete simulated menus. Run eve-redeal.mjs <tag> 4 --all first.')
const result=choices(rows)
console.log('paired scenarios',seen.size,'complete menus',rows.length,'incomplete',miss)
for(const s of ['p','z'])console.log(s,result[s])
console.log('Out of fold: menus, baseline wins, proposed wins, gains, losses, oracle wins')
if(!quick){
  record(path.join(archive,'choice-evidence.json'),{ai:meta.ai,rules:meta.rules,rows,result})
}
