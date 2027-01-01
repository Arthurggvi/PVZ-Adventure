// Paired environment changes, offline only. One policy choice is compared
// against a legal alternative. Both see the very same already dealt cards,
// action budget, scheduled casts and payments. No verdict enters selection.
import assert from 'node:assert/strict'
import {resume} from './eve-resume.mjs'
import {visiblePosition} from '../solo/public-view.js'
import {encode,scale} from '../solo/equity-input.js'
const offsets=[3,7,15,30,60]
function branch(mark,action,future,repeat){
  const e=mark.entries.p,frames=[]
  let slot=0
  const result=resume(mark,action,29500,{future,boundary(g,elapsed){
    if(slot<offsets.length&&elapsed===offsets[slot]*e.TICK_RATE){
      const row=encode(visiblePosition(g))
      frames.push(Array.from(row,x=>Math.round(Math.max(-31,Math.min(31,x))*scale)))
      slot++
    }
  }})
  if(!result.w||result.err.length)return null
  if(action)assert.deepEqual(result.moves[0],[mark.side,...e.pack(mark.tick,action)])
  if(repeat){
    const again=resume(mark,action,29500,{future})
    assert.deepEqual(result,again)
  }
  return {frames,y:+(result.w==='p'),end:result.end}
}
export function matchedFutures(mark,alternative,n,{repeat=false}={}){
  assert(mark.side&&Number.isSafeInteger(n)&&n>=0&&n<=32)
  const samples=[]
  for(let i=1;i<=n;i++){
    const base=branch(mark,undefined,i,repeat),variant=branch(mark,alternative,i,repeat)
    if(!base||!variant)continue
    const pairs=[]
    for(let j=0;j<Math.min(base.frames.length,variant.frames.length);j++){
      const a=base.frames[j],b=variant.frames[j]
      if(a.some((x,k)=>x!==b[k]))pairs.push([offsets[j],a,b])
    }
    samples.push({future:i,y:base.y,replacement:variant.y,pairs,end:[base.end,variant.end]})
  }
  return samples
}
// The unit of evidence remains the decision, not five nearly identical games.
// Reversed outcomes, null results and incompletely paired futures stay visible.
export function measureFutures(changes){
  let paired=0,positive=0,negative=0,tied=0,reversed=0,wins=0,losses=0,stable=0
  const groups=[]
  for(const q of changes){
    const samples=[q,...q.branches||[]]
    const sum=samples.reduce((n,x)=>{
      const d=(x.replacement-x.y)*(q.side==='p'?1:-1)
      if(d>0)wins++
      else if(d<0)losses++
      else stable++
      return n+d
    },0)
    paired+=samples.length
    if(sum>0)positive++;else if(sum<0)negative++;else tied++
    if(sum*q.delta<0)reversed++
    groups.push(sum/samples.length)
  }
  const n=groups.length
  const mean=n?groups.reduce((a,b)=>a+b,0)/n:null
  const se=n>1?Math.sqrt(groups.reduce((a,b)=>a+(b-mean)**2,0)/(n*(n-1))):null
  return {decisions:n,paired,positive,negative,tied,reversed,wins,losses,stable,mean,se}
}
