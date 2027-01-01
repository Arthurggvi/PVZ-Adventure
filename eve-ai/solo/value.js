// CPU inference shared by the live policy, replay verifier and offline trainer.
// A sparse draft network and a separate position network predict the plant logit.
import {TICK_RATE,ROWS} from '../shared/cards.js'
import {formation} from './formation.js'
import {evaluator} from './field-infer.js'
import {positionModel} from './field-weights.js'
import {lineup,fields,features} from './features.js'
import {nets} from './weights.js'
import {RULE_VERSION} from '../shared/version.js'
const trained=nets.version===RULE_VERSION
export function logit(net,x,sparse=false){
  const {hidden:h,w}=net
  let out=w[0]
  for(let j=0;j<h;j++){
    let a=w[1+j]
    const k=1+h+h+j*net.width
    if(sparse){
      for(const i of x)if(i!=null)a+=w[k+i]
    }else{
      for(let i=0;i<x.length;i++)a+=w[k+i]*x[i]
    }
    out+=Math.tanh(a)*w[1+h+j]
  }
  return out
}
export const sigmoid=x=>1/(1+Math.exp(-x))
export function deckValue(p,z){
  return trained&&nets.draft?.width===features.length?logit(nets.draft,lineup(p,z),true):0
}
const probabilities=new Float64Array(ROWS*2)
const evaluate=positionModel.active===RULE_VERSION?evaluator(positionModel):null
export function boardValue(g,o,deck,payouts,viewer){
  if(!trained||!nets.field)return 0
  const x=fields(g,o,payouts)
  if(nets.field.width!==x.length+1)return 0
  x.push(deck)
  const raw=logit(nets.field,x)
  if(!evaluate||positionModel.part!=='both'&&positionModel.part!==viewer)return raw
  // Long overtime boards are sparsely represented in the fitted data.
  const seconds=(g.tick-g.start)/TICK_RATE
  if(seconds>=240||g.sudden)return raw
  const coverage=Math.min(1,(240-seconds)/60)
  const estimate=evaluate(formation(g,o,payouts,x),probabilities)
  const delta=estimate-(positionModel.residual?0:raw)
  let progress=0
  for(let y=0;y<ROWS;y++){
    if(g.targets[y]>0)progress+=sigmoid(probabilities[2*y])*265
    if(g.carts[y]===1)progress-=sigmoid(probabilities[2*y+1])*121
  }
  // Soft 18-second forecasts only. Never grant a synthetic win or turn a
  // cancelled shot into an awarded flag. Resolved states bypass this path.
  const equity=progress/34
  return raw+coverage*positionModel.weight*Math.max(-3,Math.min(3,delta+equity*.45))
}
