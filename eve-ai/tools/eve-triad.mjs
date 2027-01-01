// Each of the C(9,3) natural menus occurs once per side and round. At one
// deal try all three choices. The opponent gets its original private menu
// and chooses normally. Never force a future draft pick or battle action.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {workerData,isMainThread} from 'node:worker_threads'
import {safe,roll,dispatch,engine,load,record,begin,serve} from './eve-lab.mjs'
import {replay} from './eve-audit.mjs'
const [tag,pilot,rival,a,n,cpu]=process.argv.slice(2)
const cfg=isMainThread?{tag,pilot,rival,first:+a,rounds:+n}:workerData
const dir=safe(cfg.tag)
const pathFor=(side,seed)=>path.join(dir,'trials',side+seed+'.json')
const file=f=>JSON.parse(fs.readFileSync(f))
const e=await engine(cfg.pilot),other=await engine(cfg.rival)
assert(e.AI_VERSION&&other.AI_VERSION&&e.RULE_VERSION===other.RULE_VERSION)
const ordered=x=>x.slice().sort().join('/')
const digest=data=>createHash('sha256').update(JSON.stringify(data)).digest('hex')
const tagFor=g=>({w:g.w,t:g.time,offers:g.offers,menus:[g.tp,g.tz],p:g.dp,z:g.dz,
   pay:g.stats.map(x=>x[1]),uses:g.uses,checksum:digest([g.moves,g.w,g.end,g.cash])})
if(!isMainThread){
  const tools={...await load(cfg.pilot,'solo/features.js'),...await load(cfg.pilot,'solo/board.js')}
  serve(({seed,flip,s,set,r})=>{
    const base=begin(e,seed,flip)
    assert.equal(ordered(base[s].offers),set)
    const runs={},vs=e.others(s)
    let response,valid=true
    for(const id of base[s].offers){
      const d=roll(s==='p'?e:other,seed,flip,{brief:true,other:s==='p'?other:e,tarot:{[s]:id}})
      assert.equal(d['t'+s],id)
      assert.equal(d['t'+vs],response??d['t'+vs])
      response=d['t'+vs]
      if(d.err.length||!d.w){
        runs[id]={err:d.err,over:!!d.w}
        valid=false
      }else{
        replay(e,begin(e,seed,flip),d,tools)
        runs[id]=tagFor(d)
      }
    }
    record(pathFor(s,seed),{seed,flip,s,r,set,valid,response,runs})
    return s+' '+set
  })
}else{
  const m=e.TAROTS.length,menus=m*(m-1)*(m-2)/6
  assert(Number.isInteger(cfg.rounds)&&cfg.rounds>=1&&cfg.rounds<=200)
  assert(Number.isSafeInteger(cfg.first)&&cfg.first>=0)
  const work=[],seen={p:new Map(),z:new Map()}
  let seed=cfg.first
  while(work.length<2*cfg.rounds*menus){
    assert(seed<cfg.first+200000,'Could not cover all menus')
    const s=seed%2?'p':'z',flip=(seed>>1)&1,deal=begin(e,seed,flip)
    const set=ordered(deal[s].offers),r=seen[s].get(set)||0
    if(r<cfg.rounds){
      seen[s].set(set,r+1)
      work.push({seed,flip,s,set,r})
    }
    seed++
  }
  const meta={...cfg,mode:'triads',rules:e.RULE_VERSION,ai:e.AI_VERSION,opponent:other.AI_VERSION,
    menus,last:seed-1,work,runner:digest(['eve-triad.mjs','eve-lab.mjs','eve-audit.mjs'].map(f=>fs.readFileSync(new URL(f,import.meta.url),'utf8')))}
  fs.mkdirSync(path.join(dir,'trials'),{recursive:true})
  const manifest=path.join(dir,'manifest.json')
  if(fs.existsSync(manifest))assert.deepEqual(file(manifest),meta)
  else record(manifest,meta)
  const pending=work.filter(({s,seed})=>!fs.existsSync(pathFor(s,seed)))
  console.log('trials',work.length,'pending',pending.length,'first',cfg.first,'last',seed-1)
  await dispatch(new URL(import.meta.url),pending,Number(cpu)||5,cfg,12)
  let valid=0,withSignal=0
  for(const {s,seed,set,r} of work){
    const d=file(pathFor(s,seed))
    assert(d.s===s&&d.seed===seed&&d.set===set&&d.r===r&&ordered(Object.keys(d.runs))===set)
    if(!d.valid)continue
    valid++
    if(new Set(Object.values(d.runs).map(a=>a.w)).size>1)withSignal++
  }
  console.log({valid,withSignal,played:work.length*3})
}
