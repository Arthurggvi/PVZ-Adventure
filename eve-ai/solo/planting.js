import {CARDS as C,TICK_RATE as HZ,BASE,TARGET_HP} from '../shared/cards.js'
import {price} from '../shared/tarot.js'
import {fire,pace,intercept,life} from './board.js'
import {funds} from './finance.js'
import {profile,timeToBreak} from './output.js'
import {clamp} from './random.js'

const cycle=C[BASE.p].cd,stake=C[BASE.p].cost,span=C[BASE.z].cd

// Estimate the fraction of the first contact that the new gun can stop.
// Contact with a producer or the gun itself matters before the doorstep.
function cover(g,r,c){
  const v=r.lead,k=c.id
  if(!v||r.cart<0||r.trap||r.first<c.x+.5||v.air&&!C[k].antiAir)return 0
  const eta=intercept(g,v),level=g.p.levels[k]||0,q=profile(k,level)
  const front=Math.max(c.x,...r.p.filter(a=>a.x<r.first&&C[a.key].producer).map(a=>a.x))
  const travel=Math.max(0,eta.x-front-.4)/Math.max(.1,pace(g,v))+eta.wait
  const missing=Math.min(r.mass,life(g,v))-r.guard*travel
  if(missing<=0)return 0
  const add=Math.max(0,travel-q.delay)*fire(g,{key:k,x:0,level})*(1+q.control*.75)
  const result=clamp(add/missing,0,1)
  return result*(.6+.4*result)*(.9+r.farms*.27)
}

// A slow first shooter cannot race a cheap opening attack. Once income
// is established, briefly wait for visible contact before picking a lane.
// Keep weak follow-up shots from delaying the first large payout.
export function planting(g,o,list){
  if(!list.length||g.sudden||o.threat<10||o.age>4*cycle||g.p.stat.broken>=2)return
  const p=g.p,early=!o.rows.some(r=>r.fire)&&o.farms>=3
  const wait=early&&o.age<2.4&&!o.rows.some(r=>r.lead)&&g.z.deck.some(k=>{
    const d=C[k]
    return d.speed&&d.initial===0&&d.cost<=stake&&!d.edge&&!d.enemy
  })
  const due=p.deck.includes('bloom')&&!p.stat.byCard.bloom?Math.max(0,(p.cd.bloom-g.tick)/HZ):Infinity
  const free=due<cycle*1.6?funds(g,'p',due).mean-price(g,'p','bloom'):Infinity
  for(const a of list){
    const c=a.cmd,k=c.id,r=o.rows[c.y],d=C[k]
    if(c.kind!=='play'||!r||!d.line||d.quick||d.trap||r.open&&r.lead||d.mushroom)continue
    const cost=price(g,'p',k)
    if(!cost)continue
    const time=timeToBreak(k,TARGET_HP,false,p.levels[k]||0)
    // 首门火力面对已显形的攻势时，比较拦截收益。提高单发伤害后
    // 不能因拆靶略快于一轮生产就忽略这条受威胁的实线。
    if(time<=1.2*span&&!(early&&r.lead))continue
    if(wait){a.score=0;continue}
    const interceptable=cover(g,r,c)
    if(o.age<cycle*3)a.score+=stake*(early?4.2:2.35)*interceptable
    if(free<cost&&time>1.8*span&&!early&&interceptable<.64)a.score=0
  }
  list.sort((a,b)=>b.score-a.score)
  while(list.length&&list.at(-1).score<35)list.pop()
}
