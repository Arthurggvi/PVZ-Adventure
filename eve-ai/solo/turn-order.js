// Integer trees distilled offline. Only public observations enter the model.
// The search still owns emergency replies, saving and proven terminal moves.
import {CARDS,START_FUNDS,TARGET_HP,ROWS,BASE,others} from '../shared/cards.js'
import {RULE_VERSION} from '../shared/version.js'
import {price} from '../shared/tarot.js'
import {describe} from './action-features.js'
import {ranker} from './turn-model.js'
const rules={CARDS,START_FUNDS,TARGET_HP,ROWS,others,price}
export function predictMove(side,features,model=ranker){
  let total=0
  for(let node of model[side].trees){
    while(typeof node!=='number'){
      node=node[Math.round(1000*features[node[0]])<=node[1]?2:3]
    }
    total+=node
  }
  return total
}
export function prefer(g,s,o,list){
  if(ranker.rules!==RULE_VERSION||list.length<2)return
  // Do not pay to rank dominated alternatives on crowded mobile boards.
  const span=CARDS[BASE[s]].cost
  const limit=Math.min(12,list.length)
  const values=[]
  let mean=0
  for(let i=0;i<limit;i++){
    const move=list[i]
    if(move.score<list[0].score-2*span)break
    if(move.cmd.kind!=='play'&&move.cmd.kind!=='skill')continue
    const v=predictMove(s,describe(rules,g,s,o,move.cmd))/ranker[s].scale
    mean+=v
    values.push({move,v})
  }
  if(values.length<2)return
  mean/=values.length
  // A learned prior may separate neighboring proposals, but never
  // outweigh a whole production card or a terminal search result.
  const cap=span*.28
  for(const {move,v} of values)move.score+=Math.max(-1,Math.min(1,v-mean))*cap*(move.file?.55:1)
  list.sort((a,b)=>b.score-a.score)
}
