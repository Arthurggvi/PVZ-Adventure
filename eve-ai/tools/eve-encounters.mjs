// Paired policy interventions. Conditions are fixed from the natural
// pre-draft choices of the reference pair. No seed or prior match result
// is exposed to either player. No manual placement or forced ban.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {isMainThread,workerData} from 'node:worker_threads'
import {pathToFileURL} from 'node:url'
import {createHash} from 'node:crypto'
import {safe,dispatch,record,engine,load,serve,roll,agents,begin} from './eve-lab.mjs'
import {signed,estimate,offerSwap} from './eve-crossover.mjs'
import {checkGame} from './eve-check-game.mjs'
const read=f=>JSON.parse(fs.readFileSync(f))
const digest=data=>createHash('sha256').update(data).digest('hex')
export function changes(rows,index,previous,side){
 const delta=rows.map(d=>Number(d.legs[index].w===side)-Number(d.legs[previous].w===side))
 const wins=i=>rows.filter(d=>d.legs[i].w===side).length
 const gain=delta.filter(z=>z>0).length,loss=delta.filter(z=>z<0).length
 return {a:wins(previous),b:wins(index),gain,loss,interval:estimate(delta),exact:signed(gain,loss)}
}
export function compare(rows,side){
 assert(rows.length)
 const complete=rows.filter(d=>d.legs.every(r=>r.w==='p'||r.w==='z'))
 const n=rows[0].legs.length
 assert(complete.length&&n>1)
 const seen=new Set()
 for(const d of rows){
   assert.equal(d.legs.length,n)
   assert(!seen.has(d.seed));seen.add(d.seed)
 }
 const compareTo=(k,j)=>changes(complete,k,j,side)
 const arms=Array.from({length:n-1},(_,i)=>({vsFirst:compareTo(i+1,0),vsPrevious:compareTo(i+1,i)}))
 return {n:complete.length,excluded:rows.length-complete.length,side,arms}
}
async function program(){
 const [tag,first,m,cpu,tier,groups,...runs]=process.argv.slice(2)
 const cfg=isMainThread?{tag,first:+first,size:+m,tier,groups:groups.split(','),runs:runs.map(pair=>pair.split(':'))}:workerData
 const dir=safe(cfg.tag),file=seed=>path.join(dir,'trials',seed+'.json')
 const policies=new Map()
 for(const pair of cfg.runs){
   assert.equal(pair.length,2)
   for(const label of pair)if(!policies.has(label))policies.set(label,await engine(label))
 }
 const [x,y]=cfg.runs[0],ref=policies.get(x),opp=policies.get(y)
 const stamps=Object.fromEntries([...policies].map(([k,v])=>{
   assert.equal(v.RULE_VERSION,ref.RULE_VERSION)
   const file=read(path.join(safe(k),'manifest.json'))
   assert.equal(v.AI_VERSION,file.ai)
   return [k,[file.ai,file.hash]]
 }))
 if(!isMainThread){
  const verifier={...await load(x,'solo/features.js'),...await load(x,'solo/board.js')}
  serve(({seed,flip,group,tp,tz})=>{
    const legs=[]
    for(const [p,z]of cfg.runs){
      const d=roll(policies.get(p),seed,flip,{other:policies.get(z),brief:true})
      assert.equal(d.tp,tp);assert.equal(d.tz,tz)
      assert.deepEqual(d.offers,legs[0]?.offers||d.offers)
      if(d.w)checkGame(ref,d,verifier,seed)
      else assert.equal(d.end,29500)
      const {moves,offers,dp,dz,bp,bz,stats,uses,w,time,err}=d
      const at60=d.cash.find(q=>q[0]===60*ref.TICK_RATE)
      legs.push({offers,dp,dz,bp,bz,stats,uses,w,time,at60,hidden:err.length,moves:moves.length,signature:digest(JSON.stringify(moves))})
    }
    record(file(seed),{seed,flip,group,tp,tz,legs})
    return group+' '+legs.map(d=>d.w||'?').join('/')
  })
  return
 }
 assert(Number.isSafeInteger(cfg.first)&&cfg.first>0&&cfg.size>0&&Number.isSafeInteger(cfg.size))
 assert(Number.isSafeInteger(+cpu)&&+cpu>0&&cfg.runs.length>1)
 assert(['train','test','all'].includes(tier)&&new Set(groups.split(',')).size===cfg.groups.length)
 const keys=new Set([...ref.TAROTS,'any','plain','slow'])
 const match=(q,t)=>q==='any'||q==='plain'&&t!=='sun'||q==='slow'&&!['sun','star','death'].includes(t)||q===t
 const roster=cfg.groups.map(group=>{
   const [p,z]=group.split('/')
   assert(keys.has(p)&&keys.has(z))
   return {group,p,z,count:0}
 })
 const jobs=[]
 for(let seed=cfg.first;jobs.length<cfg.groups.length*cfg.size;seed++){
   assert(seed-cfg.first<cfg.groups.length*cfg.size*10000,'unreachable stratum')
   if(tier==='train'&&seed%5===0||tier==='test'&&seed%5!==0)continue
   const flip=offerSwap(seed)
   const g=begin(ref,seed,flip),b=agents(ref,seed,flip,opp)
   ref.decision(g,b.p);opp.decision(g,b.z)
   ref.advance(g,27)
   const tp=ref.decision(g,b.p).id,tz=opp.decision(g,b.z).id
   const row=roster.find(q=>q.count<cfg.size&&match(q.p,tp)&&match(q.z,tz))
   if(!row)continue
   jobs.push({seed,flip,group:row.group,tp,tz});row.count++
 }
 const hash=digest(fs.readFileSync(new URL(import.meta.url)))
 const location=path.join(dir,'manifest.json'),meta={...cfg,mode:'encounters',jobs,stamps,hash,rules:ref.RULE_VERSION}
 fs.mkdirSync(path.dirname(file(1)),{recursive:true})
 if(fs.existsSync(location))assert.deepEqual(read(location),meta)
 else record(location,meta)
 await dispatch(new URL(import.meta.url),jobs.filter(d=>!fs.existsSync(file(d.seed))),+cpu,cfg,40)
 const rows=jobs.map(d=>{
   const q=read(file(d.seed))
   for(const key of Object.keys(d))assert.equal(d[key],q[key])
   return q
 })
 const report={total:compare(rows,'p'),groups:{},hidden:0,moves:0}
 for(const d of rows)for(const r of d.legs){report.hidden+=r.hidden;report.moves+=r.moves}
 for(const group of cfg.groups){
   const a=rows.filter(d=>d.group===group),r=report.groups[group]=compare(a,'p')
   console.log(group,r.n,r.arms[0].vsPrevious.a,r.arms.map(v=>v.vsPrevious.b).join(' '))
 }
 record(path.join(dir,'report.json'),report)
 console.log(report.moves,'commands',report.hidden,'hidden',report.total.excluded,'incomplete')
}
if(!isMainThread||process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url)await program()
