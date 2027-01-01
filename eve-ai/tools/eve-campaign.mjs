// Offline paired policy experiments. No access to community recordings.
// The base match must have passed the full replay gate. Match the opening
// AND the command prefix before coaching; measure only terminal results.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {isMainThread,workerData} from 'node:worker_threads'
import {engine,safe,serve,load,dispatch,record,roll,pairName} from './eve-lab.mjs'
import {data,reserved} from './eve-audit.mjs'

const target=(dst,seed,flip,side,phase,mode)=>path.join(safe(dst),[seed,flip,side,phase,mode].join('-')+'.json')
if(isMainThread){
  const [out,tag,branch,workers='4',count='all',sides='pz',which='all',start='0',sweep='sample']=process.argv.slice(2)
  const source=await engine(tag),policy=await engine(branch)
  assert.equal(source.RULE_VERSION,policy.RULE_VERSION)
  const {periods,goals}=await load(branch,'solo/campaign.js')
  const orders=which==='all'?goals:which.split(',')
  const seeds=data(tag).filter(k=>!reserved(k))
  const tasks=[]
  const meta={tag,branch,rules:source.RULE_VERSION,control:source.AI_VERSION,study:policy.AI_VERSION}
  const dir=safe(out),info=path.join(dir,'manifest.json')
  if(fs.existsSync(info))assert.deepEqual(JSON.parse(fs.readFileSync(info)),meta)
  else {fs.mkdirSync(dir,{recursive:true});record(info,meta)}
  for(const [i,seed] of seeds.entries()){
    if(i<+start||i>=+start+(count==='all'?seeds.length:+count))continue
    const pair=JSON.parse(fs.readFileSync(pairName(tag,seed)))
    for(const side of sides)for(const d of pair){
      assert.equal(d.seed,seed)
      const phases=sweep==='all'?periods.map((_,j)=>j):sweep==='sample'?[(i+d.flip)%periods.length]:[+sweep]
      for(const phase of phases){
        if(d.end-d.start<=periods[phase])continue
        for(const mode of orders){
          assert(goals.includes(mode))
          if(!fs.existsSync(target(out,seed,d.flip,side,phase,mode)))
            tasks.push({seed,flip:d.flip,side,phase,mode})
        }
      }
    }
  }
  console.log(meta,'runs',tasks.length)
  await dispatch(new URL(import.meta.url),tasks,+workers,{...meta,out},48)
}else{
  const {tag,branch,out}=workerData
  const policy=await engine(branch),source=await engine(tag)
  const {outlook,periods}=await load(branch,'solo/campaign.js')
  serve(o=>{
    const {seed,flip,side,phase,mode}=o
    const before=JSON.parse(fs.readFileSync(pairName(tag,seed)))[flip]
    let when=Infinity,x,policyState
    const f=(g,s,j)=>{
      if(phase!==j)return // Keep the released policy intact outside the trial period.
      assert.equal(side,s)
      when=g.tick;x=outlook(g,s)
      assert(x.every(Number.isFinite))
      return mode
    }
    const run=roll(side==='p'?policy:source,seed,flip,{brief:true,other:side==='z'?policy:source,ready(g,d,brains){
      policyState=brains[side]
      policyState.instruct=f
    }})
    assert.deepEqual([run.dp,run.dz,run.tp,run.tz],[before.dp,before.dz,before.tp,before.tz])
    assert.deepEqual(run.moves.filter(m=>m[1]<when),before.moves.filter(m=>m[1]<when))
    const stop=before.start+(periods[phase+1]??Infinity)
    const changed=run.moves.findIndex((q,i)=>JSON.stringify(q)!==JSON.stringify(before.moves[i]))
    const modified=changed!==-1||before.moves.length!==run.moves.length
    if(!modified)assert.equal(run.w,before.w)
    const paid=run.profile.filter(q=>q[1]===side&&q[0]>=when&&q[0]<stop)
    const report={...o,when:when-before.start,x,w:run.w,old:before.w,modified,errors:run.err.length,
      first:changed>=0?run.moves[changed][1]-before.start:null,time:run.time,prior:before.time,plays:paid.length,
      actions:policyState.course?.phase===phase?policyState.course.orders||0:null}
    record(target(out,seed,flip,side,phase,mode),report)
    return [side,phase,mode,modified?before.w+'>'+run.w:'same'].join(' ')
  })
}
