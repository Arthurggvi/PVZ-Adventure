// Compare the current root shortlist with the same policy minus preservation
// of separated files. Archives, draft, latency, scores and rules stay fixed.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {isMainThread,workerData} from 'node:worker_threads'
import {engine,load,pairName,safe,begin,roll,dispatch,serve,record} from './eve-lab.mjs'
import {replay} from './eve-audit.mjs'
import {signed} from './eve-crossover.mjs'
const [arg,workers,count]=process.argv.slice(2)
const tag=isMainThread?arg:workerData.tag
const read=f=>JSON.parse(fs.readFileSync(f))
const home=safe(tag),cfg=read(path.join(home,'manifest.json'))
assert.equal(cfg.mode,'cross')
const digest=createHash('sha256').update(fs.readFileSync(new URL(import.meta.url))).update(cfg.hash).digest('hex').slice(0,10)
const clone=tag+'-trim-'+digest,dir=safe(clone),file=s=>path.join(dir,'trace',s+'.json')
const original=fs.readFileSync(path.join(home,'solo','rollout.js'),'utf8')
const marker="if(side==='z'&&!urgent&&work<21)screenFiles(actions,edges)"
assert.equal(original.split(marker).length,2)
const changed=original.replace(marker,"if(side==='z'&&!urgent&&work<21){const n=edges.length;if(!b.withoutFiles)screenFiles(actions,edges);b.recordRoots?.(g,actions,edges,n)}")
if(isMainThread){
  if(!fs.existsSync(dir)){
    fs.mkdirSync(path.join(dir,'trace'),{recursive:true})
    for(const a of ['shared','solo','package.json'])fs.cpSync(path.join(home,a),path.join(dir,a),{recursive:true})
    fs.writeFileSync(path.join(dir,'solo','rollout.js'),changed)
  }
  assert.equal(fs.readFileSync(path.join(dir,'solo','rollout.js'),'utf8'),changed)
  const n=+count||cfg.pairs
  assert(Number.isInteger(n)&&n>0&&n<=cfg.pairs)
  const jobs=Array.from({length:n},(_,i)=>cfg.first+i)
  assert(jobs.every(j=>fs.existsSync(pairName(tag,j))))
  await dispatch(new URL(import.meta.url),jobs.filter(j=>!fs.existsSync(file(j))),+workers||4,{tag},32)
  const all=jobs.map(j=>read(file(j))),rows=all.filter(q=>q.accepted)
  const sum=f=>rows.reduce((n,r)=>n+Number(f(r)),0)
  const gain=sum(r=>r.ours&&!r.trim),loss=sum(r=>!r.ours&&r.trim)
  const report={tag,total:n,pairs:rows.length,gain,loss,p:signed(gain,loss),ours:sum(r=>r.ours),trim:sum(r=>r.trim),
    changed:sum(r=>r.changed),gamesWithExtra:sum(r=>r.added>0),usedByAgent:sum(r=>r.used>0),
    selectedExtra:sum(r=>r.used),added:sum(r=>r.added),before:sum(r=>r.before),
    counts:sum(r=>r.counts),offered:sum(r=>r.offered)}
  record(path.join(home,'prune.json'),report)
  console.log(JSON.stringify(report))
}else{
  const ai=await engine(clone),p=await engine(cfg.baseline)
  assert.equal(ai.AI_VERSION,cfg.ai)
  const tools={...await load(tag,'solo/board.js'),...await load(tag,'solo/features.js')}
  serve(seed=>{
    const d=read(pairName(tag,seed))[1]
    const stats={seed,added:0,used:0,offered:0,before:0,counts:0,ours:d.w==='z'}
    let saved=[]
    const run=withoutFiles=>roll(p,seed,d.flip,{brief:true,other:{...ai,decision(g,b){
      saved=[]
      b.withoutFiles=withoutFiles
      b.recordRoots=(g,actions,edges,n)=>{
        if(withoutFiles||!actions.some(v=>v.file))return
        stats.counts++;stats.offered+=actions.length;stats.before+=n
        saved=edges.slice(n).map(a=>a.cmd)
        stats.added+=saved.length
      }
      const cmd=ai.decision(g,b)
      if(cmd&&saved.some(c=>c===cmd||c.kind===cmd.kind&&c.id===cmd.id&&c.x===cmd.x&&c.y===cmd.y))stats.used++
      return cmd
    }}})
    const observed=run(false)
    assert.deepEqual(observed.moves,d.moves)
    assert.equal(observed.w,d.w)
    const trimmed=stats.added?run(true):observed
    assert.deepEqual(trimmed.offers,d.offers)
    assert.deepEqual(trimmed.dp,d.dp);assert.deepEqual(trimmed.dz,d.dz)
    stats.trim=trimmed.w==='z'
    stats.changed=JSON.stringify(trimmed.moves)!==JSON.stringify(d.moves)
    stats.accepted=!!(d.w&&trimmed.w&&!d.err.length&&!trimmed.err.length)
    if(stats.accepted)replay(p,begin(p,seed,d.flip),trimmed,tools)
    record(file(seed),stats)
    return stats.added+'/'+stats.used
  })
}
