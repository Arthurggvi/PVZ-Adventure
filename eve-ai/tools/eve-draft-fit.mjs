// Joint opening calibration for the same checkpoint as move search and
// combat. Each completed match gets one vote, including dual World drafts.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {fileURLToPath} from 'node:url'
import {readModel,positionFile,pairedDifference} from './eve-metrics.mjs'
import {safe,record} from './eve-lab.mjs'
import {immutable,read,hash} from './eve-snapshot.mjs'
import {decode} from './eve-draft-bank.mjs'
import {draftSignals,draftEstimate} from '../evaluation/draft.js'
import {scoreField} from '../solo/equity.js'
import {estimate,logistic} from '../solo/equity-calibration.js'
const file=(tag,name)=>path.join(safe(tag),name+'.json')
const mean=a=>a.reduce((x,y)=>x+y,0)/a.length
const dot=(a,b)=>a.reduce((n,x,i)=>n+x*b[i],0)
const percent=q=>Math.min(99,Math.max(1,Math.round(100*q)))/100
const signals=(g,score)=>({...g,x:g.x.map(q=>q.verdict?q:{stage:q.stage,...draftSignals(q,score)})})
export function calibrateDraft(games){
  const rows=[]
  for(const g of games){
    const valid=g.x.filter(a=>a.x?.length)
    if(valid.length)for(const q of valid)rows.push({...q,w:1/valid.length,y:g.y})
  }
  assert(games.length&&rows.length)
  const correction=[0,0,0,0]
  // Ridge prior around the original log odds, with positive slopes at
  // every progress value. A full hand always uses the actual battle model.
  for(let epoch=0;epoch<120;epoch++){
    const grad=correction.map((w,i)=>w*(i<2?.016:.024))
    for(const q of rows){
      const err=(logistic(q.raw+dot(correction,q.x))-q.y)*q.w/games.length
      for(let i=0;i<4;i++)grad[i]+=err*q.x[i]
    }
    for(let i=0;i<4;i++)correction[i]=Math.max(i<2?-2:-.95,Math.min(2,correction[i]-1.7*grad[i]))
  }
  const p=games.reduce((n,g)=>n+g.y,0)
  return {base:(p+2)/(games.length+4),correction:correction.map(q=>Math.round(q*1e6)/1e6),games:games.length}
}
function verdicts(games,net){
  return games.map(g=>({...g,x:g.x.map(q=>{
    const p=q.verdict?estimate(net.calibration,q.verdict):draftEstimate(q,net.draft)
    assert(Number.isFinite(p))
    return {stage:q.stage,p:percent(p),raw:q.verdict?p:percent(draftEstimate(q)),spread:q.spread}
  })}))
}
export function draftReport(games,base){
  const empty=()=>({n:0,weight:0,sum:0,wins:0})
  const bins=Array.from({length:10},empty),paired=[],flat=[],uncorrected=[]
  let n=0,loss=0,direction=0,logLoss=0,calLoss=0
  for(const g of games){
    if(!g.x.length)continue
    const weight=1/g.x.length
    let err=0,original=0
    for(const q of g.x){
      n++
      const p=q.p
      err+=weight*(p-g.y)**2;original+=weight*(q.raw-g.y)**2
      direction+=weight*(p===.5?.5:+(Number(p>.5)===g.y))
      logLoss-=weight*Math.log(g.y?p:1-p)
      const b=bins[Math.floor(10*p)]
      b.n++;b.weight+=weight;b.sum+=weight*p;b.wins+=weight*g.y
    }
    const row={seed:g.seed,f:g.f}
    paired.push({...row,loss:err})
    flat.push({...row,loss:(percent(base)-g.y)**2})
    uncorrected.push({...row,loss:original})
    loss+=err;calLoss+=original
  }
  const count=paired.length
  if(!count)return null
  const ece=bins.reduce((s,b)=>s+Math.abs(b.sum-b.wins),0)/count
  return {games:count,positions:n,brier:loss/count,rawBrier:calLoss/count,accuracy:direction/count,logLoss:logLoss/count,ece,
    groups:bins.map(b=>b.n?[b.n,b.sum/b.weight,b.wins/b.weight]:[0]),
    versusBase:pairedDifference(paired,flat),versusRaw:pairedDifference(paired,uncorrected)}
}
function detail(games,base){
  const stages=[...new Set(games.flatMap(g=>g.x.map(q=>q.stage)))]
  const stage=t=>games.map(g=>({...g,x:g.x.filter(q=>q.stage===t)}))
  const revealed=games.map(g=>({...g,x:g.x.filter(q=>q.stage!=='sealed'&&q.stage!=='locked')}))
  const names=[...new Set(games.map(g=>g.source))]
  return {all:draftReport(revealed,base),byStage:Object.fromEntries(stages.map(t=>[t,draftReport(stage(t),base)])),
    bySource:Object.fromEntries(names.map(t=>[t,draftReport(revealed.filter(g=>g.source===t),base)]))}
}
function cache(name,bank,tags,models){
  const source=read(file(bank,'bank')),out=[],missing=[]
  const make=(model,i)=>{
    const sig=hash(JSON.stringify([source,model.meta,model.members,model.calibration]))
    const dest=file(name,bank+'--'+tags[i])
    if(fs.existsSync(dest)){
      const v=read(dest)
      assert.equal(sig,v.sig);out[i]=v.games
    }else{
      out[i]=[]
      missing.push({model,i,dest,sig,score:scoreField(model)})
    }
  }
  models.forEach(make)
  if(missing.length){
    for(const row of decode(bank,missing.map(k=>k.model))){
      for(let j=0;j<row.length;j++)out[missing[j].i].push(signals(row[j],missing[j].score))
    }
    for(const {i,sig,dest} of missing)record(dest,{sig,games:out[i]})
  }
  return out
}
export function evaluateDraft({out,cal,compare,tags,frozen=false}){
  const a=read(file(cal,'bank')),b=read(file(compare,'bank'))
  assert(a.split==='calibration'&&a.schema===b.schema)
  assert(b.split==='development'||b.split==='qualification'&&frozen)
  const seen=new Set(a.rows.map(q=>q.seed))
  assert(!b.rows.some(q=>seen.has(q.seed)))
  assert(tags.length&&new Set(tags).size===tags.length)
  const models=tags.map(readModel),dir=safe(out)
  fs.mkdirSync(dir,{recursive:true})
  const cfg={out,cal,compare,tags,frozen,models:models.map(m=>hash(JSON.stringify(m)))}
  immutable(file(out,'test'),cfg)
  const train=frozen?null:cache(out,cal,tags,models)
  const test=cache(out,compare,tags,models)
  const results={}
  for(const [i,k] of tags.entries()){
    const m=models[i]
    const draft=frozen?m.draft:calibrateDraft(train[i])
    assert(draft?.correction?.length===4&&draft.base>0&&draft.base<1)
    const model={...m,draft}
    const v=verdicts(test[i],model)
    const summary=detail(v,draft.base)
    results[k]={draft,...summary}
    const print=q=>[q.games,q.brier.toFixed(4),q.rawBrier.toFixed(4),q.accuracy.toFixed(4),q.ece.toFixed(4)].join('/')
    console.log(k,print(summary.all),'reveal',print(summary.byStage.reveal),'locked',print(summary.byStage.locked))
    if(!frozen){
      const id=out+'_'+(i+1)
      fs.mkdirSync(safe(id),{recursive:true})
      immutable(file(id,'position'),model)
      fs.writeFileSync(path.join(safe(id),'position.js'),positionFile(model))
    }
  }
  record(file(out,'summary'),{...cfg,results})
  return results
}
if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const [out,cal,compare,...tags]=process.argv.slice(2)
  evaluateDraft({out,cal,compare,tags:tags.filter(k=>k!=='--frozen'),frozen:tags.includes('--frozen')})
}
