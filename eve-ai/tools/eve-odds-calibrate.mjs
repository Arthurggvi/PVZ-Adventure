// Fit only a small, regularized map on held-out completed games. Check
// calibration and the marginal value of search on a separate seed range.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {fileURLToPath} from 'node:url'
import {safe,record} from './eve-lab.mjs'
import {inputs,project,logistic} from '../evaluation/calibration.js'
const read=f=>JSON.parse(fs.readFileSync(f))
const kinds=['income','position','full']
const mean=x=>x.reduce((s,a)=>s+a,0)/x.length
const make=(len,f)=>Array.from({length:len},(_,i)=>f(i))
function solve(a,n){
  for(let i=0;i<n;i++){
    const d=a[i][i]
    assert(d>0)
    for(let j=i;j<=n;j++)a[i][j]/=d
    for(let j=0;j<n;j++)if(j!==i){
      const scale=a[j][i]
      for(let k=i;k<=n;k++)a[j][k]-=scale*a[i][k]
    }
  }
  return a.map(v=>v[n])
}
export function calibrate(games,kind){
  const rows=games.flatMap(v=>v.x.map(q=>({x:inputs(q,kind),w:1/v.x.length,y:v.y})))
  const n=rows[0].x.length
  const base=make(n,i=>i===4?1:i===7?.4:0)
  const penalty=make(n,i=>i===0?.5:i===4?2:6)
  let coef=base.slice()
  for(let iter=0;iter<12;iter++){
    const a=make(n,i=>make(n+1,j=>i===j?penalty[i]:j===n?penalty[i]*(base[i]-coef[i]):0))
    for(const {x,w,y} of rows){
      const p=logistic(project(coef,x))
      for(let i=0;i<n;i++){
        const t=w*x[i]
        a[i][n]+=t*(y-p)
        for(let j=0;j<n;j++)a[i][j]+=t*p*(1-p)*x[j]
      }
    }
    const delta=solve(a,n)
    coef=coef.map((c,i)=>c+delta[i])
    if(kind==='full'){
      // More promising searched outcomes cannot *lower* the reported
      // chance. Retain positive sensitivity to the current position too.
      const max=Math.max(0,Math.min(coef[4],coef[4]+coef[5],coef[4]+coef[6]))
      coef[7]=Math.min(max,Math.max(0,coef[7]))
      coef[8]=Math.min(max,Math.max(0,coef[8]+coef[7]))-coef[7]
    }
  }
  return coef.map(x=>Math.round(1e6*x)/1e6)
}
const score=(v,c,k)=>Math.max(.01,Math.min(.99,Math.round(100*logistic(project(c,inputs(v,k))))/100))
export function quality(games,c,kind){
  const bins=make(10,()=>({mass:0,w:0,p:0,n:0}))
  const rows=games.filter(g=>g.x.length).map(g=>{
    const pred=g.x.map(v=>score(v,c,kind))
    for(const p of pred){
      const bin=bins[Math.floor(p*10)]
      bin.mass+=1/pred.length;bin.p+=p/pred.length;bin.w+=g.y/pred.length;bin.n++
    }
    return [mean(pred.map(p=>(p-g.y)**2)),mean(pred.map(p=>-Math.log(g.y?p:1-p))),mean(pred.map(p=>p===.5?.5:Number(p>.5)===g.y?1:0))]
  })
  if(!rows.length)return null
  const stats=make(3,i=>mean(rows.map(r=>r[i])))
  const groups=bins.map(b=>b.n?[b.n,b.p/b.mass,b.w/b.mass]:[0])
  const error=bins.reduce((n,b)=>n+Math.abs(b.p-b.w),0)/rows.length
  return {games:rows.length,positions:groups.reduce((v,k)=>v+k[0],0),brier:stats[0],logLoss:stats[1],accuracy:stats[2],ece:error,groups}
}
export function compare(games,coef){
  const summary={}
  for(const id of kinds){
    summary[id]=quality(games,coef[id],id)
    const {games:n,positions,brier,logLoss,accuracy,ece}=summary[id]
    console.log(id,n,positions,...[brier,logLoss,accuracy,ece].map(v=>v.toFixed(4)))
  }
  return summary
}
if(process.argv[1]&&fileURLToPath(import.meta.url)===path.resolve(process.argv[1])){
  const [cal,test]=process.argv.slice(2)
  const base=read(path.join(safe(cal),'data.json'))
  assert.equal(base.meta.split,'calibration')
  const coef=Object.fromEntries(kinds.map(k=>[k,calibrate(base.games,k)]))
  const study=safe(base.meta.study)
  const net=read(path.join(study,'ensemble.json'))
  if(!test){
    console.log('calibration partition',coef.full)
    const scores=compare(base.games,coef)
    record(path.join(study,'calibrated.json'),{cal,coef,scores})
    const module='// Generated from replay-verified synthetic matches. No player inputs.\nexport const position='+JSON.stringify({...net,calibration:coef.full})+'\n'
    fs.writeFileSync(path.join(study,'position.js'),module)
  }else{
    const fresh=read(path.join(safe(test),'data.json'))
    assert.equal(fresh.meta.split,'test')
    assert.equal(fresh.meta.digest,base.meta.digest)
    const seen=new Set(base.games.map(k=>k.seed))
    assert(fresh.games.every(k=>!seen.has(k.seed)))
    const expected=read(path.join(study,'calibrated.json'))
    assert.deepEqual(coef,expected.coef)
    const scores=compare(fresh.games,coef)
    const phase=[0,180,420,540].map((t,i)=>{
      const end=[180,420,540,Infinity][i]
      const at=fresh.games.map(d=>({...d,x:d.x.filter(v=>v.age>=t&&v.age<end)}))
      return {t,metrics:Object.fromEntries(kinds.map(k=>[k,quality(at,coef[k],k)]))}
    })
    record(path.join(study,'validation.json'),{meta:fresh.meta,cal,coef,scores,phase})
  }
}
