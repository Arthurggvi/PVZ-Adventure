// Fit within-deal effects instead of duplicating the current pilot's favourite.
// Condition on the count of wins among the three choices. If a deal has two
// wins, softmax the *negative* logits and predict the losing card. This removes
// a deal-specific intercept (opponent draw, economy, etc.) without observing
// any opponent card at decision time. One trial = one independent deal.
import fs from 'node:fs'
import path from 'node:path'
import {pathToFileURL} from 'node:url'
import assert from 'node:assert/strict'
import {safe,record,engine,load} from './eve-lab.mjs'
import {estimate} from './eve-crossover.mjs'
import {signedWins} from './eve-season.mjs'
const read=f=>JSON.parse(fs.readFileSync(f))
const argmax=(set,w)=>set.reduce((a,k)=>w[k]>w[a]?k:a)
export function fit(rows,base,bias,penalty){
 const keys=Object.keys(base)
 const z=f=>Object.fromEntries(keys.map(k=>[k,f(k)]))
 const prior=z(k=>bias*base[k]),v={...prior}
 // Conservative L2 shrinkage. Hessian operator norm <= n/2+lambda.
 const step=1/(rows.length/2+penalty)
 for(let i=0;i<220;i++){
   const grad=z(k=>penalty*(prior[k]-v[k]))
   for(const {offer,dir,answer} of rows)if(dir){
      const a=offer.map(k=>Math.exp(dir*v[k])),den=a[0]+a[1]+a[2]
      grad[answer]+=dir
      for(let j=0;j<3;j++)grad[offer[j]]-=dir*a[j]/den
   }
   for(const k of keys)v[k]+=grad[k]*step
 }
 return v
}
export function conditional(rows,prior,shrink=4){
 const observations=rows.map(({ids,win})=>{
   const n=ids.filter(k=>win[k]).length
   const dir=n===1?1:n===2?-1:0
   return {offer:ids,dir,answer:dir?ids.find(k=>win[k]===(dir>0)):null}
 })
 const pairs=observations.filter(r=>r.dir)
 const v=fit(pairs,prior,1/50,shrink)
 const score=Object.fromEntries(Object.keys(v).map(k=>[k,Math.round(50*v[k])]))
 return {informative:pairs.length,score}
}
function assess(rows,w){
 const {informative,score}=conditional(rows,w)
 const folds=[...new Set(rows.map(d=>d.fold))]
 assert(folds.length>=2,'at least two independent rounds or opponents required')
 const models=Object.fromEntries(folds.map(r=>[r,conditional(rows.filter(d=>d.fold!==r),w).score]))
 const per=Object.fromEntries(Object.keys(w).map(k=>[k,{shown:0,win:0,alone:0,miss:0,old:0,chosen:0}]))
 const values=[],swaps={}
 let changed=0,high=0,low=0,old=0,next=0
 for(const row of rows){
   const {ids,win,fold}=row,prev=argmax(ids,w),best=argmax(ids,models[fold])
   const n=ids.filter(k=>win[k]).length
   for(const k of ids){
     const a=per[k]
     a.shown++;a.win+=+win[k]
     a.alone+=+(win[k]&&n===1)
     a.miss+=+(!win[k]&&n===2)
     a.old+=+(k===prev)
     a.chosen+=+(k===best)
   }
   old+=+win[prev];next+=+win[best]
   const change=+win[best]-+win[prev]
   values.push(change)
   if(prev!==best){
     changed++
     const key=prev+'>'+best
     const q=swaps[key]??={n:0,plus:0,minus:0}
     q.n++
     if(change>0){q.plus++;high++}
     if(change<0){q.minus++;low++}
   }
 }
 return {n:rows.length,informative,score,old,next,changed,high,low,difference:estimate(values),p:signedWins(high,low),per,swaps}
}

async function main([name,...tags]){
 assert(tags.length)
 const seen=new Set(),rows={p:[],z:[]},runs=[]
 let source,rules
 for(const tag of tags){
   const dir=safe(tag),m=read(path.join(dir,'manifest.json'))
   assert.equal(m.mode,'triads')
   if(!rules){rules=m.rules;source=m.pilot}
   assert.equal(rules,m.rules)
   runs.push({tag,pilot:m.ai,opponent:m.opponent,menus:m.menus,rounds:m.rounds})
   for(const a of m.work){
     assert(!seen.has(a.seed),'shared seed across trial cohorts')
     seen.add(a.seed)
     const r=read(path.join(dir,'trials',a.s+a.seed+'.json'))
     assert(r.valid&&r.seed===a.seed&&r.set===a.set&&r.s===a.s&&r.r===a.r)
     const ids=Object.keys(r.runs)
     assert.equal([...ids].sort().join('/'),a.set)
     const win={}
     for(const k of ids){
       const d=r.runs[k]
       assert(d.w==='p'||d.w==='z')
       assert.equal(d.menus[+(a.s==='z')],k)
       assert.equal(d.menus[+(a.s==='p')],r.response)
       win[k]=d.w===a.s
     }
     rows[a.s].push({fold:tags.length>1?tag:r.r,ids,win})
   }
 }
 const {policy}=await load(source,'solo/policy.js')
 assert.equal(policy.rules,rules)
 const report={name,rules,runs}
 for(const s of ['p','z']){
   const result=report[s]=assess(rows[s],policy.deal[s])
   const {per,swaps,...main}=result
   console.log(s,JSON.stringify(main))
 }
 if(process.env.STAR_LAB){
   fs.mkdirSync(safe(name),{recursive:true})
   const out=path.join(safe(name),'oracle.json')
   if(fs.existsSync(out))assert.deepEqual(read(out),report)
   else record(out,report)
 }
}
if(process.argv[1]&&import.meta.url===pathToFileURL(path.resolve(process.argv[1])).href)await main(process.argv.slice(2))
