// Population prior, applied only at draft time. Once the board is visible
// actual income, cooldowns and the survival of producers replace these rates.
import {capacity} from './capacity.js'
import {RULE_VERSION} from '../shared/version.js'
import {CARDS as C,others} from '../shared/cards.js'
import {clamp} from './random.js'
const kind=t=>t==='sun'?'s':t==='death'?'d':t==='star'?'a':'o'
export function purchasing(g,s){
  if(capacity.rules!==RULE_VERSION)return null
  const k=s+kind(g[s].tarot),k2=k+kind(g[others(s)].tarot)
  if(s==='p'&&g.p.bans?.[0]==='bloom'&&capacity.curve[k2+'-'])return capacity.curve[k2+'-']
  return capacity.curve[k2]||capacity.curve[k]||capacity.curve[s]
}
export function reach(table,d,late=false){
  if(!table||d.cost<100)return 1
  const jump=late&&table[2]||table[Number(d.initial>=35)]
  const i=clamp(Math.floor(d.cost/25)-4,0,jump.length-1)
  const part=i===jump.length-1?0:(d.cost-100)%25/25
  return (jump[i]*(1-part)+(jump[i+1]||0)*part)/100
}
export function costOfSlots(g,s,hand,table){
  const hasPrime=hand.includes('bloom')||hand.includes('coffee')&&hand.includes('sunshroom')
  let stranded=0
  for(const id of hand){
    const c=C[id]
    if(c.requires||c.cost<125||c.economy)continue
    const credit=hasPrime?.15:0
    stranded+=Math.max(0,.83-reach(table,c)-credit)
  }
  return stranded
}
