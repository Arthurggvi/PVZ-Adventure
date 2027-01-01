// Build aggregate trajectory evidence from an accepted synthetic corpus.
// Both orientations, all moments, and every future outcome of a seed share
// its partition. Do not fit on the reserved fifth.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {isMainThread,workerData} from 'node:worker_threads'
import {safe,engine,load,begin,dispatch,record,serve,pairName} from './eve-lab.mjs'
import {data,reserved} from './eve-audit.mjs'
import {observeLandmark,times,columns} from './eve-landmarks.mjs'
const fname=(out,k)=>path.join(safe(out),k+'.json')
const read=f=>JSON.parse(fs.readFileSync(f))
if(isMainThread){
  const [out,cpu,...tags]=process.argv.slice(2)
  assert(tags.length)
  const dir=safe(out),set=new Set(),jobs=[],control=await engine(tags[0])
  for(const tag of tags){
    const m=await engine(tag)
    assert.equal(m.AI_VERSION,control.AI_VERSION)
    assert.equal(m.RULE_VERSION,control.RULE_VERSION)
    for(const seed of data(tag)){
      assert(!set.has(seed));set.add(seed)
      jobs.push({tag,seed})
    }
  }
  const meta={rules:control.RULE_VERSION,ai:control.AI_VERSION,tags,columns,times}
  fs.mkdirSync(dir,{recursive:true})
  const file=path.join(dir,'manifest.json')
  if(fs.existsSync(file))assert.deepEqual(read(file),meta)
  else record(file,meta)
  await dispatch(new URL(import.meta.url),jobs.filter(q=>!fs.existsSync(fname(out,q.seed))),+cpu,{out,tags},64)
  const rows=jobs.flatMap(q=>read(fname(out,q.seed)))
  record(path.join(dir,'data.json'),{meta,rows})
  console.log('matches',rows.length,'reserved',rows.filter(q=>reserved(q.seed)).length)
}else{
  const {out,tags}=workerData,e=await engine(tags[0]),{inspect}=await load(tags[0],'solo/board.js')
  serve(({tag,seed})=>{
    const matches=read(pairName(tag,seed))
    const result=matches.map(d=>{
      const g=begin(e,seed,d.flip),points=[]
      let i=0
      while(g.tick<d.end){
        if(g.phase==='battle'&&g.tick-g.start===times[points.length]*e.TICK_RATE)
          points.push(observeLandmark(e,inspect,g,points.at(-1)))
        while(i<d.moves.length&&d.moves[i][1]===g.tick){
          const [s,...raw]=d.moves[i++]
          assert.equal(e.act(g,s,e.unpack(raw)),'')
        }
        e.advance(g)
      }
      assert.equal(i,d.moves.length)
      assert.equal(g.winner,d.w)
      return {seed,flip:d.flip,w:d.w,end:d.time,points}
    })
    record(fname(out,seed),result)
  })
}
