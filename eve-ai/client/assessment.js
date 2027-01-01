// One client-side analysis worker per visible game. Never call the room API.
import {latestDraft} from '../evaluation/draft-stream.js'
import {position} from '../evaluation/position.js'
import {scoreField,investigate} from '../evaluation/search.js'
import {review} from '../evaluation/review.js'
import {rating} from '../evaluation/calibration.js'
const value=scoreField(position)
let draft=null
function prepare(){
  const turn=new MessageChannel()
  return latestDraft(value,position.draft,run=>{
    turn.port1.onmessage=run
    turn.port2.postMessage(0)
  },packet=>self.postMessage(packet))
}
self.onmessage=({data})=>{
  const {id,g}=data
  if(data.draft){
    draft??=prepare()
    draft(data)
    return
  }
  if(draft){draft(null);draft=null}
  if(data.cancelDraft)return
  if(data.cmd){
    let result=null
    try{result=review(g,data.side,data.cmd,value,position.calibration)}catch{}
    self.postMessage({id,judged:true,grade:result?.grade||null})
    return
  }
  try{
    const verdict=investigate(g,value)
    self.postMessage({id,...rating(position.calibration,verdict)})
  }catch{
    // Keep the match playable even if an old client has a different schema.
    self.postMessage({id,unavailable:true})
  }
}
