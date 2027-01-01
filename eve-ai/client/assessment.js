// One client-side analysis worker per visible game. Never call the room API.
import {position} from '../evaluation/position.js'
import {scoreField,investigate} from '../evaluation/search.js'
import {review} from '../evaluation/review.js'
import {rating} from '../evaluation/calibration.js'
const value=scoreField(position)
self.onmessage=({data})=>{
  const {id,g}=data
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
