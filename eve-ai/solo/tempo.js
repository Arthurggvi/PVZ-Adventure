// Stop a cycle of paying for farms and one-shot diversions while no unit
// ever approaches the house. Evaluate the next affordable wave on public
// arrivals, not the match's hidden drop or crop clocks.
import {CARDS as C,TICK_RATE as HZ} from '../shared/cards.js'
import {front,price} from '../shared/tarot.js'
import {available,KNIGHT,QUEEN,BISHOP} from '../shared/chess.js'
import {funds} from './finance.js'
import {sum} from './random.js'

const runner=k=>C[k].speed>0&&!C[k].enemy&&!C[k].producer
const clears=k=>['explorer','icecar','jack','hazePack','giant'].includes(k)
export function pressureClock(g,b){
  if(b.side!=='z'||b.level!==3||g.phase!=='battle')return
  const a=g.z,plays=a.stat.byCard
  const q=b.pace??={combat:0,last:g.start,lastBreak:g.start,broke:0,seen:-1}
  if(q.seen!==a.stat.plays){
    const next=sum(Object.keys(plays),k=>runner(k)?plays[k]:0)
    if(next>q.combat){q.combat=next;q.last=g.tick}
    q.seen=a.stat.plays
  }
  if(a.stat.broken!==q.broke){q.broke=a.stat.broken;q.lastBreak=g.tick}
}
function angle(g,o,r,k,jump){
  if(r.cart<0)return -1000
  const d=C[k],leap=(d.leap||k==='pogo')&&!r.p.some(u=>u.key==='tall')
  const flame=k==='explorer'&&!r.p.some(u=>u.key==='snow')
  const gap=Math.max(.1,d.speed||.2)
  const from=d.edge?8.94:front(g,'z',r.y,k)
  const range=Math.max(0,from-Math.max(0,r.reach)-.4)
  const heat=sum(o.plants,u=>{
    if(u.key!=='snap'||u.asleep||u.stun>g.tick+60||Math.abs(u.y-r.y)>1)return 0
    const exposure=Math.min(from-u.x+.25,u.level?4.25:2.25)
    return Math.max(0,exposure)*20.8/gap
  })
  const loss=(d.air?r.air:r.fire)*range/gap+heat
  const survives=loss<d.hp+Math.min(r.cover,500)
  const breach=flame||leap||d.air||clears(k)
  const blockers=(r.walls*24+Math.min(38,r.shield/85))*(breach?.12:1)
  const fast=gap>=.36
  return (r.open?72:16)+(r.cart>0&&r.mobs.length?-35:0)+(survives?15:-45)-blockers-
    Math.min(55,loss*31/Math.max(1,d.hp))-r.fire*.37+
    (breach&&r.p.length?27:0)+(fast?16:0)+(jump&&flame&&r.p.length?55:0)+
    (r.flag&&r.fire&&survives?19:0)
}
export function counterPush(g,o,b,list){
  const q=b.pace,a=g.z
  if(!q||o.age<20||g.sudden||g.spar?.style==='guard'||g.p.stat.broken>=2&&o.finish<17||
    o.threat<11||o.finish<4||a.strike||a.return)return
  const quiet=(g.tick-q.last)/HZ,stuck=(g.tick-q.lastBreak)/HZ
  if(quiet<9&&stuck<37)return
  if(a.tarot==='sun'&&a.money<50||o.graves<3&&!o.holes&&stuck<40)return
  const support=available(g,'z',KNIGHT)||available(g,'z',QUEEN)||available(g,'z',BISHOP)
  const horizon=Math.min(9,Math.max(0,o.finish-3))
  const budget=funds(g,'z',horizon)
  let best=null
  for(const k of a.deck){
    if(!runner(k)||a.cd[k]>g.tick+horizon*HZ)continue
    const cost=price(g,'z',k)
    if(cost>budget.mean+4)continue
    const wait=Math.max(0,(a.cd[k]-g.tick)/HZ,(cost-a.money)*horizon/Math.max(1,budget.mean-a.money))
    for(const r of o.rows){
      const score=angle(g,o,r,k,support)-wait*2.4-cost*.08+
        (cost>=75&&stuck>29?19:0)+(k==='yeti'&&r.open?18:0)
      if(score>(best?.score??32))best={k,score,y:r.y,cost,wait}
    }
  }
  if(!best)return
  const ready=best.wait===0&&list.some(({cmd})=>cmd.id===best.k)
  const target=ready&&list.some(({cmd})=>cmd.id===best.k&&cmd.y===best.y)
  for(const entry of list){
    const {cmd}=entry
    if(cmd.kind!=='play')continue
    const r=o.rows[cmd.y],k=cmd.id,cost=price(g,'z',k)
    if(ready&&k===best.k&&(!target||cmd.y===best.y)){
      entry.score+=Math.min(155,64+quiet*2+best.score*.39)
      continue
    }
    // Leave urgent saves, free plays and forced wins available to the solver.
    if(!cost||r.flag&&r.finish<Math.max(8,best.wait+4)||r.open&&runner(k)&&C[k].speed>=.36||
       r.open&&r.lead&&C[k].enemy||entry.score>390)continue
    if(!ready&&best.wait>0&&a.money-cost<best.cost&&
       (quiet>=12||stuck>=40&&o.graves>=4)&&entry.score<270)entry.score=0
    else if(!runner(k)&&quiet>12)entry.score-=45
  }
}
