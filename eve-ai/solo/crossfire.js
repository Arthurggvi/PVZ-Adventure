// Defender's counter-build for low-cost waves. A promoted Snapdragon has
// a four-cell reach across three rows but cannot break a target on its own.
import {CARDS as C} from '../shared/cards.js'
import {nearHeat} from '../shared/aim.js'
import {front} from '../shared/tarot.js'
import {pace,intercept,life} from './board.js'
import {clamp} from './random.js'

export function crossfire(g,o,put){
  const level=g.p.levels.snap||0
  const walls=o.plants.filter(u=>u.key==='snap')
  const hasGun=o.rows.some(r=>r.fire&&r.flag)
  if(!hasGun&&o.age<5&&g.p.deck.some(k=>C[k].line))return
  const enemies=o.horde.map(u=>{
    const {x,wait}=intercept(g,u)
    const speed=u.biting?0:pace(g,u)
    return {u,near:{...u,x:x-speed*Math.max(0,1-wait)},later:{...u,x:x-speed*Math.max(0,3-wait)}}
  })
  for(const r of o.rows){
    const y=r.y,wide=y!==0&&y!==4
    const group=o.rows.filter(a=>Math.abs(a.y-y)<=1)
    let best=-Infinity,slot
    for(let x=front(g,'p',y,'snap')-1;x>=(group.some(v=>v.open&&v.first<2.5)?0:1);x--){
      if(r.cells[x]||r.mobs.some(u=>Math.abs(u.x-x)<.5&&!u.air))continue
      const src={x,y,level}
      let value=0,contacts=0
      for(const {u,near,later} of enemies){
        const now=nearHeat(src,near),next=nearHeat(src,later)
        if(!now&&!next)continue
        const row=o.rows[u.y],threat=row.open&&u.key!=='grave'
        const exposed=u.y===y&&near.x-x<.8&&!u.air
        const multi=walls.filter(v=>nearHeat(v,near)).length
        const worth=u.key==='grave'?12:threat&&row.eta<15&&row.need>.15?114:threat?48:u.air?34:26
        value+=worth*(now?1:.37)*(exposed?.18:1)*(1+Math.min(1,life(g,u)/700)*.2)/(1+multi*.36)
        contacts+=Number(now)
      }
      let coverage=0
      for(const row of group){
        const point={x:6,y:row.y}
        if(!nearHeat(src,point))continue
        const count=walls.filter(v=>nearHeat(v,point)).length
        coverage+=(row.open?20:12)/(count+1)
      }
      const risk=r.mobs.some(u=>u.x>x&&u.x<x+1.7&&!u.air)&&!r.walls
      const place=level?x===3?20:x===4?18:x===5?10:1:x===4?23:x===5?14:0
      const base=46+place+(wide?9:-7)+(level?36:0)+(r.walls?15:0)+(r.open?9:0)
      const score=base+coverage+clamp(value,0,122)+(contacts>=2?14:0)-(risk?56:0)-
        (r.first<x&&r.mobs.length===1?16:0)-Math.max(0,walls.length-4)*8
      if(score>best){slot=x;best=score}
    }
    if(slot!=null)put(best,'snap',[slot],y)
  }
}
