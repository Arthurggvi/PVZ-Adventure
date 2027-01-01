// Only instrument a tick on which the two victory conditions could race.
// Preserve the engine's ordinary damage, death, shielding and mower order.
import {GOAL} from './cards.js'

export function beginFinish(g){
  let starts
  for(const u of g.units){
    if(u.side!=='z'||u.hp<=0||u.x>1.25||u.key==='grave')continue
    ;(starts??=Object.create(null))[u.uid]=u.x
  }
  if(starts)g.finishCheck={starts,targets:g.targets.slice(),needed:GOAL-g.p.stat.broken,hits:[],door:1}
}
export function entryTime(check,u,edge){
  if(!check)return
  const x=check.starts[u.uid]
  const fraction=x==null?1:x<=edge?0:u.x>=x?1:(x-edge)/(x-u.x)
  check.door=Math.min(check.door,fraction)
}
export function photoFinish(check){
  if(!check||check.needed<=0)return 'p'
  // Projectiles are normally stepped in storage order. Use the fractional
  // contact times for simultaneous wins, even with several hits on one target.
  const {targets,hits,door}=check
  let n=check.needed
  hits.sort((a,b)=>a.f-b.f)
  for(const {y,d,f} of hits){
    if(targets[y]<=0)continue
    targets[y]-=d
    if(targets[y]<=0&&--n===0){
      // Exact ties follow the shared step order: projectile, then doorway.
      return f<=door+1e-9?'p':'z'
    }
  }
  return door<1?'z':'p'
}
