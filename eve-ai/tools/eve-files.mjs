// Offline only. Change the destination of the first two legal marching
// deployments, not the unit, release tick, price or income. After each
// choice normal observations and both policies determine all later actions.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {isMainThread,workerData} from 'node:worker_threads'
import {engine,load,pairName,safe,dispatch,serve,begin,record,roll} from './eve-lab.mjs'
import {signed} from './eve-crossover.mjs'
import {replay} from './eve-audit.mjs'
const [name,cpu,cap]=process.argv.slice(2)
const tag=isMainThread?name:workerData.tag
const dir=safe(tag),read=f=>JSON.parse(fs.readFileSync(f))
const meta=read(path.join(dir,'manifest.json'))
assert.equal(meta.mode,'cross')
const rev=createHash('sha256').update(fs.readFileSync(new URL(import.meta.url))).digest('hex').slice(0,12)
const root=path.join(dir,'destinations',rev)
const fileFor=seed=>path.join(root,seed+'.json')
const pilot=await engine(tag),foe=await engine(meta.baseline)
const {ROWS,TICK_RATE:H,CARDS:C}=pilot
const attack=k=>C[k].speed>0&&!C[k].enemy&&!C[k].producer&&!C[k].economy
const limit=3*C.grave.cd
const opening=d=>d.moves.filter(([s,t,...c])=>{
  if(s!=='z'||t<d.start||t>d.start+H*limit)return false
  const a=pilot.unpack([t,...c])
  return a.kind==='play'&&attack(a.id)
}).slice(0,2).map(([s,t,...c])=>{const a=pilot.unpack([t,...c]);return [t-d.start,a.id,a.y]})
const compact=d=>({won:d.w==='z',a:opening(d),ok:d.w&&d.err.length===0,money:[30,60].map(t=>{
 const x=d.cash.find(v=>v[0]===t*H)
 return x?[x[1],x[2],x[3],x[4],x[10],x[11],x[12],x[13]]:null
})})
const variants=['split','stack','inside']
if(!isMainThread){
  const {spotError}=await load(tag,'solo/placement.js')
  const {inspect}=await load(tag,'solo/board.js'),tools={...await load(tag,'solo/features.js'),inspect}
  serve(seed=>{
    const base=read(pairName(tag,seed))[1]
    const result={base:compact(base),seed}
    for(const mode of variants){
      let first=null,count=0
      const z={...pilot,decision(g,b){
        const q=pilot.decision(g,b)
        if(q?.kind!=='play'||!attack(q.id)||count>=2||g.tick-g.start>limit*H)return q
        const wing=mode==='inside'?1:0,targets=[wing,ROWS-1-wing]
        const o=inspect(pilot.perception(g,'z'))
        const score=y=>o.rows[y].fire+o.rows[y].shield/50+o.rows[y].p.length
        const side=targets.slice().sort((a,c)=>score(a)-score(c)||Math.abs(a-q.y)-Math.abs(c-q.y))[0]
        const y=first==null?side:mode==='stack'?first:ROWS-1-first
        count++
        if(first==null)first=y
        return !spotError(g,'z',q.id,q.x,y)?{...q,y}:q
      }}
      const d=roll(foe,seed,base.flip,{other:z,brief:true})
      assert.deepEqual(d.offers,base.offers)
      const a=opening(base)[0],q=opening(d)[0]
      assert.deepEqual(a?.slice(0,2),q?.slice(0,2))
      if(d.w&&d.err.length===0)replay(foe,begin(foe,seed,base.flip),d,tools)
      result[mode]=compact(d)
    }
    record(fileFor(seed),result)
    return seed
  })
}else{
 fs.mkdirSync(root,{recursive:true})
 const seeds=Array.from({length:Math.min(+cap||meta.pairs,meta.pairs)},(_,i)=>meta.first+i)
 await dispatch(new URL(import.meta.url),seeds.filter(n=>!fs.existsSync(fileFor(n))),+cpu||5,{tag},12)
 const all=seeds.map(i=>read(fileFor(i)))
 const rows=all.filter(r=>['base',...variants].every(k=>r[k].ok))
 const count=f=>rows.filter(f).length
 const aggregate={}
 for(const k of ['base',...variants]){
  const gain=count(r=>r[k].won&&!r.base.won),loss=count(r=>!r[k].won&&r.base.won)
  const files=rows.map(r=>r[k].a.map(x=>x[2]))
  const together=rows.filter(r=>['base',...variants].every(a=>r[a].money[1]))
  const rates=together.map(r=>r[k].money[1])
  const mean=j=>Math.round(rates.reduce((s,a)=>s+a[j],0)*100/Math.max(1,rates.length))/100
  aggregate[k]={wins:count(r=>r[k].won),gain,loss,p:signed(gain,loss),
    wings:files.filter(a=>a.length===2&&Math.abs(a[0]-a[1])===ROWS-1).length,
    at60:{n:rates.length,plantSpend:mean(1),plantIncome:mean(2),targets:mean(3),zSpend:mean(5),zIncome:mean(6),carts:mean(7)}}
 }
 console.log(JSON.stringify({rev,n:rows.length,total:seeds.length,aggregate}))
 record(path.join(root,'report.json'),{rev,n:rows.length,total:seeds.length,aggregate})
}
