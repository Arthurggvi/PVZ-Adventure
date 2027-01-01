// Compare what a frozen policy actually did with unobserved alternatives
// scored at the same decision time. No final label is available to selection.
import fs from 'node:fs'
import path from 'node:path'
import {isMainThread,workerData} from 'node:worker_threads'
import {createHash} from 'node:crypto'
import {fileURLToPath} from 'node:url'
import assert from 'node:assert/strict'
import {engine,load,safe,record,dispatch,serve} from './eve-lab.mjs'
import {collect,resume,verify} from './eve-resume.mjs'
import {position} from '../evaluation/position.js'
import {scoreField} from '../evaluation/search.js'
import {review} from '../evaluation/review.js'
import {RULE_VERSION} from '../shared/version.js'

const read=f=>JSON.parse(fs.readFileSync(f))
const mean=a=>a.length?a.reduce((x,v)=>x+v,0)/a.length:null
function margin(q,act){
  const v=q.samples.map((p,i)=>p-act.samples[i])
  return mean(v)-.25*(Math.max(...v)-Math.min(...v))
}
export function choice(r){
  const [act,...other]=r.comparison
  const best=other.reduce((a,b)=>margin(a,act)>=margin(b,act)?a:b)
  const regret=Math.max(0,margin(best,act))
  assert(Math.abs(regret-r.loss)<1e-9)
  const gain=r.comparison.filter(q=>q.mean>act.mean+1e-6).length
  return {grade:r.grade,regret,gap:r.best-act.mean,rank:gain+1,n:r.comparison.length,
    assigned:act.mean,other:best.move,alt:best.mean}
}
const period=t=>t<180?0:t<420?1:t<540?2:3
export function investigateMatch(e,net,seed,flip,interval,limit){
  const value=scoreField(net),steps=[],probes=[],done=new Set()
  let skipped=0
  const {original,marks}=collect(e,seed,flip,({g,side,cmd})=>{
    if(!cmd||!side)return
    const at=(g.tick-g.start)/e.TICK_RATE
    // Pick the first available command after a deterministic offset.
    // No selection based on the winner, eventual duration or displayed verdict.
    const offset=((seed*137+flip*29+(side==='p'?7:17))>>>0)%interval
    const bucket=Math.floor((at-offset)/interval)
    if(bucket<0||done.has(side+bucket))return
    done.add(side+bucket)
    const r=review(g,side,cmd,value,net.calibration,true)
    if(!r){skipped++;return}
    const q={side,at,kind:cmd.kind,cmd:{...cmd},...choice(r)}
    steps.push(q)
    if(q.regret>=.02&&limit)return q
  })
  if(original.err.length||!original.w)return {seed,flip,skipped,invalid:true,steps:[],probes:[]}
  const sorted=marks.sort((a,b)=>b.key.regret-a.key.regret||a.tick-b.tick)
  const keep=sorted.slice(0,limit)
  for(const m of keep){
    const {side,other,regret,at}=m.key
    const base=verify(m,original),alt=resume(m,other)
    const valid=!!alt.w&&alt.err.length===0
    if(valid&&other)assert.deepEqual(alt.moves[0],[side,...e.pack(m.tick,other)])
    probes.push({at,side,regret,valid,delta:valid?Number(alt.w===side)-Number(base.w===side):null})
  }
  return {seed,flip,skipped,w:original.w,steps,probes}
}
export function report(items){
  const all=items.flatMap(x=>x.steps),probes=items.flatMap(x=>x.probes)
  const stats=q=>q.length?{n:q.length,top:mean(q.map(v=>+(v.rank===1))),
    near:mean(q.map(v=>+(v.gap<=.02))),robust:mean(q.map(v=>+(v.regret<.02))),
    meanGap:mean(q.map(v=>v.gap)),regret:mean(q.map(v=>v.regret)),big:q.filter(v=>v.regret>=.05).length}:null
  const tally=q=>({n:q.length,better:q.filter(v=>v.delta===1).length,worse:q.filter(v=>v.delta===-1).length,
    same:q.filter(v=>v.delta===0).length,invalid:q.filter(v=>!v.valid).length})
  const sides=fn=>Object.fromEntries(['p','z'].map(s=>[s,fn(s)]))
  return {games:items.length,rejected:items.filter(x=>x.invalid).length,skipped:items.reduce((a,x)=>a+x.skipped,0),
    all:stats(all),side:sides(s=>stats(all.filter(q=>q.side===s))),phase:[0,1,2,3].map(i=>stats(all.filter(q=>period(q.at)===i))),
    probes:tally(probes),bySide:sides(s=>tally(probes.filter(q=>q.side===s)))}
}
async function binary(from){
  if(!from||from==='live')return position
  if(fs.existsSync(path.join(safe(from),'solo','position.js')))return (await load(from,'solo/position.js')).position
  if(fs.existsSync(path.join(safe(from),'position.json')))return read(path.join(safe(from),'position.json'))
  throw Error('No evaluation model '+from)
}
async function main(){
  if(!isMainThread){
    const {base,scorer,interval,limit}=workerData
    const e=await engine(base),net=await binary(scorer)
    assert.equal(e.RULE_VERSION,RULE_VERSION)
    serve(({seed,flip,file})=>{
      const data=investigateMatch(e,net,seed,flip,interval,limit)
      record(file,data);return [seed,flip,data.steps.length,data.probes.length].join(' ')
    })
    return
  }
  const [out,base,first,n,workers='4',step='35',keep='2',scorer='live']=process.argv.slice(2)
  for(const k of [first,n,workers,step])assert(Number.isSafeInteger(+k)&&+k>0)
  assert(Number.isSafeInteger(+keep)&&+keep>=0)
  const e=await engine(base),model=await binary(scorer)
  const hash=createHash('sha256').update(JSON.stringify(model))
  for(const f of [import.meta.url,'./eve-resume.mjs','../evaluation/review.js','../evaluation/classify.js','../evaluation/search.js',
    '../solo/equity-input.js','../solo/equity-calibration.js','../solo/public-view.js','../solo/equity.js','../solo/field-infer.js'])
    hash.update(fs.readFileSync(new URL(f,import.meta.url),'utf8').replaceAll('\r\n','\n'))
  const study={base,scorer,first:+first,n:+n,interval:+step,limit:+keep,rules:RULE_VERSION,ai:e.AI_VERSION,signature:hash.digest('hex')}
  const dir=safe(out),meta=path.join(dir,'manifest.json')
  fs.mkdirSync(dir,{recursive:true})
  if(fs.existsSync(meta))assert.deepEqual(read(meta),study)
  else record(meta,study)
  const jobs=Array.from({length:2*+n},(_,i)=>{
    const seed=+first+Math.floor(i/2),flip=i%2
    return {seed,flip,file:path.join(dir,seed+'-'+flip+'.json')}
  })
  await dispatch(new URL(import.meta.url),jobs.filter(x=>!fs.existsSync(x.file)),+workers,study,10)
  const rows=jobs.map(j=>{const a=read(j.file);assert.equal(a.seed,j.seed);assert.equal(a.flip,j.flip);return a})
  const data=report(rows);record(path.join(dir,'summary.json'),data)
  console.log(JSON.stringify(data))
}
if(!isMainThread||process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url))await main()
