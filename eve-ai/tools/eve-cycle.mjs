// Same legal BP, then allow both policies to react to the new reload.
// Test battle-only impact separately from the price / CD effect on bans.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {isMainThread,workerData} from 'node:worker_threads'
import {safe,engine,pairName,load,dispatch,serve,roll,record} from './eve-lab.mjs'
import {checkGame} from './eve-check-game.mjs'
import {data} from './eve-audit.mjs'
const [tag,source,cpu,field,card,...values]=process.argv.slice(2)
const cfg=isMainThread?{tag,source,card,field,values:values.map(Number)}:workerData
const read=f=>JSON.parse(fs.readFileSync(f)),dir=safe(cfg.tag)
const at=seed=>path.join(dir,'runs',seed+'.json')
const e=await engine(cfg.source),c=e.CARDS[cfg.card],s=c.side,prior=c[cfg.field]
assert(['cost','cd'].includes(cfg.field)&&e.PICKS[s].includes(cfg.card))
assert(Number.isFinite(prior)&&cfg.values.every(t=>t>0&&Number.isFinite(t)))
const eligible=d=>d['d'+s].includes(cfg.card)
const summarize=d=>{
 const paid=d.profile.filter(r=>r[1]===s&&r[2]===cfg.card)
 return {win:+(d.w===s),plant:+(d.w==='p'),t:d.time,plays:paid.length,bill:paid.reduce((n,r)=>n+r[3],0),
  first:paid.length?(paid[0][0]-d.start)/e.TICK_RATE:null,hidden:d.err.length}
}
if(!isMainThread){
 const tools={...await load(cfg.source,'solo/features.js'),...await load(cfg.source,'solo/board.js')}
 serve(seed=>{
  const matches=read(pairName(cfg.source,seed)).filter(eligible)
  const trials=matches.map(old=>{
   assert(old.w)
   checkGame(e,old,tools,seed)
   const prefix=old.profile.find(r=>r[1]===s&&r[2]===cfg.card)
   const changed=cfg.values.map(fee=>{
    try{
     const d=roll(e,seed,old.flip,{brief:true,ready(){c[cfg.field]=fee}})
     for(const k of ['start','offers','tp','tz','bp','bz','dp','dz'])assert.deepEqual(d[k],old[k])
     if(cfg.field==='cd'){
       const stop=prefix?.[0]??old.end
       // If the policy accounts for future reload, the first purchase can
       // change. Record the split rather than forcing an illegal imitation.
       d.common=d.moves.findIndex((r,i)=>String(r)!==String(old.moves[i]))
       d.preview=d.common>=0&&d.moves[d.common][1]<=stop
     }
     if(!d.w){assert.equal(d.err.length,0);return null}
     checkGame(e,d,tools,seed)
     const after=summarize(d)
     return {...after,preview:d.preview}
    }finally{c[cfg.field]=prior}
   })
   return {seed,flip:old.flip,tp:old.tp,tz:old.tz,ice:old.dz.includes('icecar'),before:summarize(old),changed}
  })
  record(at(seed),trials)
  return trials.length
 })
}else{
 const m=read(path.join(safe(cfg.source),'manifest.json'))
 assert.equal(m.mode,'full-3v3')
 const seeds=data(cfg.source).filter(n=>read(pairName(cfg.source,n)).some(eligible))
 const hash=createHash('sha256').update(fs.readFileSync(new URL(import.meta.url))).digest('hex')
 const meta={...cfg,hash,ai:m.ai,rules:m.rules,seeds,prior}
 const file=path.join(dir,'manifest.json')
 if(fs.existsSync(file))assert.deepEqual(read(file),meta)
 else{
   fs.mkdirSync(path.join(dir,'runs'),{recursive:true})
   record(file,meta)
 }
 await dispatch(new URL(import.meta.url),seeds.filter(n=>!fs.existsSync(at(n))),+cpu,cfg,25)
 const all=seeds.flatMap(n=>read(at(n)))
 const excluded=[...new Set(all.filter(r=>r.changed.includes(null)).map(r=>r.seed))]
 const kept=all.filter(r=>!excluded.includes(r.seed))
 const sum=xs=>xs.reduce((a,b)=>a+b,0),out={attempts:all.length,kept:kept.length,excluded}
 function diff(q,j){
  const xs=q.map(d=>d.before),ys=q.map(d=>d.changed[j]),n=q.length
  const vals=ys.map((r,i)=>r.win-xs[i].win),avg=sum(vals)/n
  const delta=new Map()
  q.forEach((r,i)=>delta.set(r.seed,(delta.get(r.seed)||0)+vals[i]-avg))
  const m=delta.size
  const se=m>1?Math.sqrt(sum([...delta.values()].map(v=>v*v))*m/(m-1))/n:null
  const totals=rs=>Object.fromEntries(['win','plays','bill','hidden','preview'].map(k=>[k,sum(rs.map(a=>+(a[k]||0)))]))
  return {n,m,prior,value:cfg.values[j],old:totals(xs),after:totals(ys),
   up:vals.filter(v=>v>0).length,down:vals.filter(v=>v<0).length,
   pp:se==null?null:[avg,avg-1.96*se,avg+1.96*se].map(v=>+(v*100).toFixed(1))}
 }
 for(const [key,rows] of Object.entries({all:kept,ice:kept.filter(r=>r.ice),dry:kept.filter(r=>!r.ice),death:kept.filter(r=>r['t'+s]==='death'),sun:kept.filter(r=>r['t'+s]==='sun')})){
  if(!rows.length)continue
  out[key]=cfg.values.map((n,j)=>diff(rows,j))
  for(const v of out[key])console.log(key,v.value,v.n,v.old.win,v.after.win,v.pp,'paid',v.old.plays,v.after.plays,v.after.preview)
 }
 record(path.join(dir,'effect.json'),out)
 console.log('retained',kept.length,all.length)
}