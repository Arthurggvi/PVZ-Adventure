// Join matched draft alternatives only on the identical rules, axes and
// exporter. Each seed has one vote. Keep whole generations in one CV fold.
// A source AI is provenance, never a predictor.
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import fs from 'node:fs'
import path from 'node:path'
import {pathToFileURL} from 'node:url'
import {safe} from './eve-lab.mjs'
import {RULE_VERSION} from '../shared/version.js'
import {channels} from './eve-lineup.mjs'
const hash=bytes=>createHash('sha256').update(bytes).digest('hex')
export function pool(parts){
 const sets=[],seeds=new Set(),signature=[],names=new Set()
 let base=0,n=0
 for(const [label,input] of parts){
   assert(!names.has(label));names.add(label)
   const doc=JSON.parse(input)
   assert.equal(doc.rules,RULE_VERSION)
   assert.deepEqual(doc.channels,channels)
   assert.equal(doc.rev,signature[0]?.rev??doc.rev)
   assert(Number.isSafeInteger(doc.n)&&doc.n>0)
   let count=0
   for(const block of doc.sets){
     const {seed,i,rows,tp,tz}=block
     if(tp==='sun')continue
     assert(Number.isSafeInteger(seed)&&seed>0&&seed%5!==0&&!seeds.has(seed),'duplicate or reserved deal')
     assert(Number.isInteger(i)&&i>=0&&i<doc.n&&Array.isArray(rows)&&rows.length>1)
     assert.equal(rows.filter(r=>r.baseline).length,1)
     for(const a of rows){
       assert(a.x.length===channels.length&&a.x.every(Number.isSafeInteger))
       assert(Number.isSafeInteger(a.n)&&a.n>0&&Number.isSafeInteger(a.won)&&a.won>=0&&a.won<=a.n)
       assert(Number.isFinite(a.before))
     }
     seeds.add(seed)
     sets.push({i:base+i,tp,tz,seed,rows})
     count++
   }
   assert(count>0)
   signature.push({label,source:doc.source,digest:hash(input),ai:doc.ai,n:doc.n,rev:doc.rev,offset:base,count})
   n=base+doc.n;base=4*Math.ceil(n/4)
 }
 assert(sets.length)
 const doc={source:signature.map(v=>v.label).join('+'),rules:RULE_VERSION,ai:[...new Set(signature.map(q=>q.ai))].join('+'),
  kind:'nonSun',training:hash(JSON.stringify(signature)),n,rev:signature[0].rev,channels,sets}
 return {doc,signature}
}
if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url){
 const [out,...sources]=process.argv.slice(2)
 assert(out&&!sources.includes(out)&&sources.length)
 const {doc,signature}=pool(sources.map(tag=>[tag,fs.readFileSync(path.join(safe(tag),'slates.json'))]))
 fs.mkdirSync(safe(out),{recursive:true})
 for(const [name,value] of [['source-groups',signature],['slates',doc]]){
   const target=path.join(safe(out),name+'.json'),bytes=JSON.stringify(value)
   if(fs.existsSync(target))assert.equal(hash(fs.readFileSync(target)),hash(bytes))
   else fs.writeFileSync(target,bytes,{flag:'wx'})
 }
 console.log(out,signature.map(v=>v.label+'='+v.count).join(' '),doc.sets.length,'independent drafts')
}
