// Qualification consumes one frozen batch of tree inputs. No policy is
// selected by the results of this command on the final qualification split.
import fs from 'node:fs'
import assert from 'node:assert/strict'
import path from 'node:path'
import {fileURLToPath} from 'node:url'
import {safe,record} from './eve-lab.mjs'
import {read,hash,immutable} from './eve-snapshot.mjs'
import {readModel,summary,pairedDifference,positionFile} from './eve-metrics.mjs'
import {decode} from './eve-treebank.mjs'
import {calibrate,quality} from './eve-odds-calibrate.mjs'
import {estimate} from '../solo/equity-calibration.js'

const file=(name,id)=>path.join(safe(name),id+'.json')
const blob=(model)=>hash(JSON.stringify({meta:model.meta,members:model.members}))
const check=(a,b)=>{
  const train=new Set(a.rows.map(r=>r.seed))
  assert(!b.rows.some(r=>train.has(r.seed)),'disjoint calibration and comparison deals required')
}
const rawModel=(m,games)=>games.map(g=>({...g,x:g.x.map(v=>({...v,forward:v.raw}))}))
function confident(games,coef){
  const bins=Array.from({length:2},()=>({p:0,y:0,n:0,miss:0,mass:0}))
  for(const g of games)for(const v of g.x){
    const p=Math.max(.01,Math.min(.99,Math.round(100*estimate(coef,v))*.01))
    if(p>.100001&&p<.899999)continue
    const q=bins[+(p>.5)],w=1/g.x.length
    q.n++;q.p+=p*w;q.y+=g.y*w;q.mass+=w;q.miss+=Number(+(p>.5)!==g.y)
  }
  return bins.map(b=>({n:b.n,miss:b.miss,p:b.mass?b.p/b.mass:null,y:b.mass?b.y/b.mass:null}))
}
export function evaluate(games,coef,base=null){
  const s=summary(games,coef)
  const diff=base?pairedDifference(s.paired,base):null
  const origins=[...new Set(games.map(g=>g.tag))]
  const bySource=Object.fromEntries(origins.map(k=>[k,quality(games.filter(g=>g.tag===k),coef,'full')]))
  return {...s,diff,bySource,veryConfident:confident(games,coef),
    direct:quality(rawModel(null,games),coef,'full')}
}
function measures(name,tag,ids,models){
  const bank=read(file(name,'bank'))
  const origin=new Map(bank.rows.map(q=>[q.seed,q.tag]))
  const data={},missing=[]
  for(let i=0;i<ids.length;i++){
    const cache=file(tag,name+'--'+ids[i])
    const signature=hash(JSON.stringify({weights:blob(models[i]),bank}))
    if(fs.existsSync(cache)){
      const d=read(cache)
      assert.equal(d.signature,signature)
      data[ids[i]]=d.games
    }else{
      missing.push({i,cache,signature,games:[]})
    }
  }
  if(missing.length){
    for(const one of decode(name,missing.map(m=>models[m.i]))){
      for(let i=0;i<one.length;i++)missing[i].games.push({...one[i],tag:origin.get(one[i].seed)})
    }
    for(const {i,cache,games,signature} of missing){
      record(cache,{signature,games})
      data[ids[i]]=games
    }
  }
  return data
}
export function measure(tag,bank,ids){
  assert(ids.length&&new Set(ids).size===ids.length)
  fs.mkdirSync(safe(tag),{recursive:true})
  return measures(bank,tag,ids,ids.map(readModel))
}
export function validate({tag,calibration,bank,ids,refit=true}){
  const train=read(file(calibration,'bank')),test=read(file(bank,'bank'))
  assert.equal(train.split,'calibration')
  assert(test.split==='development'||test.split==='qualification'&&!refit)
  assert.equal(train.schema,test.schema)
  check(train,test)
  assert(ids.length>=2&&unique(ids)&&!ids.includes(tag))
  const models=ids.map(readModel)
  fs.mkdirSync(safe(tag),{recursive:true})
  const cfg={tag,calibration,bank,ids,refit,models:models.map(m=>hash(JSON.stringify(m)))}
  immutable(file(tag,'validation'),cfg)
  const observed=refit?measures(calibration,tag,ids,models):null
  const data=measures(bank,tag,ids,models)
  let reference
  const results={}
  for(let i=0;i<ids.length;i++){
    const id=ids[i],net=models[i],games=data[id]
    const coef=i===0||!refit?net.calibration:calibrate(observed[id],'full')
    const {paired,...stats}=evaluate(games,coef,reference)
    if(!i)reference=paired
    results[id]={coef,...stats}
    const m=stats.overall
    console.log(id,m.games,m.positions,'Brier/NLL/ECE/accuracy',
      ...[m.brier,m.logLoss,m.ece,m.accuracy].map(v=>v.toFixed(5)))
    if(i&&refit){
      const dir=safe(tag+'_'+i)
      fs.mkdirSync(dir,{recursive:true})
      const fitted={...net,calibration:coef}
      immutable(path.join(dir,'position.json'),fitted)
      fs.writeFileSync(path.join(dir,'position.js'),positionFile(fitted))
    }
  }
  record(file(tag,'summary'),{...cfg,results})
  return results
}
function unique(list){return list.length===new Set(list).size}
if(process.argv[1]&&fileURLToPath(import.meta.url)===path.resolve(process.argv[1])){
  const [tag,calibration,bank,...ids]=process.argv.slice(2)
  if(tag==='prepare')measure(calibration,bank,ids)
  else validate({tag,calibration,bank,ids:ids.filter(k=>k!=='--frozen'),refit:!ids.includes('--frozen')})
}
