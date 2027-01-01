// Descriptive exchange comparisons on complete synthetic drafts. Keep the
// opponent and the other cards fixed. Count each seed once per named card
// even if one search tried many similar variations of that combination.
import {PICKS, HAND_SIZE} from '../shared/cards.js'
import {RULE_VERSION} from '../shared/version.js'
import {channels} from './eve-lineup.mjs'
import assert from 'node:assert/strict'
const sids=['p','z']
const indices=Object.fromEntries(channels.map((v,j)=>[v,j]))
function group(source,k){
 if(!source.has(k))source.set(k,new Map())
 return source.get(k)
}
function add(store,seed,u,v){
 const row=store.get(seed)||{u:0,v:0,n:0}
 row.u+=u;row.v+=v;row.n++
 store.set(seed,row)
}
function digest(rows){
 const n=rows.size
 let w=0,l=0,pairs=0,up=0,down=0
 for(const r of rows.values()){
   w+=r.u/r.n;l+=r.v/r.n;pairs+=r.n
   if(r.u>r.v+1e-9)up++
   if(r.u<r.v-1e-9)down++
 }
 const pct=q=>Math.round(q*1000/n)/10
 return {n,pairs,up,down,own:pct(w),away:pct(l),change:pct(w-l)}
}
function hands(d){
 const all=new Map()
 for(const r of d.rows){
   assert.equal(r.x.length,channels.length)
   assert(r.n>=1&&r.won>=0&&r.won<=r.n)
   const hand={}
   for(const s of sids){
     const t=d['t'+s]
     assert.equal(r.x[indices[s+':'+t]],1000)
     const deck=hand[s]=[]
     for(const id of PICKS[s]){
       const vote=r.x[indices[id]]
       assert(vote===0||vote===1000)
       if(vote)deck.push(id)
     }
     assert.equal(deck.length,HAND_SIZE-1+(t==='world'?3:0))
   }
   const key=hand.p.join(',')+'/'+hand.z.join(',')
   const item=all.get(key)||{...hand,won:0,n:0}
   item.won+=r.won;item.n+=r.n;all.set(key,item)
 }
 return [...all.values()]
}
function side(deals,s){
 const cards=new Map(),mates=new Map()
 const other=s==='p'?'z':'p'
 let count=0,total=0
 for(const [seed,rows] of deals){
   const options=new Map()
   for(const d of rows)for(const id of d[s]){
      const key=d[other].join(',')+'/'+d[s].filter(k=>k!==id).join(',')
      const score=(s==='p'?d.won:d.n-d.won)/d.n
      const cluster=group(options,key)
      assert(!cluster.has(id));cluster.set(id,score)
   }
   let matched=false
   for(const cluster of options.values()){
     if(cluster.size<2)continue
     total+=cluster.size*(cluster.size-1)/2
     matched=true
     for(const [id,x] of cluster)for(const [alt,y] of cluster){
       if(id===alt)continue
       add(group(cards,id),seed,x,y)
       add(group(group(mates,id),alt),seed,x,y)
     }
   }
   if(matched)count++
 }
 const rank=(a,b)=>b.n-a.n||b.pairs-a.pairs||a.id.localeCompare(b.id,'en')
 const list=[...cards].map(([id,v])=>({id,...digest(v),
   peers:[...mates.get(id)].map(([id,m])=>({id,...digest(m)})).sort(rank)})).sort(rank)
 assert.equal(list.reduce((s,r)=>s+r.pairs,0),2*total)
 return {count,total,list}
}
export function exchanges(doc){
 assert.equal(doc.rules,RULE_VERSION)
 assert.deepEqual(doc.channels,channels)
 const seen=new Set(),deals=[]
 for(const d of doc.sets){
   assert(Number.isSafeInteger(d.seed)&&d.seed>0&&d.seed%5&&!seen.has(d.seed))
   seen.add(d.seed)
   // Strength assigns a special effect to the first slot. The binary
   // features used here deliberately do not reconstruct its identity.
   if(d.tp==='strength'||d.tz==='strength')continue
   deals.push([d.seed,hands(d)])
 }
 return {eligible:deals.length,original:seen.size,p:side(deals,'p'),z:side(deals,'z')}
}
