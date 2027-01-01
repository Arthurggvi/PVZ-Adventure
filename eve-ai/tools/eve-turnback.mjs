// Offline intervention study. Choose a fixed distance from the end or a
// fixed battle time. Select a real decision, replace just one action, and
// let both controllers revise their plans until the true end. The recovered
// decision record must first match the original competition exactly.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {isMainThread,workerData} from 'node:worker_threads'
import {engine,load,pairName,safe,record,serve,dispatch} from './eve-lab.mjs'
import {verified} from './eve-audit.mjs'
import {collect,resume,verify} from './eve-resume.mjs'
import {offerSwap} from './eve-crossover.mjs'
const [tag,source,actor,subset,clocks,limit,cpu,mode='loss',bucket='all',count='4']=process.argv.slice(2)
const cfg=isMainThread?{tag,source,actor,subset,at:clocks.split(',').map(Number),limit:+limit,mode,bucket,count:+count}:workerData
const e=await engine(cfg.source),s=cfg.actor,other=e.others(s)
const {inspect}=await load(cfg.source,'solo/board.js')
const {describe,axes}=await load(cfg.source,'solo/action-features.js')
const read=file=>JSON.parse(fs.readFileSync(file))
const {hash,ai,rules,mode:format}=read(path.join(safe(cfg.source),'manifest.json'))
assert(format==='full-3v3'&&ai===e.AI_VERSION&&rules===e.RULE_VERSION)
const root=safe(cfg.tag),file=s=>path.join(root,'deals',s+'.json')
const sides={p:0,z:1}
function clockset(row){
 const out=new Map()
 for(const t of cfg.at){
   const target=t>=0?row.start+e.TICK_RATE*t:row.end+e.TICK_RATE*t
   if(target<row.start||target>=row.end)continue
   let near=-1,min=Infinity
   for(const [j,[actor,when,kind]] of row.moves.entries()){
     if(actor!==s||when<row.start||![3,7].includes(kind)||out.has(j))continue
     const diff=Math.abs(when-target)
     if(diff<min&&diff<=7.5*e.TICK_RATE){min=diff;near=j}
   }
   if(near>=0)out.set(near,t)
 }
 return out
}
const key=cmd=>cmd?JSON.stringify(e.pack(0,cmd)):'wait'
function options(view,o,cmd,menus){
 const seen=new Set(),choices=[]
 const add=(order,label)=>{
   const name=key(order)
   if(choices.length>cfg.count||seen.has(name))return
   seen.add(name)
   if(order&&e.act(structuredClone(view),s,structuredClone(order)))return
   const vector=describe(e,view,s,o,order)
   assert(vector.length===axes.length&&vector.every(Number.isFinite))
   const i=menus.findIndex(m=>key(m.cmd)===name)
   choices.push({cmd:order,label,rank:i,score:i>=0?menus[i].score:null,vector})
 }
 add(cmd,'original')
 assert.equal(choices.length,1)
 const moves=menus.filter(m=>['play','skill'].includes(m.cmd.kind)).map(a=>a.cmd)
 // Test a different expenditure, a different square or piece, then hold.
 const strongest=moves.find(c=>key(c)!==key(cmd))
 if(strongest)add(strongest,'next')
 for(const same of [false,true]){
   for(const c of moves){
     if(c.kind!==cmd.kind||key(c)===key(cmd)||(c.kind==='skill'?c.sign===cmd.sign:c.id===cmd.id)!==same)continue
     if(!seen.has(key(c))){add(c,same?'square':'alternative');break}
   }
 }
 add(null,'hold')
 for(const c of moves)if(c.kind!==cmd.kind)add(c,'switch')
 for(const c of moves)add(c,'other')
 return choices
}
const result=(r,side)=>({
  w:r.w,end:r.end,hidden:r.err.length,spent:r.stats[sides[side]][1],
  objectives:r.stats[sides[side]][3],responses:r.moves.filter(m=>m[0]!==side).length,
  moves:r.moves.length,visits:r.visits[sides[side]]
})
function paired(seed,flip){
 const d=read(pairName(cfg.source,seed))[flip],keys=clockset(d)
 assert(keys.size)
 const {original,marks}=collect(e,seed,flip,({g,side,cmd,menus,i})=>{
    if(side!==s||!keys.has(i))return
    const v=e.perception(g,s),o=inspect(v)
    const choices=options(v,o,cmd,menus)
    return {requested:keys.get(i),tick:g.tick-g.start,balance:v[s].money,
      flags:o.rows.filter(r=>r.flag).length,holes:o.holes,threat:o.threat,finish:o.finish,
      choices}
 })
 for(const k of ['moves','err','stats','uses','w','end','visits'])assert.deepEqual(original[k],d[k])
 assert.equal(marks.length,keys.size)
 const points=[]
 for(const mark of marks){
   const {choices,...facts}=mark.key,control=verify(mark,d)
   const arms=choices.map(({cmd,...meta},i)=>{
      const trial=i?resume(mark,cmd):control
      return {...meta,order:cmd?e.pack(0,cmd):null,...result(trial,s)}
   })
   points.push({...facts,index:mark.i,arms})
 }
 return {seed,flip,w:d.w,tp:d.tp,tz:d.tz,ticks:d.end-d.start,points}
}

function summary(rows){
 const all=rows.flatMap(d=>d.points)
 const count=(list,pred)=>list.filter(pred).length
 const groups={}
 for(const t of ['any',...cfg.at]){
   const points=all.filter(p=>t==='any'||p.requested===t)
   const wins=p=>p.arms.filter(a=>a.w===s&&!a.hidden).length
   const opportunities=points.filter(p=>p.arms[0].w!==s)
   const variants=points.flatMap(p=>p.arms.slice(1))
   const flipped=opportunities.filter(p=>wins(p)>0)
   groups[t]={
     decisions:points.length,trials:variants.length,unresolved:count(variants,a=>!a.w),
     hidden:count(variants,a=>a.hidden>0),lost:opportunities.length,flipped:flipped.length,
     held:count(flipped,p=>p.arms.some(a=>a.label==='hold'&&a.w===s&&!a.hidden)),
     preserved:count(points,p=>p.arms[0].w===s&&wins(p)>1)
   }
 }
 const rescued=rows.filter(d=>d.w!==s&&d.points.some(p=>p.arms.some(a=>a.w===s&&!a.hidden)))
 return {games:rows.length,opportunities:count(rows,d=>d.w!==s),rescued:rescued.length,groups}
}
if(!isMainThread){
 serve(({seed,flip})=>{
   const d=paired(seed,flip)
   record(file(seed),d)
   return seed+' '+summary([d]).rescued
 })
}else{
 assert(['loss','win','all'].includes(mode)&&s in sides)
 assert(['train','validation'].includes(cfg.subset))
 assert(cfg.at.length&&new Set(cfg.at).size===cfg.at.length&&cfg.at.every(Number.isFinite))
 assert(Number.isSafeInteger(cfg.count)&&cfg.count>=1&&cfg.count<=12)
 assert(Number.isSafeInteger(cfg.limit)&&cfg.limit>0&&+cpu>0)
 const seeds=new Set(),jobs=[],choices=new Map()
 for(const d of verified(source,cfg.subset)){
    if(d.err.length||!d.w||cfg.mode!=='all'&&(d.w===s)!==(cfg.mode==='win'))continue
    const t=d['t'+s]
    if(bucket==='fragile'?['sun','star','death'].includes(t):bucket!=='all'&&t!==bucket)continue
    if(!clockset(d).size)continue
    const q=choices.get(d.seed)
    if(q&&d.flip!==offerSwap(d.seed))continue
    choices.set(d.seed,{seed:d.seed,flip:d.flip})
 }
 for(const [seed,j] of choices){
    assert(!seeds.has(seed));seeds.add(seed)
    jobs.push(j)
    if(jobs.length>=cfg.limit)break
 }
 assert(jobs.length)
 const code=createHash('sha256')
 for(const f of ['resume','turnback','lab'])code.update(fs.readFileSync(new URL('./eve-'+f+'.mjs',import.meta.url)))
 const manifest={...cfg,ai,rules,hash,axes,version:code.digest('hex'),eligible:choices.size,jobs}
 const index=path.join(root,'manifest.json')
 fs.mkdirSync(path.join(root,'deals'),{recursive:true})
 if(fs.existsSync(index))assert.deepEqual(read(index),manifest)
 else record(index,manifest)
 await dispatch(new URL(import.meta.url),jobs.filter(d=>!fs.existsSync(file(d.seed))),+cpu,cfg,10)
 const rows=jobs.map(({seed,flip})=>{
   const d=read(file(seed))
   assert(d.seed===seed&&d.flip===flip)
   return d
 })
 const report=summary(rows)
 record(path.join(root,'report.json'),report)
 console.log(JSON.stringify(report))
}
