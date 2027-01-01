// Shared numerical interface. No search imports, so a frozen player,
// a headless trainer and the spectator worker all run the same leaf model.
import {ROWS,TICK_RATE as H} from '../shared/cards.js'
import {RULE_VERSION} from '../shared/version.js'
import {encode,local,shared,baseLocal,baseShared,scale} from './equity-input.js'
import {evaluator} from './field-infer.js'
import {project,inputs,logistic} from './equity-calibration.js'
import {visiblePosition} from './public-view.js'

const limit=x=>Math.min(5,Math.max(-5,x))
const calibrated=(coef,raw,age)=>project(coef,inputs({raw,forward:raw,age,urgent:false}))
export function scoreField(network){
  const {meta,members,calibration}=network
  if(meta?.rules!==RULE_VERSION||!members?.length)throw Error('stale position model')
  const old=members[0].shared===baseShared
  const s=old?baseShared:shared,l=old?baseLocal:local
  const width=s+ROWS*l
  const judges=members.map(m=>{
    if(m.shared!==s||m.local!==l||m.rows!==ROWS||m.scale!==scale)
      throw Error('incompatible position model')
    return evaluator(m)
  })
  const vectors=(x,opinions)=>{
    let v=0
    for(let i=0;i<judges.length;i++){
      const p=judges[i](x)
      v+=p
      if(opinions)opinions.push(limit(p))
    }
    return limit(v/judges.length)
  }
  const vector=(g,o)=>encode(g,o,old)
  const score=(g,o,opinions=null)=>vectors(vector(g,o),opinions)
  function leaf(raw,age){
    if(!calibration||calibration.length!==9)throw Error('uncalibrated position model')
    return calibrated(calibration,raw,age)
  }
  function snapshot(g){
    if(g?.phase==='over')return {p:+(g.winner==='p'),z:+(g.winner==='z'),terminal:true,uncertainty:0}
    const view=visiblePosition(g)
    if(!view)throw Error('battle position required')
    const opinions=[],age=(view.tick-view.start)/H
    const raw=score(view,undefined,opinions),logit=leaf(raw,age),p=logistic(logit)
    const votes=opinions.map(v=>logistic(leaf(v,age)))
    const uncertainty=Math.sqrt(votes.reduce((u,q)=>u+(q-p)**2,0)/votes.length)
    return {p,z:1-p,raw,logit,age,uncertainty,votes,terminal:false}
  }
  // Row-major normalized features and public elapsed seconds. Output columns
  // [P(plant), P(zombie), ensemble spread, raw logit]. No key or result column.
  function matrix(x,ages,out=new Float64Array(ages.length*4)){
    if(!ArrayBuffer.isView(x)||!Number.isInteger(ages.length)||x.length!==width*ages.length||
      !(out instanceof Float64Array||out instanceof Float32Array)||out.length!==4*ages.length)
      throw Error('equity matrix dimensions')
    if(out.buffer===x.buffer||out.buffer===ages.buffer)throw Error('overlapping matrix')
    const opinions=[]
    for(let i=0;i<ages.length;i++){
      const age=ages[i],row=x.subarray(i*width,(i+1)*width)
      if(!Number.isFinite(age)||age<0||!row.every(Number.isFinite))throw Error('invalid equity row')
      opinions.length=0
      const raw=vectors(row,opinions),p=logistic(leaf(raw,age))
      const spread=opinions.reduce((u,q)=>u+(logistic(leaf(q,age))-p)**2,0)/opinions.length
      out.set([p,1-p,Math.sqrt(spread),raw],4*i)
    }
    return out
  }
  return Object.assign(score,{vectors,vector,leaf,matrix,snapshot,width})
}
