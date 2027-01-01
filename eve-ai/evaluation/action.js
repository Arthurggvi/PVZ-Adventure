// Call before applying a confirmed player command. The returned commit
// captures only display timing from the post-action unit. Forecasting sees
// the public position *before* the action, never its observed outcome.
import {visiblePosition} from './observe.js'
import {CARDS as C} from '../shared/cards.js'
const copy=globalThis.structuredClone||(v=>JSON.parse(JSON.stringify(v)))
export function recordAction(g,side,cmd,deliver){
  if(g?.phase!=='battle'||!deliver||!cmd?.kind)return
  try{
    const v=copy(visiblePosition(g)),action={...cmd}
    const who=v.units.find(a=>a.uid===cmd.uid)
    const spot={x:cmd.x??who?.x,y:cmd.y??who?.y}
    const at=v.tick-v.start
    return ()=>{
      let reveal=at
      const id=cmd.id,d=C[id]
      if(cmd.kind==='play'&&d){
        const born=g.units.find(q=>q.uid===v.uid+1&&q.key===id)
        if(born){
          const rise=d.side==='z'&&!d.edge&&!d.enemy&&!d.economy&&!born.aboard?10:0
          reveal=Math.max(v.tick,born.born-rise,born.visibleAt||0,born.warpUntil||0)-v.start
          spot.x=born.x;spot.y=born.y
        }
      }
      try{deliver({g:v,cmd:action,side,at,reveal,spot})}catch{}
    }
  }catch{}
}
