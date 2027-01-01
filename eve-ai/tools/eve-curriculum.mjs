// Generate lawful off-policy openings and continue with identical combat
// strength. Human commands, hidden reserves and result labels play no part
// in deciding the draft. The base actor is immutable.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {fileURLToPath} from 'node:url'
import {isMainThread,workerData} from 'node:worker_threads'
import {engine,load,roll,safe,record,dispatch,serve,pairName} from './eve-lab.mjs'
import {replica,immutable,hash,fingerprint} from './eve-snapshot.mjs'

export function style(index,flip){
  const pair=[['plain','narrow'],['narrow','plain'],['narrow','tree'],['plain','tree'],
    ['tempo','control'],['power','tempo'],['control','power'],['spread','spread']]
  const k=index%pair.length
  return flip?pair[k].slice().reverse():pair[k].slice()
}
export function bias(style,a){
  const cheap=1/(1+a.setup/100)
  if(style==='tempo')return (a.tempo+a.firstCast+cheap)*12
  if(style==='power')return (a.siege+a.capacity+1-cheap)*12
  if(style==='control')return (a.stop+a.repeat+a.breach)*12
  return 0
}
function roster(e,opening,scout,id){
  if(id==='tree')return e
  const level=id==='narrow'?2:1
  return {...e,player:(side,_,key)=>e.player(side,level,key),
    decision(g,b){
      if(g.phase==='ready'||g.phase==='battle')b.level=3
      const cmd=e.decision(g,b)
      if(!cmd||cmd.kind!=='pick'||id==='plain'||id==='narrow')return cmd
      const v=e.perception(g,b.side)
      const q=opening(v,b.side,level,b.roll)
      if(!q.length)return cmd
      const top=q.slice(0,id==='spread'?9:6)
      if(id==='spread')return {kind:'pick',id:top[Math.floor(b.roll()*top.length)].id}
      const score=k=>k.score+bias(id,scout[k.id])
      top.sort((a,b)=>score(b)-score(a))
      return {kind:'pick',id:top[0].id}
    }}
}
async function worker(){
  const {tag,first}=workerData
  const e=await engine(tag)
  const {opening}=await load(tag,'solo/opening.js')
  const {scout}=await load(tag,'solo/scouting.js')
  serve(seed=>{
    const result=[0,1].map(f=>{
      const [p,z]=style(seed-first,f).map(k=>roster(e,opening,scout,k))
      return roll(p,seed,f,{other:z,brief:true})
    })
    record(pairName(tag,seed),result)
    return result.map(r=>r.w).join('/')
  })
}
export async function generateCurriculum(tag,base,first,pairs,workers){
  const dir=safe(tag)
  assert(tag!==base)
  for(const k of [first,pairs,workers])assert(Number.isSafeInteger(k)&&k>0)
  const ref=replica(base),manifest=path.join(dir,'manifest.json')
  const code=hash(fs.readFileSync(fileURLToPath(import.meta.url),'utf8').replaceAll('\r\n','\n'))
  const config={...ref,tag,base,mode:'draft-styles',first,pairs,code,hash:ref.digest}
  if(!fs.existsSync(manifest)){
    fs.mkdirSync(path.join(dir,'pairs'),{recursive:true})
    for(const k of ['solo','shared','package.json'])fs.cpSync(path.join(safe(base),k),path.join(dir,k),{recursive:true})
  }
  immutable(manifest,config)
  assert.equal(fingerprint(tag),ref.digest)
  const todo=Array.from({length:pairs},(_,i)=>first+i).filter(seed=>!fs.existsSync(pairName(tag,seed)))
  await dispatch(new URL(import.meta.url),todo,workers,{tag,first},10)
}
if(!isMainThread)await worker()
else if(process.argv[1]&&fileURLToPath(import.meta.url)===path.resolve(process.argv[1])){
  const [tag,base,first,pairs,workers]=process.argv.slice(2)
  await generateCurriculum(tag,base,+first,+pairs,+workers)
}
