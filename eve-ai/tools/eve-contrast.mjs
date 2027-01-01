// Estimate value at the first decision that actually changes. All arms inherit
// the same public position and opponent beliefs. Follow both cases with the
// reference agent so the sole intervention is the proposed action, not a
// different downstream policy. The seed, not the number of playouts, is n.
import assert from 'node:assert/strict'
import path from 'node:path'
import fs from 'node:fs'
import {isMainThread,workerData} from 'node:worker_threads'
import {engine,begin,load,safe,dispatch,record,serve,pairName} from './eve-lab.mjs'
import {continueGame,context,code} from './eve-forks-core.mjs'
import {estimate} from './eve-crossover.mjs'

const [tag,source,side,reference,challenger,cpu,style='grave',samples=3]=process.argv.slice(2)
const cfg=isMainThread?{tag,source,side,reference,challenger,style,samples:+samples}:workerData
const dir=safe(cfg.tag),file=seed=>path.join(dir,'probes',seed+'.json')
const read=p=>JSON.parse(fs.readFileSync(p,'utf8'))
const a=await engine(cfg.reference),b=await engine(cfg.challenger)
assert(a.RULE_VERSION===b.RULE_VERSION)
const meta=read(path.join(safe(cfg.source),'manifest.json'))
assert.equal(meta.rules,a.RULE_VERSION)
if(!isMainThread){
 const s=cfg.side,foe=a.others(s)
 const env={actor:a,rival:a,sim:a}
 for(const f of ['board','rollout','value','options','placement'])Object.assign(env,await load(cfg.reference,'solo/'+f+'.js'))
 function admit(g,cmd){
   if(cfg.style==='grave')return g.p.stat.broken===a.GOAL-1&&cmd.id===a.BASE.z
   if(cfg.style==='piece')return cmd.kind==='skill'&&g.p.stat.broken>=1
   if(cfg.style==='opening')return g.tick-g.start<=40*a.TICK_RATE
   if(cfg.style==='any')return true
   return cmd.id===cfg.style
 }
 function firstChange(d){
   if(!d.w||cfg.style==='grave'&&d.stats[0][3]<a.GOAL-1)return {checked:0}
   const g=begin(a,d.seed,d.flip),histories={p:{},z:{}}
   let checked=0
   for(const [who,t,...tape] of d.moves){
     const cmd=a.unpack([t,...tape])
     a.advance(g,t-g.tick)
     if(who===s&&g.phase==='battle'&&admit(g,cmd)){
       checked++
       const key=(Math.imul(d.seed,31337)+t)>>>0
       const view=a.perception(g,s)
       const options=[a,b].map(p=>p.decision(view,context(p,s,t,key,histories[s])))
       if(code(options[0])!==code(options[1])){
         const paired=[]
         for(let j=0;j<cfg.samples;j++){
           const seed=(key+Math.imul(j,6711247))>>>0,mode=['auto','guard','rush'][j%3]
           const base=a.samplePosition(view,s,seed)
           const pair=options.map(c=>continueGame(env,base,s,c,seed,mode,60*a.TICK_RATE,{habits:histories}))
           if(pair.some(r=>r.invalid))continue
           paired.push(pair)
         }
         return {at:t-g.start,checked,options,paired,flip:d.flip}
       }
     }
     a.observe(g,who,cmd,histories[a.others(who)])
     assert.equal(a.act(g,who,cmd),'')
   }
   return {checked}
 }
 serve(seed=>{
   const records=read(pairName(cfg.source,seed))
   const pairs=records.map(firstChange)
   record(file(seed),{seed,pairs})
   return String(pairs.filter(p=>p.paired).length)
 })
}else{
  const settings={...cfg,ai:a.AI_VERSION,next:b.AI_VERSION,rules:a.RULE_VERSION}
  const target=path.join(dir,'manifest.json')
  fs.mkdirSync(path.join(dir,'probes'),{recursive:true})
  if(fs.existsSync(target))assert.deepEqual(read(target),settings);else record(target,settings)
  const seeds=Array.from({length:meta.pairs},(_,i)=>i+meta.first)
  await dispatch(new URL(import.meta.url),seeds.filter(i=>!fs.existsSync(file(i))),Number(cpu)||2,cfg,60)
  const all=seeds.map(v=>read(file(v)).pairs)
  const count=all.flat().reduce((v,r)=>v+r.checked,0)
  const eligible=all.flat().filter(p=>p.checked>0)
  const paired=all.map(z=>z.flatMap(x=>x.paired||[])).filter(t=>t.length)
  const m=paired.flat(),total=m.length
  const avg=z=>z.reduce((a,b)=>a+b,0)/z.length
  const score=fn=>estimate(paired.map(g=>avg(g.map(([x,y])=>fn(y)-fn(x)))))
  const result={checked:count,eligible:eligible.length,changed:eligible.filter(p=>p.paired).length,seeds:paired.length,total,
    wins:[0,1].map(i=>m.filter(r=>r[i].result>0).length),open:[0,1].map(i=>m.filter(r=>!r[i].result).length),
    winDelta:score(v=>+(v.result>0)),utilityDelta:score(v=>v.score)}
  record(path.join(dir,'report.json'),result)
  console.log(JSON.stringify(result))
}
