// Replay frozen legal matches. One file per seed including all its deals,
// alternate tarot choices and every time slice. Splits never separate them.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {isMainThread,workerData} from 'node:worker_threads'
import {engine,begin,pairName,safe,record,dispatch,serve} from './eve-lab.mjs'
import {data,reserved} from './eve-audit.mjs'
import {visiblePosition} from '../evaluation/observe.js'
import {encode,dimensions,local,shared,scale} from '../evaluation/input.js'
import {RULE_VERSION} from '../shared/version.js'

const root=(dst,seed)=>path.join(safe(dst),String(seed))
const read=f=>JSON.parse(fs.readFileSync(f))
const width=dimensions+4
if(isMainThread){
  const [dst,tag,cpu,...args]=process.argv.slice(2)
  const dir=safe(dst),config=read(path.join(safe(tag),'manifest.json'))
  assert.equal(config.rules,RULE_VERSION)
  const join=args.includes('--choices'),test=args.includes('--test')
  const src=createHash('sha256')
  for(const id of ['../solo/public-view.js','../solo/equity-input.js','../solo/formation.js','../solo/scouting.js',
    '../solo/board.js','../solo/features.js','../solo/lanes.js','../solo/window.js','../solo/finance.js',
    '../solo/harvest.js','../solo/perception.js','eve-odds-pack.mjs'])src.update(fs.readFileSync(new URL(id,import.meta.url),'utf8').replaceAll('\r\n','\n'))
  const meta={schema:src.digest('hex'),rules:config.rules,source:config.ai,tag,join,test,width,scale,shared,local,rows:5}
  const cfg=path.join(dir,'meta.json')
  if(fs.existsSync(cfg))assert.deepEqual(read(cfg),meta)
  else {fs.mkdirSync(dir,{recursive:true});record(cfg,meta)}
  const jobs=data(tag).map(seed=>({seed,extra:[]}))
  if(join){
    const book=read(path.join(safe(tag),'choice-evidence.json'))
    assert.equal(book.rules,RULE_VERSION)
    const menu=new Map(jobs.map(q=>[q.seed,q.extra]))
    for(const file of fs.readdirSync(path.join(safe(tag),'redeal')).sort()){
      const seed=Number(file.split('-').at(-2))
      assert(!reserved(seed)&&menu.has(seed))
      menu.get(seed).push(file)
    }
  }
  await dispatch(new URL(import.meta.url),jobs.filter(q=>!fs.existsSync(root(dst,q.seed)+'.json')),+cpu,{dst,tag,test},48)
  const files=jobs.map(q=>read(root(dst,q.seed)+'.json'))
  record(path.join(dir,'index.json'),{...meta,files})
  for(const [id,a]of Object.entries(Object.groupBy(files,q=>q.split))){
    console.log(id,a.length,a.reduce((n,v)=>n+v.labels.length,0),'games',a.reduce((n,v)=>n+v.size,0),'positions')
  }
}else{
  const {dst,tag,test}=workerData,e=await engine(tag)
  serve(({seed,extra})=>{
    const matches=read(pairName(tag,seed))
    const alternates=extra.map(f=>read(path.join(safe(tag),'redeal',f))).filter(a=>!a.errors&&a.w)
    const all=[...matches,...alternates]
    const labels=[],features=[]
    let size=0
    for(const [index,m]of all.entries()){
      const g=begin(e,seed,m.flip),beginAt=size
      let j=0
      while(g.phase!=='over'&&g.tick<29500){
        while(m.moves[j]?.[1]===g.tick){
          const [s,...raw]=m.moves[j++]
          assert.equal(e.act(g,s,e.unpack(raw)),'')
        }
        if(g.phase==='battle'&&(g.tick-g.start)%(5*e.TICK_RATE)===0){
          const v=visiblePosition(g),x=encode(v)
          features.push(index,(g.tick-g.start)/e.TICK_RATE,+(m.w==='p'),+!!m.to)
          for(const a of x)features.push(Math.round(Math.max(-31,Math.min(31,a))*scale))
          size++
        }
        e.advance(g)
      }
      assert.equal(j,m.moves.length);assert.equal(g.winner,m.w)
      assert(size>beginAt)
      labels.push([m.flip,m.w,size-beginAt])
    }
    assert.equal(features.length,width*size)
    const a=Int16Array.from(features)
    fs.writeFileSync(root(dst,seed)+'.bin',a)
    record(root(dst,seed)+'.json',{seed,labels,size,split:test?'test':reserved(seed)?'calibration':'train'})
  })
}
