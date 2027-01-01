// Rebuild only the public prefix of each draft, before looking at its result.
// Save predicted legal continuations, never the actual hidden remainder.
import fs from 'node:fs'
import path from 'node:path'
import {fileURLToPath} from 'node:url'
import {isMainThread,workerData} from 'node:worker_threads'
import assert from 'node:assert/strict'
import {safe,pairName,engine,begin,dispatch,serve,record} from './eve-lab.mjs'
import {hash,read,immutable} from './eve-snapshot.mjs'
import {reserved,data} from './eve-audit.mjs'
import {RULE_VERSION} from '../shared/version.js'
import {draftTree,DRAFT_SAMPLES} from '../evaluation/draft.js'
import {draftView} from '../evaluation/draft-view.js'
import {visiblePosition} from '../solo/public-view.js'
import {positionTree,resolveTree} from '../evaluation/search.js'
import {encode,dimensions} from '../solo/equity-input.js'
import {scoreField} from '../solo/equity.js'
const file=(tag,id,ext='json')=>path.join(safe(tag),id+'.'+ext)
const code=['./eve-draft-bank.mjs','../evaluation/draft.js','../evaluation/draft-view.js','../evaluation/search.js',
  ...['equity-input','opening','public-view','composition','mentor','teacher','policy','context','random','scouting','temperament']
    .map(k=>'../solo/'+k+'.js')]
const stamp=()=>hash(code.map(f=>fs.readFileSync(new URL(f,import.meta.url),'utf8').replaceAll('\r\n','\n')).join('\0'))

function capture(e,m,value){
  const g=begin(e,m.seed,m.flip),x=[]
  let last=''
  function visible(){
    const view=draftView(g),key=JSON.stringify(view)
    if(last===key)return
    last=key
    x.push(draftTree(view,value))
  }
  visible()
  for(const [s,t,...args] of m.moves){
    if(g.phase==='ready')break
    e.advance(g,t-g.tick)
    assert(g.phase==='tarot'||g.phase==='draft')
    const cmd=e.unpack([t,...args])
    assert.equal(e.act(g,s,cmd),'')
    if(g.phase!=='ready')visible()
  }
  assert.equal(g.phase,'ready')
  assert.deepEqual(g.p.deck,m.dp)
  assert.deepEqual(g.z.deck,m.dz)
  e.advance(g,g.start-g.tick)
  assert.equal(g.phase,'battle')
  assert.equal(g.tick,m.start)
  x.push({stage:'locked',tree:positionTree(visiblePosition(g),value)})
  return {seed:m.seed,f:m.flip,y:+(m.w==='p'),x}
}

export async function bank({out,tags,split,workers}){
  assert(['calibration','development','qualification'].includes(split))
  assert(tags.length&&Number.isInteger(workers)&&workers>0)
  const rows=[],seen=new Set()
  for(const tag of tags){
    assert.equal(read(file(tag,'manifest')).rules,RULE_VERSION)
    for(const seed of data(tag)){
      if(split==='calibration'&&!reserved(seed))continue
      assert(!seen.has(seed),'duplicate draft')
      seen.add(seed)
      rows.push({tag,seed,tape:hash(fs.readFileSync(pairName(tag,seed)))})
    }
  }
  assert(rows.length)
  fs.mkdirSync(safe(out),{recursive:true})
  immutable(file(out,'bank'),{out,tags,split,rows,width:dimensions,samples:DRAFT_SAMPLES,schema:stamp(),rules:RULE_VERSION})
  await dispatch(new URL(import.meta.url),rows.filter(q=>!fs.existsSync(file(out,q.seed))),
    workers,{out,base:tags[0]},12)
  let total=0,leaves=0
  for(const {seed} of rows){
    const v=read(file(out,seed))
    total+=v.games.reduce((n,g)=>n+g.x.length,0)
    leaves+=v.n
  }
  const stats={games:rows.length*2,total,leaves}
  record(file(out,'counts'),stats)
  console.log(out,stats)
}
export function* decode(tag,models){
  const bank=read(file(tag,'bank'))
  assert.equal(bank.schema,stamp())
  assert.equal(bank.rules,RULE_VERSION)
  const evaluators=models.map(scoreField)
  const skip=new Set()
  for(const m of models){
    for(const n of m.meta.seen||[])if(bank.split!=='calibration'||!reserved(n))skip.add(n)
    for(const k of m.meta.sources||[]){
      if(!fs.existsSync(file(k,'index')))continue
      for(const q of read(file(k,'index')).files)
        if(bank.split!=='calibration'||q.split!=='calibration')skip.add(q.seed)
    }
  }
  for(const {seed,tag:source} of bank.rows){
    assert(!skip.has(seed),'cannot score a training deal')
    const {games,n,digest}=read(file(tag,seed)),bytes=fs.readFileSync(file(tag,seed,'bin'))
    assert.equal(digest,hash(bytes))
    assert.equal(bytes.length,n*dimensions*4)
    const tensor=new Float32Array(bytes.buffer,bytes.byteOffset,n*dimensions)
    const output=evaluators.map(score=>{
      assert.equal(score.width,dimensions)
      const table=Float64Array.from({length:n},(_,i)=>score.vectors(tensor.subarray(i*dimensions,(i+1)*dimensions)))
      const val=k=>k===5||k===-5?k:table[k-10]
      return games.map(g=>({...g,source,x:g.x.map(q=>{
        if(!q.tree)return {...q,leaves:q.leaves.map(val)}
        const t=q.tree,raw=val(t.raw),pay=t.pay.map(l=>l.map(r=>r.map(val)))
        return {stage:q.stage,verdict:resolveTree({...t,raw,pay})}
      })}))
    })
    for(let j=0;j<games.length;j++)yield output.map(d=>d[j])
  }
}
async function worker(){
  const {out,base}=workerData,e=await engine(base)
  serve(({tag,seed,tape})=>{
    const bytes=fs.readFileSync(pairName(tag,seed))
    assert.equal(hash(bytes),tape)
    const vectors=[],cache=new Map()
    const value=(g,o)=>{
      const card=[g.p.tarot,g.z.tarot,g.p.bans,g.z.bans,g.p.deck,g.z.deck].join('|')
      if(g.tick===g.start&&cache.has(card))return cache.get(card)
      const id=10+vectors.length
      vectors.push(encode(g,o))
      if(g.tick===g.start)cache.set(card,id)
      return id
    }
    const games=JSON.parse(bytes).map(m=>capture(e,m,value))
    const batch=new Float32Array(dimensions*vectors.length)
    for(let i=0;i<vectors.length;i++)batch.set(vectors[i],i*dimensions)
    fs.writeFileSync(file(out,seed,'bin'),batch)
    record(file(out,seed),{games,n:vectors.length,digest:hash(batch)})
    return vectors.length
  })
}
if(!isMainThread)await worker()
else if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const [out,split,workers,...tags]=process.argv.slice(2)
  await bank({out,tags,split,workers:+workers})
}
