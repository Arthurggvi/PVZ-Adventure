// Calibration is measured on entire withheld seeds. The horizon model
// describes the population of matches still alive at each time, never the
// chance that a particular person will win. No outcome is used as an input.
import {reserved} from './eve-audit.mjs'
import {columns,times} from './eve-landmarks.mjs'
import assert from 'node:assert/strict'
const probability=v=>1/(1+Math.exp(-v))
const mean=v=>v.reduce((a,b)=>a+b,0)/v.length
const vector=(n,f)=>Array.from({length:n},(_,i)=>f(i))
export const forecast=(w,x)=>probability(x.reduce((a,b,i)=>a+b*w[i+1],w[0]))
export function fitForecast(rows,index){
  const n=index.length
  assert(rows.length>=2)
  const params=Array(n+1).fill(0)
  const prior=(rows.reduce((s,v)=>s+v.y,0)+.5)/(rows.length+1)
  params[0]=Math.log(prior/(1-prior))
  const samples=rows.map(({x,y})=>({x:index.map(i=>x[i]),y}))
  const lambda=Math.sqrt(rows.length)/4,step=1/(lambda+.25*samples.reduce((n,v)=>n+1+v.x.reduce((a,b)=>a+b*b,0),0))
  for(let j=0;j<360;j++){
    const grad=params.map((v,i)=>i?-lambda*v:0)
    for(const row of samples){
      const diff=row.y-forecast(params,row.x)
      grad[0]+=diff
      for(let i=0;i<n;i++)grad[i+1]+=diff*row.x[i]
    }
    for(let i=0;i<params.length;i++)params[i]+=step*grad[i]
  }
  return params
}
export function buildForecast(rows){
  const stats=[]
  const uniq=new Set()
  for(const d of rows){
    assert(['p','z'].includes(d.w))
    const id=[d.seed,d.flip].join('/')
    assert(!uniq.has(id))
    uniq.add(id)
  }
  for(const [i,t] of times.entries()){
    const points=rows.filter(d=>d.points[i]).map(d=>{
      const point=d.points[i]
      assert.equal(point.t,t)
      assert.equal(point.x.length,columns.length)
      return {x:point.x,y:Number(d.w==='p'),val:reserved(d.seed),point}
    })
    const train=points.filter(p=>!p.val),held=points.filter(p=>p.val)
    if(train.length<2||held.length<2)continue
    const scores=[]
    let weights
    for(const index of [[],[0,1,2],vector(columns.length,j=>j)]){
      weights=fitForecast(train,index)
      const errors=held.map(d=>forecast(weights,index.map(i=>d.x[i]))-d.y)
      scores.push(mean(errors.map(e=>e*e)))
    }
    const show=d=>[d.reduce((k,a)=>k+a.y,0),d.length]
    const leads=train.filter(d=>d.point.ep>d.point.ez),open=train.filter(d=>d.point.exposed)
    const reach=train.filter(d=>d.point.fire>=4)
    stats.push({t,weights,scores,train:show(train),held:show(held),lead:show(leads),
      gaps:show(open),spread:show(reach),after:show(train.filter(d=>d.point.attack>=3))})
  }
  return stats
}
