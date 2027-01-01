// Local experiment API. It can train, resume and compare generations. It
// cannot promote weights to production. Keep the final test outside this run.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import {fileURLToPath} from 'node:url'
import {spawn} from 'node:child_process'
import {record,safe} from './eve-lab.mjs'
import {snapshot,replica,immutable,hash,read} from './eve-snapshot.mjs'
import {fitStatic,compareStatic,readModel} from './eve-metrics.mjs'
import {calibrationHands,withOpening} from './eve-opening-fit.mjs'
import {generate} from './eve-population.mjs'
import {play} from './eve-arena.mjs'
import {RULE_VERSION} from '../shared/version.js'

const directory=fileURLToPath(new URL('../',import.meta.url))
const profiles=['steady','reply','horizon','recovery']
const positive=(x,k)=>{assert(Number.isSafeInteger(x)&&x>0,k);return x}
const nonnegative=(x,k)=>{assert(Number.isSafeInteger(x)&&x>=0,k);return x}
const unique=list=>[...new Set(list)]
const average=a=>a.reduce((s,x)=>s+x,0)/a.length
const command=(exe,args)=>new Promise((resolve,reject)=>{
  const p=spawn(exe,args,{cwd:directory,shell:false,windowsHide:true,stdio:'inherit'})
  p.once('error',reject)
  p.once('exit',(code,why)=>code===0?resolve():reject(Error(args[0]+' exited '+(why||code))))
})
async function parallel(list,width,work){
  const tasks=list.slice()
  const jobs=Array.from({length:Math.min(list.length,width)},async()=>{
    while(tasks.length)await work(tasks.shift())
  })
  const end=await Promise.allSettled(jobs)
  for(const j of end)if(j.status==='rejected')throw j.reason
}
export function configuration(input={}){
  const options={name:'matrix',branches:4,generations:2,first:71000003,workers:Math.min(6,os.availableParallelism()),
    parallel:1,epochs:24,train:48,refill:24,development:24,pairs:6,corrections:2,futures:1,
    cpu:false,root:'',fixed:[],sources:[],validation:[],parents:[],...input}
  assert(/^[A-Za-z0-9_-]{1,24}$/.test(options.name))
  for(const k of ['branches','generations','first','workers','parallel','epochs','pairs'])positive(options[k],k)
  for(const k of ['train','refill','development','corrections'])nonnegative(options[k],k)
  for(const k of ['fixed','sources','validation','parents']){
    assert(Array.isArray(options[k])&&unique(options[k]).length===options[k].length,k)
    for(const tag of options[k])safe(tag)
  }
  if(options.root)safe(options.root)
  assert(options.branches>=2&&options.branches<=profiles.length&&options.parallel<=options.branches)
  positive(options.futures,'futures')
  assert(options.futures<=33)
  assert(options.epochs<=200&&options.generations<=99)
  assert(!options.train||options.train>=12,'use 12+ initial deals')
  assert(!options.refill||options.refill>=12,'use 12+ fresh deals')
  assert(options.sources.length||options.train)
  assert(options.validation.length||options.development>=12,'provide a validation pack or 12+ independent deals')
  assert(options.generations===1||options.refill,'a new generation requires fresh games')
  assert(!options.parents.length||options.parents.length<=options.branches)
  assert(options.first+options.train+options.development+(options.refill+options.pairs)*options.generations<2147483647)
  return options
}
function tailRisk(summary){
  const {p,z}=summary.error
  // Evaluate confidence as well as the number of confident forecasts. A
  // constant 50% forecast cannot win through abstention: log loss and
  // Brier retain the strong proper-score terms.
  return (p.wrong+z.wrong)/Math.max(1,summary.overall.positions)
}
export function selection(summary,result,candidates){
  const stats=candidates.map(tag=>{
    const i=result.names.indexOf(tag)
    const m=summary[tag]
    assert(i>=0&&m)
    const losses=Object.values(m.parts).map(q=>q.brier)
    const record={tag,brier:m.overall.brier,nll:m.overall.logLoss,ece:m.overall.ece,
      bad:tailRisk(m),weak:Math.max(...losses),control:result.win[i][0]??.5,
      share:result.plan.probabilities[i],reply:result.plan.response[i],
      tournament:average(result.win[i].filter(v=>v!==null))}
    // Only a small exploration preference. A separate qualification against
    // a frozen policy on new seeds is required before using a descendant.
    record.score=record.brier+.25*record.nll+.2*record.weak+.06*record.ece+.3*record.bad
    return record
  })
  stats.sort((a,b)=>a.score-b.score||a.tag.localeCompare(b.tag))
  const first=stats[0]
  const choices=stats.slice(1).filter(q=>q.score<=first.score+.012)
  const pool=choices.length?choices:stats.slice(1,2)
  pool.sort((a,b)=>b.tournament-a.tournament||b.share-a.share||a.score-b.score)
  const parents=[first.tag,pool[0].tag]
  return {parents,stats}
}
async function sample(tag,parents,first,pairs,cfg,test){
  const dst=tag+'_x'
  await generate({tag,first,pairs,parents,workers:cfg.workers,corrections:test?0:cfg.corrections,futures:test?1:cfg.futures})
  await command(process.execPath,['tools/eve-audit.mjs',tag,String(cfg.workers)])
  await command(process.execPath,['tools/eve-odds-pack.mjs',dst,tag,String(cfg.workers),...test?['--test']:[]])
  return dst
}
export async function descendant({tag,parent,sources,profile,epochs,seed,cpu=false,python=process.env.STAR_PYTHON||'python'}){
  assert(profiles.includes(profile))
  assert(sources.length)
  for(const id of [tag,parent,...sources])safe(id)
  positive(seed);positive(epochs)
  await command(python,['tools/eve-learn.py',tag,...sources,'--parent='+parent,
    '--seed='+seed,'--epochs='+epochs,'--profile='+profile,...cpu?['--cpu']:[]])
  // Re-fit the hand prior only on the calibration partition. Tiny runs and
  // compact packs keep the parent coefficients instead of losing BP search.
  const prior=readModel(parent).policy?.opening
  const fit=fitStatic(tag,net=>prior?withOpening(net,calibrationHands(sources,net),prior):net)
  const weights=readModel(tag)
  const cfg=await snapshot(tag,weights)
  console.log('candidate',tag,'from',parent,'calibration games',fit.games,'revision',cfg.ai)
  return cfg
}
function inventory(tags,test,set){
  for(const tag of tags){
    const data=read(path.join(safe(tag),'index.json'))
    assert.equal(data.rules,RULE_VERSION)
    assert.equal(data.test,test,'partition mismatch')
    for(const f of data.files){
      assert(!set.has(f.seed),'overlap between supplied packs')
      set.add(f.seed)
    }
  }
}
function marker(tag,kind){return path.join(safe(tag),kind+'.json')}
export async function runMatrix(input){
  const o=configuration(input)
  const lead=o.name,root=o.root||lead+'_g1'
  const dir=safe(lead)
  fs.mkdirSync(dir,{recursive:true})
  if(!o.root)await snapshot(root)
  const source=[...o.sources],dev=[...o.validation]
  const baseline=unique([root,...o.fixed])
  let parents=o.parents.length?[...o.parents]:[root]
  const engines=unique([...baseline,...parents]).map(replica)
  const used=new Set()
  inventory(source,false,used)
  inventory(dev,true,used)
  const known=new Set(parents.flatMap(k=>readModel(k).meta.seen||[]))
  for(const tag of dev)for(const f of read(marker(tag,'index')).files)
    assert(!known.has(f.seed),'development overlaps ancestor')
  for(const k of known)used.add(k)
  const max=o.first+o.train+(!dev.length?o.development:0)+o.pairs*o.generations+o.refill*(o.generations-1)
  for(const k of used)assert(k<o.first||k>=max,'overlapping experiment range')
  const code=['matrix.mjs','metrics.mjs','population.mjs','arena.mjs','snapshot.mjs','learn.py',
    'lab.mjs','opening-fit.mjs','odds-pack.mjs','odds-calibrate.mjs','audit.mjs','resume.mjs'].map(k=>
      hash(fs.readFileSync(path.join(directory,'tools/eve-'+k),'utf8').replaceAll('\r\n','\n')))
  const settings={...o}
  // CPU scheduling is not an input to the policy.
  delete settings.workers;delete settings.parallel
  immutable(marker(lead,'experiment'),{settings,engines,code})
  let cursor=o.first
  if(!dev.length){
    dev.push(await sample(lead+'_dev',[root],cursor,o.development,o,true))
    cursor+=o.development
  }
  const history=[]
  for(let generation=2;generation<2+o.generations;generation++){
    const tag=lead+'_g'+generation,amount=generation===2?o.train:o.refill
    if(amount){
      source.push(await sample(tag+'_learn',parents,cursor,amount,o,false))
      cursor+=amount
    }
    const branches=Array.from({length:o.branches},(_,i)=>({
      tag:tag+'_'+(i+1),profile:profiles[i],parent:parents[i%parents.length],
      seed:cursor*101+generation*1009+i*9173,sources:[...source],cpu:o.cpu,epochs:o.epochs
    }))
    await parallel(branches,o.parallel,descendant)
    const children=branches.map(d=>d.tag)
    const entrants=unique([...baseline,...parents,...children])
    const judges=unique([root,...parents,...children])
    const scores=compareStatic(judges,dev)
    const games=await play({tag:tag+'_test',names:entrants,first:cursor,pairs:o.pairs,workers:o.workers})
    cursor+=o.pairs
    const pick=selection(scores,games,children)
    parents=pick.parents
    const panel={generation,branches,validation:dev,scores,games,...pick}
    history.push(panel)
    record(marker(lead,'generation-'+generation),panel)
    record(marker(lead,'history'),{root,settings,history})
    console.log('generation',generation,'next parents',parents.join(','))
  }
  return {root,history,parents}
}
function parse(inputs){
  const o={}
  for(const a of inputs){
    const [name,v]=a.replace(/^--/,'').split('=')
    if(name==='cpu'){o.cpu=true;continue}
    if(['sources','validation','parents','fixed'].includes(name)){o[name]=v.split(',');continue}
    if(['root','name'].includes(name)){o[name]=v;continue}
    assert(['branches','generations','first','workers','parallel','epochs','train','refill','development','pairs','corrections','futures'].includes(name),'unknown option '+name)
    o[name]=Number(v)
  }
  return o
}
if(process.argv[1]&&fileURLToPath(import.meta.url)===path.resolve(process.argv[1])){
  const result=await runMatrix(parse(process.argv.slice(2)))
  console.log('matrix complete',result.parents)
}
