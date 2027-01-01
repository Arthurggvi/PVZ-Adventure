// Independent, synthetic-only test of the review engine.
// Freeze the public verdict before any continuation. A legal change is
// made only at the already scheduled action. Both players continue normally.
import fs from 'node:fs'
import {createHash} from 'node:crypto'
import path from 'node:path'
import {fileURLToPath} from 'node:url'
import {isMainThread,workerData} from 'node:worker_threads'
import assert from 'node:assert/strict'
import {engine,dispatch,record,serve,safe} from './eve-lab.mjs'
import {collect,resume,verify} from './eve-resume.mjs'
import {visiblePosition} from '../evaluation/observe.js'
import {review} from '../evaluation/review.js'
import {scoreField} from '../evaluation/search.js'
import {position} from '../evaluation/position.js'
import {AI_VERSION} from '../solo/version.js'
import {RULE_VERSION} from '../shared/version.js'

const read=file=>JSON.parse(fs.readFileSync(file))
const positive=g=>g==='brilliant'||g==='good'
const severe=g=>g==='blunder'||g==='brilliant'||g==='miss'
const average=list=>list.reduce((a,b)=>a+b,0)/list.length
function difference(v,q){
  const list=v.samples.map((p,i)=>p-q.samples[i])
  return average(list)-(Math.max(...list)-Math.min(...list))*.25
}
export function contrast(result){
  const [actual,wait,...rest]=result.comparison
  const fav=positive(result.grade)
  let other=wait
  if(!fav)for(const q of rest)if(difference(q,actual)>difference(other,actual))other=q
  return {positive:fav,margin:fav?difference(actual,other):difference(other,actual),other:other.move}
}
function pick(marks,cap){
  const chosen=[]
  // No future labels or winning side in this sampling rule. Include one
  // judgment in each direction where available, then the largest margins.
  marks.sort((a,b)=>Number(severe(b.key.grade))-Number(severe(a.key.grade))||b.key.margin-a.key.margin||a.i-b.i)
  for(const positive of [true,false]){
    const q=marks.find(m=>m.key.positive===positive)
    if(q&&chosen.length<cap)chosen.push(q)
  }
  for(const m of marks){
    if(chosen.length>=cap)break
    if(chosen.every(x=>x!==m&&Math.abs(m.tick-x.tick)>140))chosen.push(m)
  }
  return chosen
}
// Refuse to append probes from other evaluators to an interrupted run.
function analysisId(){
  const dir=new URL('../evaluation/',import.meta.url)
  const hash=createHash('sha256')
  for(const file of fs.readdirSync(dir).filter(f=>f.endsWith('.js')).sort())
    hash.update(file+'\0').update(fs.readFileSync(new URL(file,dir),'utf8').replaceAll('\r\n','\n'))
  for(const file of ['./eve-review-study.mjs','./eve-resume.mjs','../solo/equity.js','../solo/public-view.js',
    '../solo/equity-input.js','../solo/equity-calibration.js','../solo/position.js','../solo/field-infer.js'])
    hash.update(file+'\0').update(fs.readFileSync(new URL(file,import.meta.url),'utf8').replaceAll('\r\n','\n'))
  return hash.digest('hex')
}
const value=scoreField(position)
export function study(e,seed,flip,cap=3){
  assert.equal(RULE_VERSION,e.RULE_VERSION)
  const gradeCount={},time=[]
  let skipped=0,commands=0
  const {original,marks}=collect(e,seed,flip,({g,side,cmd})=>{
    if(!side||!cmd)return
    commands++
    const now=performance.now()
    const r=review(visiblePosition(g),side,cmd,value,position.calibration,true)
    time.push(performance.now()-now)
    if(!r){skipped++;return}
    const {grade}=r
    gradeCount[grade]=(gradeCount[grade]||0)+1
    if(grade==='normal'||grade==='inaccurate')return
    const k=contrast(r)
    if(!k.positive&&!(k.margin>0))return
    return {side,grade,cmd:{...cmd},horizon:r.horizon,...k}
  })
  const probes=[]
  for(const mark of pick(marks,cap)){
    const base=verify(mark,original)
    const answer=resume(mark,mark.key.other)
    const {side,other}=mark.key
    if(other&&!answer.err.some(([s,,op])=>s===side&&op[0]===mark.tick)){
      assert.deepEqual(answer.moves[0],[side,...e.pack(mark.tick,other)])
    }
    const legal=!original.err.length&&!answer.err.length&&['p','z'].includes(base.w)&&['p','z'].includes(answer.w)
    const delta=legal?(Number(base.w===side)-Number(answer.w===side))*(mark.key.positive?1:-1):null
    const directed=result=>result.end>mark.tick+mark.key.horizon?0:result.w===side?1:-1
    const near=legal?Math.sign(directed(base)-directed(answer))*(mark.key.positive?1:-1):null
    probes.push({...mark.key,at:(mark.tick-original.start)/e.TICK_RATE,legal,delta,near,
      actual:base.w,alternate:answer.w,order:mark.index,errors:answer.err.length})
  }
  time.sort((a,b)=>a-b)
  return {seed,flip,commands,skipped,err:original.err.length,w:original.w,gradeCount,probes,
     cpu:[.5,.95].map(k=>Math.round(time[Math.floor(k*time.length)]||0))}
}
export function summarize(list){
  const sum=f=>list.reduce((n,v)=>n+f(v),0)
  const grades={},table={},side={}
  const total={agree:0,opposite:0,same:0,excluded:0}
  const immediate={agree:0,opposite:0,undecided:0,excluded:0}
  function tally(obj,id,key){obj[id]??={agree:0,opposite:0,same:0,excluded:0};obj[id][key]++}
  for(const d of list){
    for(const [key,n] of Object.entries(d.gradeCount))grades[key]=(grades[key]||0)+n
    for(const row of d.probes){
      const key=!row.legal?'excluded':row.delta>0?'agree':row.delta<0?'opposite':'same'
      tally(table,row.grade,key);tally(side,row.side,key);total[key]++
      immediate[!row.legal?'excluded':row.near>0?'agree':row.near<0?'opposite':'undecided']++
    }
  }
  return {games:list.length,actions:sum(x=>x.commands),skipped:sum(x=>x.skipped),errors:sum(x=>x.err),grades,immediate,total,table,side}
}
async function main(){
  if(!isMainThread){
    const e=await engine(null)
    serve(({seed,flip,file})=>{
      const out=study(e,seed,flip,workerData.cap)
      record(file,out)
      return [out.commands,out.skipped,out.probes.length,out.cpu.join('/')+'ms'].join(' ')
    })
    return
  }
  const [out,first='40960000',pairs='4',threads='2',n='3']=process.argv.slice(2)
  const cap=Number(n)
  for(const v of [first,pairs,threads,n])assert(Number.isSafeInteger(+v)&&+v>0)
  const dir=safe(out)
  assert(+first+(+pairs)<=1e9)
  const meta={task:'review-v2',analysis:analysisId(),first:+first,pairs:+pairs,cap,ai:AI_VERSION,rules:RULE_VERSION}
  fs.mkdirSync(dir,{recursive:true})
  const manifest=path.join(dir,'manifest.json')
  if(fs.existsSync(manifest))assert.deepEqual(read(manifest),meta)
  else record(manifest,meta)
  const tasks=[]
  for(let i=0;i<+pairs;i++)for(const flip of [0,1]){
    const seed=+first+i
    tasks.push({seed,flip,file:path.join(dir,seed+'-'+flip+'.json')})
  }
  const jobs=tasks.filter(v=>!fs.existsSync(v.file))
  if(jobs.length)await dispatch(new URL(import.meta.url),jobs,+threads,{cap},4)
  const report=summarize(tasks.map(q=>{
    const v=read(q.file)
    assert.equal(v.seed,q.seed);assert.equal(v.flip,q.flip)
    assert.equal(Object.values(v.gradeCount).reduce((a,b)=>a+b,0)+v.skipped,v.commands)
    return v
  }))
  record(path.join(dir,'totals.json'),report)
  console.log(JSON.stringify(report))
}
if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url))await main()
