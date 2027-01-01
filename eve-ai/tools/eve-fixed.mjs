// Vary battle prices and cooldowns only after the *same* BP and tarot choices
// have settled. Agents may adapt in play. Compare to the unfixed season by
// seed to separate a changed pick/ban response from execution on a given deck.
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {gunzipSync} from 'node:zlib'
import {isMainThread,workerData} from 'node:worker_threads'
import assert from 'node:assert/strict'
import {engine,begin,roll,record,dispatch,serve,safe} from './eve-lab.mjs'
import {estimate} from './eve-crossover.mjs'
import {signedWins} from './eve-season.mjs'
const [tag,source,cpu]=process.argv.slice(2)
const cfg=isMainThread?{tag,source}:workerData
const from=safe(cfg.source),out=safe(cfg.tag)
const read=f=>JSON.parse(fs.readFileSync(f))
const m=read(path.join(from,'manifest.json'))
assert(m.mode==='season'&&m.variant&&!m.anchor,'requires an unrestricted --tune season')
const e=await engine(cfg.source)
assert(e.AI_VERSION===m.ai&&e.RULE_VERSION===m.rules)
const spec=m.variant.spec,{side:s,field,id}=spec,index=s==='p'?0:1
const card=e.CARDS[id],before=card[field]
assert.equal(before,spec.from)
const dest=seed=>path.join(out,'probes',seed+'.json')
const hash=d=>createHash('sha256').update(JSON.stringify(d.moves)).digest('hex').slice(0,24)
const compact=(d)=>({w:d.w,hash:hash(d),time:d.end-d.start,
  casts:d.profile.filter(t=>t[1]===s&&t[2]===id).map(t=>[t[0]-d.start,t[3]])})
function check(games){
 for(const a of games)assert(!a.errs&&a.w)
 return games[0].stats[index].deck.includes(id)
}
if(!isMainThread){
 serve(({seed,games})=>{
   const base=games[0]
   const original=roll(e,seed,base.flip,{brief:true})
   assert.equal(hash(original),base.hash,'baseline commands changed')
   assert.equal(original.w,base.w)
   let variant
   try{
     variant=roll(e,seed,base.flip,{brief:true,onBattle(g){
       if(g.tick===g.start)card[field]=spec.to
     }})
     assert.equal(card[field],spec.to)
     assert(variant.w&&!variant.err.length)
     const bp=d=>d.moves.filter(t=>t[1]<d.start)
     assert.equal(variant.start,original.start)
     assert.deepEqual(bp(variant),bp(original))
     for(const k of ['tp','tz','dp','dz','bp','bz'])assert.deepEqual(variant[k],original[k])
     // Verify all actions against a fresh state with the override for combat.
     const g=begin(e,seed,base.flip)
     card[field]=before
     for(const [who,t,...tape] of variant.moves){
       e.advance(g,t-g.tick)
       if(t>=original.start)card[field]=spec.to
       assert.equal(e.act(g,who,e.unpack([t,...tape])),'')
     }
     e.advance(g,variant.end-g.tick)
     assert.equal(g.winner,variant.w)
   }finally{card[field]=before}
   record(dest(seed),{seed,old:compact(original),fixed:compact(variant),draft:games[1].w})
   return original.w+'>'+variant.w
 })
}else{
 const settings={...cfg,spec,uid:m.uid},manifest=path.join(out,'manifest.json')
 assert.notEqual(cfg.tag,cfg.source)
 const rows=[]
 for(let i=0;i<Math.ceil(m.pairs/m.chunk);i++){
   const f=path.join(from,'shards','c'+String(i).padStart(7,'0')+'.json.gz')
   const shard=JSON.parse(gunzipSync(fs.readFileSync(f)))
   assert.equal(shard.uid,m.uid)
   rows.push(...shard.rows)
 }
 assert.equal(rows.length,m.pairs)
 fs.mkdirSync(path.join(out,'probes'),{recursive:true})
 if(fs.existsSync(manifest))assert.deepEqual(read(manifest),settings)
 else record(manifest,settings)
 const list=rows.filter(t=>check(t.games))
 await dispatch(new URL(import.meta.url),list.filter(t=>!fs.existsSync(dest(t.seed))),+cpu||2,cfg,20)
 const all=list.map(t=>read(dest(t.seed)))
 const win=a=>+(a===s)
 const count=f=>all.reduce((x,y)=>x+f(y),0)
 const flips=[1,-1].map(v=>count(r=>+(win(r.fixed.w)-win(r.old.w)===v)))
 const measure=k=>({wins:count(r=>win(r[k].w)),played:count(r=>+(r[k].casts.length>0)),casts:count(r=>r[k].casts.length)})
 const report={tag,spec,n:list.length,total:rows.length,old:measure('old'),fixed:measure('fixed'),free:count(r=>win(r.draft)),
   difference:estimate(all.map(r=>win(r.fixed.w)-win(r.old.w))),flips,p:signedWins(...flips)}
 record(path.join(out,'report.json'),report)
 console.log(JSON.stringify(report))
}
