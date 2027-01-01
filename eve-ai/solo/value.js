// The sparse BP model is a prior before battle. In combat all phases use
// the same public-position checkpoint as spectator odds and move review.
import {TICK_RATE as H} from '../shared/cards.js'
import {position} from './position.js'
import {scoreField} from './equity.js'
import {visiblePosition} from './public-view.js'
import {lineup,features} from './features.js'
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

export const equity=scoreField(position)
export const policy=position.policy||{gain:34}
export function boardValue(g){
  const view=visiblePosition(g)
  if(!view)throw Error('battle position required')
  return equity.leaf(equity(view),(g.tick-g.start)/H)
}
