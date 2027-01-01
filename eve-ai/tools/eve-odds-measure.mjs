// Replay legal calibration / test decisions, NEVER command the actual sides.
// One uniformly offset sample per interval; the result is not an input.
// Both alternatives of a seed always remain together.
import fs from 'node:fs'
import assert from 'node:assert/strict'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {isMainThread,workerData} from 'node:worker_threads'
import {engine,safe,record,begin,pairName,dispatch,serve} from './eve-lab.mjs'
import {data,reserved} from './eve-audit.mjs'
import {investigate,scoreField} from '../evaluation/search.js'
import {visiblePosition} from '../evaluation/observe.js'
const read=f=>JSON.parse(fs.readFileSync(f))
const at=(out,k)=>path.join(safe(out),k+'.json')
if(isMainThread){
 const [out,study,split,period,cpu,...tags]=process.argv.slice(2)
 assert(['calibration','test'].includes(split)&&tags.length&&Number(period)>=1)
 const net=read(path.join(safe(study),'ensemble.json')),jobs=[],used=new Set()
 const blocked=new Set()
 for(const tag of net.meta.sources){
    const m=read(path.join(safe(tag),'index.json'))
    for(const f of m.files)if(f.split==='train')blocked.add(f.seed)
 }
 const fingerprint=createHash('sha256').update(JSON.stringify(net))
 for(const f of ['eve-odds-measure.mjs','../solo/equity-input.js','../evaluation/search.js','../solo/equity.js','../solo/public-view.js','../solo/field-infer.js'])fingerprint.update(fs.readFileSync(new URL(f,import.meta.url)))
 const meta={out,study,split,period:+period,tags,rules:net.meta.rules,digest:fingerprint.digest('hex')}
 for(const tag of tags){
   const cfg=read(path.join(safe(tag),'manifest.json'))
   assert.equal(cfg.rules,meta.rules)
   for(const seed of data(tag)){
     if(split==='calibration'&&!reserved(seed))continue
     assert(!blocked.has(seed)&&!used.has(seed),'reused deal')
     used.add(seed)
     jobs.push({tag,seed})
   }
 }
 fs.mkdirSync(safe(out),{recursive:true})
 const file=at(out,'manifest')
 if(fs.existsSync(file))assert.deepEqual(read(file),meta)
 else record(file,meta)
 await dispatch(new URL(import.meta.url),jobs.filter(q=>!fs.existsSync(at(out,q.seed))),+cpu,meta,25)
 const games=jobs.flatMap(q=>read(at(out,q.seed)))
 const n=games.reduce((a,g)=>a+g.x.length,0)
 record(at(out,'data'),{meta,games})
 console.log('done',used.size,'seeds',games.length,'games',n,'positions')
}else{
 const {out,study,period,tags}=workerData
 const e=await engine(tags[0]),value=scoreField(read(path.join(safe(study),'ensemble.json')))
 serve(({tag,seed})=>{
  const pair=read(pairName(tag,seed))
  const games=pair.map(d=>{
    const g=begin(e,seed,d.flip),x=[]
    const offset=((Math.imul(seed,314159)+d.flip*11)>>>0)%period
    let j=0
    while(g.phase!=='over'&&g.tick<29500){
      while(d.moves[j]?.[1]===g.tick){
        const [s,...q]=d.moves[j++]
        assert.equal(e.act(g,s,e.unpack(q)),'')
      }
      if(g.phase==='battle'&&(g.tick-g.start)%(period*e.TICK_RATE)===offset*e.TICK_RATE){
        const view=visiblePosition(g),v=investigate(view,value)
        const ledger=(g.p.stat.earned-g.z.stat.earned)/(g.p.stat.earned+g.z.stat.earned+100)
        x.push({...v,ledger})
      }
      e.advance(g)
    }
    assert.equal(g.winner,d.w)
    assert.equal(j,d.moves.length)
    return {seed,f:d.flip,x,y:+(d.w==='p')}
  })
  record(at(out,seed),games)
 })
}