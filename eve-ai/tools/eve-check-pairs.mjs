// Evaluation gate. A visible error is a failure; a hidden landing collision
// is an actual match outcome. Also report sensitivity if we drop that pair.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {workerData,isMainThread} from 'node:worker_threads'
import {engine,safe,load,record,serve,dispatch,pairName} from './eve-lab.mjs'
import {checkGame} from './eve-check-game.mjs'
import {estimate,offerSwap} from './eve-crossover.mjs'
const file=(tag,seed)=>path.join(safe(tag),'checked',seed+'.json')
const read=p=>JSON.parse(fs.readFileSync(p))
if(isMainThread){
  const [tag,cpu]=process.argv.slice(2),dir=safe(tag),m=read(path.join(dir,'manifest.json'))
  assert(m.mode==='cross'&&m.pairs>0)
  fs.mkdirSync(path.join(dir,'checked'),{recursive:true})
  const seeds=Array.from({length:m.pairs},(_,i)=>m.first+i)
  await dispatch(new URL(import.meta.url),seeds,Number(cpu)||6,{tag,task:'compare',version:m.version},120)
  const all=seeds.map(s=>read(file(tag,s)))
  const score=read(path.join(dir,'cross.json'))
  const count=a=>a.map(g=>g.points/2)
  const sensitivity=estimate(count(all.filter(g=>!g.hidden)))
  const primary=estimate(count(all))
  assert.equal(primary.mean,score.mean)
  assert.equal(score.rejected.length,all.length-sensitivity.n)
  const byOrder=[0,1].map(s=>estimate(count(all.filter(v=>v.even===s))))
  const totals={primary,sensitivity,byOrder,hidden:all.reduce((p,v)=>p+v.hidden,0),moves:all.reduce((p,v)=>p+v.moves,0)}
  record(path.join(dir,'checked.json'),totals)
  console.log(totals)
}else{
  const {tag}=workerData,e=await engine(tag)
  const tools={...await load(tag,'solo/features.js'),...await load(tag,'solo/board.js')}
  serve(seed=>{
    const D=read(pairName(tag,seed))
    assert.equal(D.length,2)
    assert.deepEqual(D[0].offers,D[1].offers)
    assert.equal(D[0].flip,D[1].flip)
    assert.equal(D[0].flip,offerSwap(seed,workerData.version))
    let hidden=0,moves=0
    for(const d of D){
      hidden+=checkGame(e,d,tools,seed)
      moves+=d.moves.length
    }
    record(file(tag,seed),{even:(seed+D[0].flip)%2,points:Number(D[0].w==='p')+Number(D[1].w==='z'),moves,hidden})
    return 'verified'
  })
}
