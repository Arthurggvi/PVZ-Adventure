// Only complete alternative sets from the exact same control are eligible.
// The manifest is public-checkpoint metadata, never private player input.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {safe,load,record} from './eve-lab.mjs'
import {reserved,data} from './eve-audit.mjs'
import {validate,learn,objectives} from './eve-campaign-fit.mjs'
import {fileURLToPath} from 'node:url'
const read=p=>JSON.parse(fs.readFileSync(p))
export async function loadTraining(tags){
  const grouped=new Map(),sources=new Map(),missing=[]
  let meta,signature
  for(const tag of tags){
    const dir=safe(tag)
    const cfg=read(path.join(dir,'manifest.json'))
    const {rules,control,study}=cfg
    const signaturePart={rules,control,study}
    if(!meta){
      meta=signaturePart
      const {periods,goals}=await load(cfg.branch,'solo/campaign.js')
      assert.deepEqual(goals,objectives)
      signature={periods,goals}
    }
    assert.deepEqual(meta,signaturePart)
    const accepted=new Set(data(cfg.tag))
    for(const file of fs.readdirSync(dir).sort()){
      if(!/^\d+-\d-[pz]-\d-\w+\.json$/.test(file))continue
      const v=read(path.join(dir,file)),{seed,side,flip,phase,mode}=v
      assert(accepted.has(seed)&&!reserved(seed)&&objectives.includes(mode))
      const key=[seed,side,flip,phase].join('/')
      if(sources.has(key))assert.equal(sources.get(key),tag)
      sources.set(key,tag)
      if(!grouped.has(key))grouped.set(key,new Map())
      const set=grouped.get(key)
      assert(!set.has(mode))
      set.set(mode,v)
    }
  }
  const rows=[]
  for(const [key,set] of grouped){
    const sample=objectives.map(id=>set.get(id))
    if(sample.some(v=>!v?.x||v.errors||!['p','z'].includes(v.w))){missing.push(key);continue}
    const {side,seed,flip,phase,when,old,x}=sample[0]
    const end=signature.periods[phase+1]??Infinity
    assert(when>=signature.periods[phase]&&when<end&&['p','z'].includes(old))
    assert(x.every(Number.isFinite))
    for(const v of sample)assert.deepEqual([v.when,v.old,v.x],[when,old,x])
    rows.push({side,seed,flip,phase,x,win:+(old===side),y:sample.map(q=>+(q.w===side)-Number(old===side))})
  }
  return {meta,signature,rows,skipped:missing.length}
}
export function train({meta,signature,rows,skipped}){
  const used=new Set()
  for(const v of rows){
    const id=[v.seed,v.flip,v.side,v.phase].join('/')
    assert(!reserved(v.seed)&&!used.has(id)&&v.y.length===objectives.length)
    assert(v.win===0||v.win===1)
    assert(v.y.every(z=>v.win+z===0||v.win+z===1))
    assert(v.x.every(Number.isFinite))
    used.add(id)
  }
  const report={},weights={}
  for(const s of ['p','z'])for(let j=0;j<signature.periods.length;j++){
    const a=rows.filter(v=>v.side===s&&v.phase===j),id=s+j
    const result=report[id]=validate(a)
    // Seat and phase are selected before any new held-out games. The
    // resulting checkpoint still has to pass an independent full-match test.
    if(result.gain>result.loss&&result.up>result.down)weights[id]=learn(a)
  }
  return {...meta,...signature,complete:rows.length,skipped,report,weights}
}
if(process.argv[1]&&fileURLToPath(import.meta.url)===path.resolve(process.argv[1])){
  const [dest,...tags]=process.argv.slice(2)
  const samples=await loadTraining(tags),out=train(samples)
  console.log(out.complete,out.skipped,JSON.stringify(out.report))
  const dir=safe(dest)
  fs.mkdirSync(dir,{recursive:true})
  record(path.join(dir,'input.json'),samples)
  record(path.join(dir,'model.json'),out)
  const {rules,weights}=out
  fs.writeFileSync(path.join(dir,'campaign-model.js'),
    '// Terminal win deltas. Eight leave-group-out fits per deployed objective.\nexport const checkpoint='+JSON.stringify({rules,weights})+'\n')
}
