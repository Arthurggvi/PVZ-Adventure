// Validation and paired changes are weighted by game. Cluster the two
// orientations of a seed before reporting uncertainty about the change.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {fileURLToPath} from 'node:url'
import {calibrate,quality} from './eve-odds-calibrate.mjs'
import {record,safe} from './eve-lab.mjs'
import {scoreField} from '../solo/equity.js'
import {baseShared,baseLocal} from '../solo/equity-input.js'
import {estimate} from '../solo/equity-calibration.js'
import {RULE_VERSION} from '../shared/version.js'
const read=f=>JSON.parse(fs.readFileSync(f))
const get=(id,file)=>read(path.join(safe(id),file+'.json'))
const avg=x=>x.reduce((a,b)=>a+b,0)/x.length
const cut=p=>Math.max(.01,Math.min(.99,Math.round(100*p)/100))
const metrics=(games,c)=>quality(games,c,'full')
export const readModel=tag=>get(tag,'position')
export function positionFile(net){
  return '// Generated from replay-verified synthetic matches. No player inputs.\nexport const position='+JSON.stringify(net)+'\n'
}
function legacy(cfg,v){
  const x=new Float64Array(baseShared+cfg.rows*baseLocal)
  x.set(v.subarray(0,baseShared))
  for(let row=0;row<cfg.rows;row++){
    const k=cfg.shared+row*cfg.local
    x.set(v.subarray(k,k+baseLocal),baseShared+row*baseLocal)
  }
  return x
}
export function* matrixGames(packs,partition,models,stride=1){
  assert(['test','calibration'].includes(partition))
  assert(Number.isSafeInteger(stride)&&stride>0)
  const out=new Set(),blocked=new Set()
  const judges=models.map(model=>scoreField(model))
  if(partition==='test'){
    for(const tag of new Set(models.flatMap(m=>m.meta.sources||[]))){
      if(!fs.existsSync(path.join(safe(tag),'index.json')))continue
      for(const f of get(tag,'index').files)blocked.add(f.seed)
    }
    for(const m of models)for(const seed of m.meta.seen||[])blocked.add(seed)
  }
  for(const name of packs){
    const cfg=get(name,'index')
    assert.equal(cfg.rules,RULE_VERSION)
    assert.equal(cfg.test,partition==='test','do not compare a model on its training pool')
    for(const f of cfg.files){
      if(f.split!==partition)continue
      assert(!blocked.has(f.seed)&&!out.has(f.seed),'duplicate or in-sample deal')
      out.add(f.seed)
      const buf=fs.readFileSync(path.join(safe(name),f.seed+'.bin'))
      const samples=new Int16Array(buf.buffer,buf.byteOffset,buf.byteLength/2)
      assert.equal(samples.length,f.size*cfg.width)
      let at=0,j=0
      for(const [flip,won,n] of f.labels){
        const g={name,seed:f.seed,f:flip,x:[],y:+(won==='p')}
        const first=(Math.imul(f.seed,137)+flip)>>>0
        for(let t=first%Math.min(stride,n);t<n;t+=stride){
          const k=at+t*cfg.width
          assert(samples[k]===j&&samples[k+1]===t*5&&samples[k+2]===g.y)
          const row=Float64Array.from(samples.subarray(k+4,k+cfg.width),a=>a/cfg.scale)
          let old
          const values=judges.map(q=>{
            if(q.width===row.length)return q.vectors(row)
            old??=legacy(cfg,row)
            assert.equal(old.length,q.width)
            return q.vectors(old)
          })
          g.x.push({age:t*5,values})
        }
        at+=n*cfg.width;j++
        yield g
      }
      assert.equal(at,samples.length)
    }
  }
}
function take(games,i){
  return games.map(g=>({...g,x:g.x.map(v=>({age:v.age,raw:v.values[i],forward:v.values[i],urgent:false}))}))
}
export function fitStatic(tag,finalize=v=>v){
  const net=get(tag,'ensemble')
  const games=take([...matrixGames(net.meta.sources,'calibration',[net])],0)
  assert(games.length&&games.some(g=>g.y)&&games.some(g=>!g.y),'too few calibration games')
  // No lookahead in a matrix row. Fit a positive static slope only.
  const coef=calibrate(games,'position')
  coef[4]=Math.max(.05,coef[4])
  coef[5]=Math.max(.01-coef[4],coef[5])
  coef[6]=Math.max(.01-coef[4],coef[6])
  const calibration=[...coef,0,0]
  const scores=metrics(games,calibration)
  const result=finalize({...net,calibration})
  record(path.join(safe(tag),'calibrated-static.json'),{scores,calibration})
  record(path.join(safe(tag),'position.json'),result)
  fs.writeFileSync(path.join(safe(tag),'position.js'),positionFile(result))
  return scores
}
export function change(xs){
  assert(xs.length>0)
  const n=xs.length,mean=avg(xs)
  const se=Math.sqrt(xs.reduce((s,x)=>s+(x-mean)**2,0)/Math.max(n-1,1)/n)
  return {n,mean,lo:n>1?mean-1.96*se:null,hi:n>1?mean+1.96*se:null}
}
export function summary(games,coef){
  const groups=new Map()
  const stage=[0,180,420,540].map((lo,i)=>{
    const hi=[180,420,540,Infinity][i]
    const filtered=games.map(g=>({...g,x:g.x.filter(v=>v.age>=lo&&v.age<hi)}))
    return {lo,scores:metrics(filtered,coef)}
  })
  const error={p:{calls:0,wrong:0},z:{calls:0,wrong:0}}
  const paired=games.map(g=>{
    const p=g.x.map(v=>cut(estimate(coef,v)))
    for(const q of p){
      if(q<.8&&q>.2)continue
      const b=error[q>=.8?'p':'z']
      b.calls++;if(+(q>.5)!==g.y)b.wrong++
    }
    const loss=avg(p.map(q=>(q-g.y)**2))
    if(!groups.has(g.seed))groups.set(g.seed,[])
    groups.get(g.seed).push(loss)
    return {seed:g.seed,f:g.f,loss}
  })
  return {overall:metrics(games,coef),stage,error,paired}
}
export function pairedDifference(a,b){
  const bySeed=new Map()
  assert.equal(a.length,b.length)
  for(const [i,k]of a.entries()){
    assert(k.seed===b[i].seed&&k.f===b[i].f)
    if(!bySeed.has(k.seed))bySeed.set(k.seed,[])
    bySeed.get(k.seed).push(k.loss-b[i].loss)
  }
  return change([...bySeed.values()].map(avg))
}
export function compareStatic(tags,packs,stride=1){
  const models=tags.map(readModel)
  const rows=[...matrixGames(packs,'test',models,stride)]
  assert(rows.length)
  const comparisons={}
  let baseline
  for(const [i,m]of models.entries()){
    const games=take(rows,i)
    const {paired,...s}=summary(games,m.calibration)
    baseline??=paired
    const parts=Object.fromEntries(packs.map(id=>[id,metrics(games.filter(g=>g.name===id),m.calibration)]))
    comparisons[tags[i]]={...s,parts,difference:pairedDifference(paired,baseline)}
  }
  return comparisons
}
if(process.argv[1]&&fileURLToPath(import.meta.url)===path.resolve(process.argv[1])){
  const [op,tag,...names]=process.argv.slice(2)
  if(op==='fit'){
    const scores=fitStatic(tag)
    console.log(tag,scores.games,scores.brier)
  }else{
    assert.equal(op,'compare')
    const [models,...packs]=names
    const result=compareStatic(models.split(','),packs)
    fs.mkdirSync(safe(tag),{recursive:true})
    record(path.join(safe(tag),'comparison.json'),result)
    for(const [k,v] of Object.entries(result))console.log(k,v.overall.brier,v.overall.logLoss,v.overall.ece)
  }
}
