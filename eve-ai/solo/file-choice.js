// Revisit *where* to put the already selected marcher. A 3 s tactical
// tree can see an explosion, but most first waves have barely emerged.
// Compare only the same purchase under two equal, bounded response plans.
import {act,advance} from '../shared/match.js'
import {CARDS as C,BASE,ROWS,TICK_RATE as H,FRONT} from '../shared/cards.js'
import {clamp} from './random.js'
import {perception} from './perception.js'
import {scout} from './scouting.js'
import {windowEnds} from './open-pressure.js'

const cycle=C[BASE.p].cd
const stake=C[BASE.z].cost
function contact(o,cmd){
  const v=scout[cmd.id],d=C[cmd.id]
  const row=o.rows[cmd.y],from=d.edge?FRONT+2.9:cmd.x
  const travel=(from-Math.max(0,row.reach)-.35)/d.speed
  return Math.min(v.crossing,v.delay+Math.max(0,travel))
}
function project(edge,seconds,b,deck,from,press,choose,evaluate){
  // Each branch was created by the regular sampler from public observation
  // and advanced five ticks. Never call a nested search or touch the real RNG.
  const g=JSON.parse(edge.base),end=from+Math.ceil(seconds*H)
  const move=side=>{
    if(g.phase!=='battle')return
    const plant=side==='p'
    const cmd=choose(perception(g,side),side,b,plant,press&&plant)
    if(cmd)act(g,side,cmd)
  }
  let exchanged=false
  while(g.phase==='battle'&&g.tick<end){
    move('p')
    if(g.phase!=='battle')break
    if(exchanged||g.z.tarot==='sun')move('z')
    if(g.phase!=='battle')break
    exchanged=true
    // The engine continues to run at 20 Hz. Only reply selection is sparse.
    advance(g,Math.min(end-g.tick,Math.round(H*(press?1:1.5))))
    if(g.events.length>48)g.events.length=0
  }
  b.visits++
  return evaluate(perception(g,'z'),'z',deck,from)
}
export function resolveFile(g,o,b,anchor,edges,deck,choose,evaluate){
  if(!anchor?.file||anchor.won||anchor.lost||!anchor.n||!anchor.base)return anchor
  const rivals=edges.filter(a=>a!==anchor&&a.file&&a.n&&a.base&&a.cmd.id===anchor.cmd.id&&
    a.lost===0&&a.file.clear>.2&&a.rank>=anchor.rank-2*stake)
  if(!rivals.length)return anchor
  const dist=a=>Math.abs(anchor.file.y-a.file.y)/(ROWS-1)
  const merit=a=>a.rank+dist(a)*stake
  rivals.sort((a,b)=>merit(b)-merit(a))
  const tries=[anchor,...rivals.slice(0,2)]
  const time=clamp(Math.max(...tries.map(q=>contact(o,q.cmd)))+.2*cycle,cycle,windowEnds+cycle*.25)
  const plan=(a,press)=>project(a,time,b,deck,g.tick,press,choose,evaluate)
  // A sequential second pass contains the worst-case cost on phones. A
  // challenger must beat the original in the normal branch before spending
  // two more searches on the accelerated reply. Stay put on weak evidence.
  const base=plan(anchor,false)
  let best,delta=0,meritGap=0
  for(const q of tries.slice(1)){
    const diff=plan(q,false)-base
    const gain=diff+.4*(q.rank-anchor.rank)-stake*.12
    if(gain>meritGap){meritGap=gain;best=q;delta=diff}
  }
  if(!best)return anchor
  const pressure=plan(best,true)-plan(anchor,true)
  if(pressure<-2*stake)return anchor
  const support=.34*(delta+pressure)+.32*Math.min(delta,pressure)
  return support+.4*(best.rank-anchor.rank)>stake*.12?best:anchor
}
