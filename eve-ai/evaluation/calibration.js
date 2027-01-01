import {SUDDEN,TICK_RATE as H} from '../shared/cards.js'
// Smoothed public clock bases avoid jumps between fitted game stages.
// Eventual result and future play length are never features.
export function inputs(v,kind='full'){
  const early=Math.max(0,1-v.age/180)
  const late=Math.max(0,Math.min(1,1+(v.age-SUDDEN/H)/120))
  const phase=[1,early,late,Number(v.age>SUDDEN/H)]
  if(kind==='income')return [...phase,4*v.ledger]
  const signal=[...phase,v.raw,v.raw*early,v.raw*late]
  if(kind==='position')return signal
  const delta=v.forward-v.raw
  return [...signal,delta,delta*Number(v.urgent)]
}
export const logistic=x=>1/(1+Math.exp(-x))
export const project=(coef,x)=>coef.reduce((v,c,i)=>v+c*x[i],0)
export const estimate=(coef,v,kind)=>logistic(project(coef,inputs(v,kind)))
export function rating(coef,v){
  const p=Math.max(1,Math.min(99,Math.round(estimate(coef,v)*100)))
  if(!Number.isFinite(p))throw Error('invalid chance')
  return {p,z:100-p}
}
