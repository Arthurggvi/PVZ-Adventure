// A paid chess move competes with a complete deployment, including its
// prerequisites. Keep the next front affordable, not a fixed wallet floor.
import {CARDS as C,BASE,TICK_RATE as H,GOAL} from '../shared/cards.js'
import {skillPrice,starGap,starsFor,PAWN} from '../shared/chess.js'
import {critical} from './rollout.js'
import {scout} from './scouting.js'
import {playWindow} from './window.js'
import {portfolio} from './harvest.js'
import {funds} from './finance.js'

export function budget(g,s,o){
  const player=g[s],p=s==='p'
  const gaps=o.rows.filter(r=>p?r.flag&&!r.fire||r.open&&!r.guard&&r.lead:
    r.flag&&r.fire&&!r.load||r.open&&!r.mobs.length)
  const flow=p?o.farms:o.graves
  const build=flow<GOAL
  if(!gaps.length&&!build)return 0
  const gap=starGap(starsFor(g,s))/H,cap=Math.max(C[BASE[s]].cd,gap)
  const turn=playWindow(g,s,cap)
  const by=portfolio(g,s,o,cap).value
  const at=t=>Math.max(0,funds(g,s,t,by).mean-player.money)
  let first=Infinity,farm=0
  for(const id of player.deck){
    const v=scout[id]
    if(!v)continue
    const base=id===BASE[s]
    if(!base&&!(p?v.line:v.mobile||v.wave))continue
    if(base?!build:!gaps.length)continue
    for(const q of turn.options(id)){
      if(!q.steps.length||q.fee<=0||q.due>cap)continue
      const due=Math.max(gap,q.due)
      const commit=Math.max(0,q.fee-at(due))
      if(base)farm=commit
      else first=Math.min(first,commit)
    }
  }
  return Math.max(farm,Number.isFinite(first)?first:0)
}
export function treasury(g,s,o,list){
  const team=g[s],fee=skillPrice(team)
  if(!fee||g.sudden||!list.some(a=>a.cmd.kind==='skill'&&!a.cmd.follow&&a.cmd.sign!==PAWN))return
  const race=critical(g,o)
  if(race.p||race.z||team.strike||team.return||g.p.cast||g.z.cast)return
  if(team.money-fee>=budget(g,s,o))return
  for(let i=list.length-1;i>=0;i--){
    const c=list[i].cmd
    if(c.kind==='skill'&&!c.follow&&c.sign!==PAWN&&!list[i].breakthrough)list.splice(i,1)
  }
}
