// Public burst schedule in simulation ticks. Matched to the actual drop
// events in shared/plant-placement.js by test/solo-dynamic.mjs.
import {AUTO,CS} from '../shared/drops.js'
import {TICK_RATE} from '../shared/cards.js'
function schedule(packets){
  const total=packets.reduce((n,q)=>n+q.amount,0)
  return {packets,total,seconds:(packets.at(-1).tick+AUTO/CS)/TICK_RATE}
}
export const payouts={bloom:schedule([{tick:15,amount:75},{tick:21,amount:75},{tick:27,amount:50}])}
