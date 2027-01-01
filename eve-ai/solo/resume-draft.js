// A practice reload replays only acknowledged pre-battle input against the
// same deterministic session. A saved file is never a trusted match state.
import {TICK_RATE} from '../shared/cards.js'
const limit=96
const lineup=g=>['p','z'].map(s=>[g[s].tarot,g[s].deck,g[s].bans])
export function checkpoint(g,input,book){
  if(g.phase!=='ready'||!input.length||input.length>limit)return
  return {at:g.tick,lineup:lineup(g),input,rev:book?.rev||0}
}
export function resumeDraft(run,saved,book){
  if(!saved||saved.rev!==(book?.rev||0)||!Number.isInteger(saved.at)||saved.at<1||saved.at>90*TICK_RATE||
    !Array.isArray(saved.input)||!saved.input.length||saved.input.length>limit)return false
  let i=0
  try{
    const {g}=run
    while(g.tick<=saved.at){
      while(i<saved.input.length&&saved.input[i][0]===g.tick){
        if(g.phase!=='tarot'&&g.phase!=='draft')return false
        const [,kind,value]=saved.input[i++]
        const rejected=kind==='act'?run.human(value):kind==='order'?run.order(value):true
        if(rejected)return false
      }
      if(g.tick===saved.at)break
      if(g.phase==='ready'||g.phase==='over'||run.waitingForPlayer())return false
      run.step()
    }
    return i===saved.input.length&&g.phase==='ready'&&g.tick===saved.at&&
      JSON.stringify(lineup(g))===JSON.stringify(saved.lineup)
  }catch{return false}
}
