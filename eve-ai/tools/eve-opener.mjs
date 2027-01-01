// Paired draft prefixes on development seeds only. Missing prerequisites,
// public bans and interruptions keep their legal fallback. Both sides are
// free to react from the next choice. No alternate game enters the fit.
import {workerData,isMainThread} from 'node:worker_threads'
import path from 'node:path'
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {engine,load,safe,roll,record,dispatch,serve,pairName} from './eve-lab.mjs'
import {checkGame} from './eve-check-game.mjs'
import {reserved} from './eve-audit.mjs'
import {estimate} from './eve-crossover.mjs'
const [tag,base,s,cards,omit,first,pairs,cpu]=process.argv.slice(2)
const opts=isMainThread?{tag,base,s,order:cards.split(','),omit:omit.split(','),first:+first,pairs:+pairs}:workerData
const dir=safe(opts.tag),file=n=>path.join(dir,'probes',n+'.json'),read=f=>JSON.parse(fs.readFileSync(f))
const e=await engine(opts.base),side=opts.s
const src=read(path.join(safe(opts.base),'manifest.json'))
assert(src.mode==='full-3v3'&&src.ai===e.AI_VERSION)
assert(opts.order.length&&opts.order.every(k=>e.PICKS[side].includes(k)))
if(!isMainThread){
 const audit={...await load(opts.base,'solo/features.js'),...await load(opts.base,'solo/board.js')}
 const {pickError}=await load(opts.base,'shared/draft.js')
 function test(d){
   if(opts.omit.includes(d['t'+side]))return []
   const view=a=>({win:+(a.w===side),deck:a['d'+side],bans:a['b'+side],hidden:checkGame(e,a,audit),
      cast:opts.order.map(k=>a.profile.filter(t=>t[1]===side&&t[2]===k).length),spent:a.stats[+(side==='z')][1],
      early:a.cash.find(r=>r[0]===1200)?.[side==='p'?4:13]??null})
   let slot=0,change=Infinity,blocked=0
   const b=roll(e,d.seed,d.flip,{brief:true,pick:(g,t,id)=>{
     if(t!==side||slot>=opts.order.length)return
     const k=opts.order[slot++]
     if(pickError(g,side,k)){blocked++;return}
     if(k!==id)change=Math.min(g.tick,change)
     return k
   }})
   const prior=q=>q.moves.filter(r=>r[1]<change)
   assert.deepEqual(prior(d),prior(b))
   assert.equal(b['t'+side],d['t'+side])
   assert.equal(b['t'+e.others(side)],d['t'+e.others(side)])
   const meta={tp:d.tp,tz:d.tz,flip:d.flip,blocked,same:!Number.isFinite(change)}
   return [{...meta,a:view(d),b:view(b)}]
 }
 serve(seed=>{
   const pair=read(pairName(opts.base,seed))
   assert(pair.length===2&&!reserved(seed))
   const rows=pair.flatMap(test)
   record(file(seed),{seed,rows})
   return rows.map(r=>r.a.win+'>'+r.b.win).join(',')
 })
}else{
 const seeds=Array.from({length:opts.pairs},(_,j)=>opts.first+j).filter(n=>!reserved(n))
 assert(seeds.length&&seeds.every(k=>fs.existsSync(pairName(opts.base,k))))
 const dest=path.join(dir,'manifest.json'),m={...opts,src:src.hash,rules:src.rules,ai:src.ai}
 fs.mkdirSync(path.join(dir,'probes'),{recursive:true})
 if(fs.existsSync(dest))assert.deepEqual(read(dest),m)
 else record(dest,m)
 await dispatch(new URL(import.meta.url),seeds.filter(n=>!fs.existsSync(file(n))),+cpu||2,opts,24)
 const blocks=seeds.map(n=>read(file(n)).rows).filter(a=>a.length)
 const rows=blocks.flat(),count=f=>rows.filter(f).length
 const n=rows.length,diff=r=>r.b.win-r.a.win,delta=rows.reduce((v,r)=>v+diff(r),0)/n
 const residual=blocks.map(a=>a.reduce((v,r)=>v+diff(r)-delta,0)*blocks.length/n)
 const effect=estimate(residual.map(v=>v+delta))
 const report={n,old:count(r=>r.a.win),next:count(r=>r.b.win),gain:count(r=>diff(r)>0),loss:count(r=>diff(r)<0),
   blocked:count(r=>r.blocked),same:count(r=>r.same),hidden:count(r=>r.a.hidden||r.b.hidden),
   full:count(r=>opts.order.every(k=>r.b.deck.includes(k))),used:count(r=>r.b.cast.every(Boolean)),effect}
 record(path.join(dir,'report.json'),report)
 console.log(JSON.stringify(report))
}
