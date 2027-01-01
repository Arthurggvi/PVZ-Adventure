// Export a set of counterfactual BP slates. Each group has one unique deal,
// public tarot pair, fixed rival and action stream. Collapse repeated decks
// before assigning any weights. Preserve disagreements as fractional labels.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {channels,vector} from './eve-lineup.mjs'
import {safe,engine,load} from './eve-lab.mjs'
import {RULE_VERSION} from '../shared/version.js'
const [source,folder,steps]=process.argv.slice(2)
const read=f=>JSON.parse(fs.readFileSync(f))
const base=safe(source),meta=read(path.join(base,'manifest.json')),n=Number(steps)
assert(meta.rules===RULE_VERSION&&n>=1&&n<=meta.generations&&Number.isInteger(n))
const e=await engine(source)
const {handQuality}=await load(source,'solo/composition.js')
const {deckValue}=await load(source,'solo/value.js')
const target=path.join(safe(folder),'slates.json')
const sets=[],seen=new Set()
let raw=0,incomplete=0
for(let i=0;i<n;i++){
 const dir=path.join(base,'epoch-'+i),state=read(path.join(dir,'state.json')),result=read(path.join(dir,'result.json'))
 const unsolved=new Set(result.unresolved)
 for(const [idx,a] of state.all.entries()){
   if(unsolved.has(a.seed)){incomplete++;continue}
   assert(!seen.has(a.seed)&&a.seed%5!==0)
   seen.add(a.seed)
   const unique=new Map()
   const arms=idx<meta.games?state.candidates.map((_,j)=>j):result.list.map(r=>r.j).sort((u,v)=>u-v)
   for(const j of arms){
     const row=read(path.join(dir,j+'-'+a.seed+'.json'))
     for(const k of ['seed','who','tp','tz','flip'])assert.equal(row[k],a[k])
     assert(row.i===i&&row.j===j&&(row.win===0||row.win===1))
     const g={handSize:e.HAND_SIZE}
     for(const s of ['p','z'])g[s]={tarot:row['t'+s],deck:row['d'+s],bans:row['b'+s],reserve:[]}
     for(const s of ['p','z'])assert.equal(g[s].deck.length,e.slots(g,s))
     const x=vector(g.p,g.z).map(v=>Math.round(v*1000))
     assert(x.length===channels.length&&x.every(Number.isSafeInteger))
     const key=x.join('|')
     const v=Math.max(-6,Math.min(6,deckValue(g.p,g.z)))*.62+handQuality(g,'p')-handQuality(g,'z')
     const b=unique.get(key)||{x,before:0,won:0,n:0,baseline:0}
     b.before+=v;b.won+=row.win;b.n++;b.baseline+=+(j===0)
     unique.set(key,b);raw++
   }
   const rows=[...unique.values()].map(q=>({...q,before:+(q.before/q.n).toFixed(6)}))
   assert(rows.filter(q=>q.baseline).length===1)
   if(rows.length>1)sets.push({i,tp:a.tp,tz:a.tz,seed:a.seed,rows})
 }
}
const rev=createHash('sha256').update(fs.readFileSync(new URL(import.meta.url))).update(fs.readFileSync(new URL('./eve-lineup.mjs',import.meta.url))).digest('hex')
const body={source,rules:meta.rules,ai:meta.ai,kind:meta.subset,training:meta.version,n,rev,channels,sets}
const data=JSON.stringify(body)
fs.mkdirSync(safe(folder),{recursive:true})
if(fs.existsSync(target))assert.equal(createHash('sha256').update(fs.readFileSync(target)).digest('hex'),createHash('sha256').update(data).digest('hex'))
else fs.writeFileSync(target,data,{flag:'wx'})
console.log(folder,'full games',raw,'unique',sets.reduce((n,t)=>n+t.rows.length,0),'slates',sets.length,'incomplete slates',incomplete)
