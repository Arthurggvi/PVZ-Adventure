// Cache the public network inputs of the exact browser search, including
// its terminal outcomes. No model chooses which future observations to keep.
// Fit and comparison can now share the expensive forward simulations.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {isMainThread,workerData} from 'node:worker_threads'
import {fileURLToPath} from 'node:url'
import {RULE_VERSION} from '../shared/version.js'
import {positionTree,resolveTree} from '../evaluation/search.js'
import {visiblePosition} from '../solo/public-view.js'
import {encode,scale,shared,local,dimensions,baseShared,baseLocal} from '../solo/equity-input.js'
import {scoreField} from '../solo/equity.js'
import {safe,pairName,engine,begin,dispatch,serve,record} from './eve-lab.mjs'
import {data,reserved} from './eve-audit.mjs'
import {immutable,hash,read} from './eve-snapshot.mjs'

const file=(tag,key)=>path.join(safe(tag),key+'.json')
const tensor=(tag,seed)=>path.join(safe(tag),seed+'.bin')
const text=p=>fs.readFileSync(new URL(p,import.meta.url),'utf8').replaceAll('\r\n','\n')
const source=()=>hash(['../evaluation/search.js','../solo/equity-input.js','../solo/public-view.js',
  '../solo/board.js','../solo/formation.js','../solo/features.js','../solo/perception.js','../solo/rollout.js',
  '../solo/options.js','../solo/director.js','./eve-treebank.mjs'].map(text).join('\0'))
function capture(e,seed,m,period,features){
  const g=begin(e,seed,m.flip),x=[]
  const offset=((Math.imul(seed,314159)+m.flip*11)>>>0)%period
  const value=(view,o)=>{
    const a=encode(view,o)
    const key=features.length/dimensions+10
    for(const v of a)features.push(Math.round(Math.max(-31,Math.min(31,v))*scale))
    return key
  }
  let j=0
  while(g.phase!=='over'&&g.tick<29500){
    while(m.moves[j]?.[1]===g.tick){
      const [s,...op]=m.moves[j++]
      assert.equal(e.act(g,s,e.unpack(op)),'')
    }
    if(g.phase==='battle'&&(g.tick-g.start)%(period*e.TICK_RATE)===offset*e.TICK_RATE){
      const v=visiblePosition(g)
      const ledger=(v.p.stat.earned-v.z.stat.earned)/(v.p.stat.earned+v.z.stat.earned+100)
      x.push({...positionTree(v,value),ledger})
    }
    e.advance(g)
  }
  assert.equal(j,m.moves.length)
  assert.equal(m.w,g.winner)
  return {seed,f:m.flip,y:+(m.w==='p'),x}
}
export async function bank({out,tags,split,period=15,workers=4}){
  assert(['calibration','development','qualification'].includes(split))
  assert(Number.isInteger(period)&&period>0&&Number.isInteger(workers)&&workers>0&&tags.length)
  const rows=[],seeds=new Set()
  for(const tag of tags){
    const cfg=read(file(tag,'manifest'))
    assert.equal(cfg.rules,RULE_VERSION)
    for(const seed of data(tag)){
      if(split==='calibration'&&!reserved(seed))continue
      assert(!seeds.has(seed),'overlapping deals')
      seeds.add(seed)
      rows.push({tag,seed,tape:hash(fs.readFileSync(pairName(tag,seed)))})
    }
  }
  assert(seeds.size)
  fs.mkdirSync(safe(out),{recursive:true})
  const meta={out,tags,split,period,rules:RULE_VERSION,schema:source(),width:dimensions,scale,rows}
  immutable(file(out,'bank'),meta)
  await dispatch(new URL(import.meta.url),rows.filter(({seed})=>!fs.existsSync(file(out,seed))),
    workers,{out,period,base:tags[0]},20)
  let total=0,leaves=0
  for(const {seed} of rows){
    const v=read(file(out,seed))
    for(const g of v.games)total+=g.x.length
    leaves+=v.n
  }
  const counts={games:2*rows.length,total,leaves}
  record(file(out,'counts'),counts)
  console.log(out,counts)
}
export function mapTree(tree,fn){
  const value=k=>k===5||k===-5?k:fn(k-10)
  const raw=value(tree.raw)
  const pay=tree.pay.map(line=>line.map(row=>row.map(value)))
  return {...resolveTree({...tree,raw,pay}),ledger:tree.ledger}
}
export function* decode(out,models){
  const meta=read(file(out,'bank'))
  assert.equal(meta.rules,RULE_VERSION)
  assert.equal(meta.schema,source())
  const judges=models.map(scoreField)
  const seen=new Set()
  for(const network of models){
    for(const id of network.meta.seen||[])if(meta.split!=='calibration'||!reserved(id))seen.add(id)
    for(const tag of network.meta.sources||[]){
      if(!fs.existsSync(file(tag,'index')))continue
      for(const v of read(file(tag,'index')).files)
        if(meta.split!=='calibration'||v.split!=='calibration')seen.add(v.seed)
    }
  }
  for(const {seed} of meta.rows){
    assert(!seen.has(seed),'in-sample evaluation')
    const {games,digest,n}=read(file(out,seed)),bytes=fs.readFileSync(tensor(out,seed))
    assert.equal(hash(bytes),digest)
    const x=new Int16Array(bytes.buffer,bytes.byteOffset,bytes.byteLength/2)
    assert.equal(x.length,n*dimensions)
    const v=new Float64Array(dimensions),old=new Float64Array(baseShared+baseLocal*5)
    const predictions=judges.map(()=>new Float64Array(n))
    const spread=judges.map(()=>new Float64Array(n))
    for(let i=0;i<n;i++){
      for(let k=0;k<v.length;k++)v[k]=x[i*dimensions+k]/scale
      if(judges.some(q=>q.width!==v.length)){
        old.set(v.subarray(0,baseShared))
        for(let y=0;y<5;y++)old.set(v.subarray(shared+y*local,shared+y*local+baseLocal),baseShared+y*baseLocal)
      }
      for(let j=0;j<judges.length;j++){
        const opinions=[]
        const raw=judges[j].vectors(judges[j].width===v.length?v:old,opinions)
        predictions[j][i]=raw
        spread[j][i]=Math.sqrt(opinions.reduce((s,p)=>s+(p-raw)**2,0)/opinions.length)
      }
    }
    for(const g of games){
      yield judges.map((_,j)=>({...g,x:g.x.map(q=>({
        ...mapTree(q,i=>predictions[j][i]),spread:spread[j][q.raw-10]}))}))
    }
  }
}
async function worker(){
  const {out,period,base}=workerData,e=await engine(base)
  serve(({tag,seed,tape})=>{
    const source=fs.readFileSync(pairName(tag,seed))
    assert.equal(hash(source),tape)
    const features=[],games=JSON.parse(source).map(m=>capture(e,seed,m,period,features))
    const bytes=Int16Array.from(features)
    const n=features.length/dimensions
    fs.writeFileSync(tensor(out,seed),bytes)
    record(file(out,seed),{games,digest:hash(bytes),n})
    return n
  })
}
if(!isMainThread)await worker()
else if(process.argv[1]&&fileURLToPath(import.meta.url)===path.resolve(process.argv[1])){
  const [out,split,period,workers,...tags]=process.argv.slice(2)
  await bank({out,split,period:Number(period),workers:Number(workers),tags})
}
