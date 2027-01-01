// Reconstruct paired draft interventions as additional training-only games.
// A branch inherits its source split, even if its draft or result differs.
import {isMainThread,workerData} from 'node:worker_threads'
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {RULE_VERSION} from '../shared/version.js'
import {data,reserved,fileFor} from './eve-audit.mjs'
import {engine,begin,safe,record,dispatch,serve,load} from './eve-lab.mjs'
const file=(root,j)=>path.join(root,j+'.json')
const read=p=>JSON.parse(fs.readFileSync(p))
const sample=(dir,i)=>path.join(dir,i+'.json')
if(isMainThread){
 const [tag,name,cpu,...groups]=process.argv.slice(2)
 assert(groups.length&&[name,...groups].every(k=>/^[\w-]+$/.test(k)))
 const parent=safe(tag),dir=path.join(parent,name),manifest=path.join(process.env.STAR_LAB,name+'.json')
 const config=read(path.join(parent,'manifest.json'))
 assert.equal(config.rules,RULE_VERSION)
 fs.mkdirSync(dir,{recursive:true})
 const sources=new Set(data(tag)),hashes=new Set()
 for(const seed of sources)for(const hash of read(fileFor(tag,seed)).hashes)hashes.add(hash)
 const jobs=[],tally={lost:0,duplicate:0}
 for(const group of groups){
   const origin=group==='redeal'?path.join(parent,'redeal'):path.join(parent,'strategies',group)
   for(const k of fs.readdirSync(origin).sort().filter(k=>k.endsWith('.json')&&!['stats.json','plan.json'].includes(k))){
     const entry=path.join(origin,k),r=read(entry)
     assert(sources.has(r.seed)&&!reserved(r.seed))
     if(!r.w||r.err||r.errors){tally.lost++;continue}
     const hash=createHash('sha256').update(JSON.stringify(r.moves)).digest('hex')
     if(hashes.has(hash)){tally.duplicate++;continue}
     hashes.add(hash)
     const i=jobs.length
     jobs.push({entry,i,hash})
   }
 }
 const pending=jobs.filter(j=>!fs.existsSync(sample(dir,j.i))||read(sample(dir,j.i)).hash!==j.hash)
 await dispatch(new URL(import.meta.url),pending,+cpu,{tag,task:'replay-branch',dir},160)
 const rows=jobs.map(j=>read(sample(dir,j.i)).row)
 const dest=path.join(dir,'values.jsonl')
 fs.writeFileSync(dest,rows.map(v=>JSON.stringify(v)).join('\n')+'\n')
 record(manifest,{version:config.rules,count:rows.length,files:[dest],source:'branches',tag,groups})
 console.log('verified alternatives',rows.length,'training seeds',new Set(rows.map(a=>a.pair)).size,'frames',rows.reduce((n,r)=>n+r.x.length,0),tally)
}else{
 const {tag,dir}=workerData,e=await engine(tag)
 const {fields,lineup}=await load(tag,'solo/features.js'),{inspect}=await load(tag,'solo/board.js')
 serve(({entry,i,hash})=>{
   const d=read(entry),g=begin(e,d.seed,d.flip)
   let j=0,hand
   const x=[]
   for(;g.phase!=='over'&&g.tick<29500;e.advance(g,1)){
     if(g.phase==='battle'){
       if(!hand){
         hand=lineup(g.p,g.z)
         if(d.dp){
           assert.deepEqual(g.p.deck,d.dp);assert.deepEqual(g.z.deck,d.dz)
           assert.equal(g.p.tarot,d.tp);assert.equal(g.z.tarot,d.tz)
         }
       }
       const t=g.tick-g.start
       if(t%155===0)x.push(fields(g,inspect(g)).map(n=>Math.round(n*512)/512))
     }
     while(d.moves[j]?.[1]===g.tick){
       const [s,...row]=d.moves[j++],cmd=e.unpack(row)
       assert.deepEqual(e.pack(g.tick,cmd),row)
       assert.equal(e.act(g,s,cmd),'')
     }
   }
   assert.equal(g.winner,d.w);assert.equal(j,d.moves.length);assert(hand&&x.length)
   if(d.end)assert.equal(g.tick,d.end)
   const row={seed:70000000+i,pair:d.seed,locked:false,hand,x,y:Number(d.w==='p')}
   record(sample(dir,i),{hash,row})
 })
}
