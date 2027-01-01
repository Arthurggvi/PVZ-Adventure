// A promoted radio locks all shots at its first discharge. Snapshot only the
// coordinates. Remaining marks are discarded on interruption or death.
import {COLS,FRONT,ROWS} from './cards.js'
import {hazeRank} from './path-haze.js'

export function plotSalvo(g,u,first){
  const level=hazeRank(u),count=Math.max(2,level)
  const marks=[],used=new Set()
  const id=(x,y)=>y*COLS+x
  for(const a of g.zones)if(a.end>g.tick&&(a.kind==='crater'||a.kind==='hWarn'||a.kind==='hFire'))
    used.add(id(a.x,a.y))
  for(const v of g.units)if(v.side==='z'&&v.hp>0&&v.haze?.targets)
    for(const a of v.haze.targets)used.add(id(a.x,a.y))
  function add(x,y){
    if(marks.length>=count||y<0||y>=ROWS||used.has(id(x,y)))return
    used.add(id(x,y))
    marks.push({x,y})
  }
  add(first.x,first.y)
  if(level<4){
    // Prefer other occupied, sealable tiles in the same file.
    for(let x=first.x-1;x>=3;x--)if(g.units.some(v=>v.type==='p'&&v.hp>0&&
      v.born<=g.tick&&v.y===first.y&&v.x===x&&!(v.travel>g.tick)))add(x,first.y)
  }
  const begin=Math.max(3,first.x)
  const rear=y=>{
    for(let x=begin;x>=3;x--)add(x,y)
    for(let x=begin+1;x<FRONT;x++)add(x,y)
  }
  rear(first.y)
  for(let i=1;i<ROWS&&marks.length<count;i++){
    rear(first.y-i)
    rear(first.y+i)
  }
  return marks
}
