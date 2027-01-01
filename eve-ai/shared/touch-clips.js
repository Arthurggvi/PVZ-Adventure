// Durations in seconds from the 768 PLANT clip manifests. The simulation
// owns the freeze at 50cs. The remaining visual tail runs without a hitbox.
import {readyTouchPlants} from './touch-ready.js'
export const touchClips={
  iceberg:{idle:119/30,explode:45/30},
  sunbean:{idle:102/30},
  endurian:{idle:270/30,start:15/30,attack:10/30,stop:16/30}
}
export function hasTouchClips(id){
  const clips=touchClips[id]
  if(!readyTouchPlants.includes(id)||!clips?.idle)return false
  if(id==='endurian')return clips.start>0&&clips.attack>0&&clips.stop>0
  if(id==='iceberg')return clips.explode>0
  return id==='sunbean'
}
