// Alternative legal BP styles. Each game uses equal combat policy on the
// two seats. No identity or bot strength becomes a value-model feature.
import {isMainThread,workerData} from 'node:worker_threads'
import {engine,safe,record,roll,pairName,dispatch,serve} from './eve-lab.mjs'
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
if(isMainThread){
  const [tag,base,first,n,cpu]=process.argv.slice(2)
  const dir=safe(tag),file=path.join(dir,'manifest.json'),p=JSON.parse(fs.readFileSync(path.join(safe(base),'manifest.json')))
  const config={tag,mode:'odds',base,hash:p.hash,ai:p.ai,rules:p.rules,first:+first,pairs:+n}
  if(fs.existsSync(file))assert.deepEqual(config,JSON.parse(fs.readFileSync(file)))
  else{
    fs.mkdirSync(path.join(dir,'pairs'),{recursive:true})
    for(const key of ['solo','shared','package.json'])fs.cpSync(path.join(safe(base),key),path.join(dir,key),{recursive:true})
    record(file,config)
  }
  await dispatch(new URL(import.meta.url),Array.from({length:+n},(_,i)=>i+Number(first)).filter(k=>!fs.existsSync(pairName(tag,k))),+cpu,{tag},30)
}else{
  const {tag}=workerData,e=await engine(tag)
  serve(seed=>{
    const mix=(bp,combat)=>({...e,player:(s,level,key)=>e.player(s,bp,key),decision(g,b){
      if(g.phase==='ready'||g.phase==='battle')b.level=combat
      return e.decision(g,b)
    }})
    const pair=[0,1].map(f=>{
      const both=seed%3===0
      const bot=mix(1+(seed+f)%2,both?2:3),peer=mix(1+(seed+1-f)%2,both?2:3)
      return roll(bot,seed,f,{other:peer,brief:true})
    })
    record(pairName(tag,seed),pair)
    return pair.map(q=>q.w+Math.round(q.time)+'s').join(' ')
  })
}