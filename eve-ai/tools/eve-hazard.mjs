// Only computes the two local hazards. No scalar game result, historical
// winner, actual future frame, deal seed or episode number enters this code.
import {formation,rowNames,globalCount} from './eve-formation.mjs'
import {evaluator} from './eve-field-infer.mjs'
import {inspect} from '../solo/board.js'
import {revenue} from '../solo/features.js'
import {perception} from '../solo/perception.js'
import {ROWS} from '../shared/cards.js'
const chance=x=>Math.round(100/(1+Math.exp(-x)))
export function forecast(model){
  if(model.rows!==ROWS||model.shared!==globalCount||model.local!==rowNames.length||!model.layers.risk)
    throw Error('hazard model mismatch')
  const run=evaluator(model),aux=new Float64Array(ROWS*2)
  return (g,s)=>{
    if(g.phase!=='battle')return
    const v=perception(g,s),o=inspect(v)
    run(formation(v,o,revenue(v,o)),aux)
    const x=[]
    for(let y=0;y<ROWS;y++){
      x.push(g.carts[y]===1?chance(aux[2*y+1]):-1,g.targets[y]>0?chance(aux[2*y]):-1)
    }
    return x
  }
}