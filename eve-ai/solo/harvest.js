// Present value of planting, harvesting and denying the same square. A farm
// is a stream of payouts, not a counter. The public drop clock gives ranges.
// Never look at an actual producer's hidden cd, cropOffset or at the next roll.
import {CARDS as C,TICK_RATE as HZ} from '../shared/cards.js'
import {price} from '../shared/tarot.js'
import {AUTO,CROP_FIRST,CROP_NEXT,incomeRate} from '../shared/drops.js'
import {boost} from '../shared/overtime.js'
import {pace,intercept,life,crush} from './board.js'
import {windowCS,harvestCS} from './cadence.js'
import {clamp,sum} from './random.js'

export const farm=k=>k==='sun'||k==='grave'||k==='sunshroom'||k==='twin'
const mean=t=>(t[0]+t[1])/200
const rate=(g,s)=>boost(g)*incomeRate(g,s)
const threat=(g,s,k)=>g[s].deck.includes(k)&&g[s].cd[k]-g.tick<=9*HZ&&g[s].money+50>=price(g,s,k)
function arrivals(g,r,x){
  // Forecast when the first remaining attacker can actually reach this
  // square, accounting for intervening bodies, movement and likely attrition.
  let time=Infinity
  for(const u of r.mobs){
    if(u.air&&!r.p.some(v=>v.key==='tall')||u.reverse||u.retreat)continue
    const {x:from,wait}=intercept(g,u),speed=pace(g,u)
    if(from<x-.38||speed<.03)continue
    const walk=wait+Math.max(0,from-x-.36)/speed
    const cover=sum(r.p,v=>v.x>x&&v.x<from+.38&&!v.echo?life(g,v):0)
    const bite=crush(u)||C[u.key].leap?0:Math.min(55,cover/(100*Math.max(1,r.mobs.length)))
    const dt=walk+bite
    if(r.guard>0&&dt*r.guard*.72>r.mass)continue
    time=Math.min(time,dt)
  }
  return time
}
function lifetime(g,s,o,x,y,hp,existing){
  const r=o.rows[y]
  if(s==='p'){
    const incoming=arrivals(g,r,x)
    const ready=threat(g,'z','bungee')||threat(g,'z','flyer')
    const protectedBy=o.plants.some(v=>v.key==='umbrella'&&Math.abs(v.x-x)<=1&&Math.abs(v.y-y)<=1)
    const risk=(r.open?1:0)+(x>=3?2:0)+(r.lead?1:0)+(ready&&!protectedBy?.8:0)
    return Math.min(incoming+hp/Math.max(100,100*r.mobs.length),Math.max(25,126-risk*19))
  }
  if(r.p.some(v=>v.key==='gravebuster'&&v.x===x))return 0
  const front=sum(r.graves,u=>u.x<x?life(g,u):0)+.63*r.cover
  const lifeSpan=r.fire>0?(front+hp)/Math.max(1,r.fire):Infinity
  const dig=threat(g,'p','gravebuster')
  const loss=(!r.flag?15:0)+(dig?24:0)+(x<8?14:0)+(r.graves.length>(existing?1:0)?6:0)
  return Math.min(lifeSpan,Math.max(24,125-loss))
}
const amount=(k,level,t,u,n)=>{
  if(k==='twin')return 50
  if(k==='sunshroom')return Math.round((u?.grown||t>=100?25:15)*(level>=2?1.5:1))
  return (level>=2?50:25)+(level>=3?Math.min(100,(u?.cropBonus||0)+15*n):0)
}
// Expected discounted stream, time-to-payback and money available for the
// next combination. At most four normal harvests are worth projecting.
export function streamValue(g,s,o,{key,x,y,level=0,unit,wait=0,price:paid=0,horizon=92,plan=true}){
  const mul=rate(g,s),hp=unit?life(g,unit):C[key].hp
  const alive=lifetime(g,s,o,x,y,hp,!!unit)
  const first=unit&&!unit.asleep?(plan?harvestCS(g,unit):windowCS(g,unit)):CROP_FIRST.map(t=>t/mul)
  const gap=mean(CROP_NEXT)/mul,lead=wait+AUTO/100
  const age=unit?(g.tick-unit.born)/HZ:0
  let gross=0,pv=0,immediate=0,payback=Infinity
  for(let i=0;i<6;i++){
    const from=first[0]/100+lead+gap*i,to=first[1]/100+lead+gap*i
    const at=(from+to)/2
    const limit=Math.min(horizon,alive+AUTO/100)
    if(limit<from)break
    const p=to<=limit?1:clamp((limit-from)/Math.max(.01,to-from),0,1)
    const gain=amount(key,level,at+age,unit,i)*p
    gross+=gain;pv+=gain/(1+at*.004)
    if(at<=18)immediate+=gain
    if(payback===Infinity&&gross>=paid)payback=at
  }
  return {gross,net:pv-paid,immediate,payback,alive,due:mean(first)+lead}
}
export function portfolio(g,s,o,horizon,plan=true){
  const out={gross:0,incoming:0,units:0,flow:0,value:new Map()}
  for(const u of s==='p'?o.plants:o.horde){
    if(!farm(u.key)||u.side!==s||u.echo||u.dukeGrave||u.asleep&&!u.waking)continue
    const wait=u.waking?Math.max(0,(u.waking-g.tick)/HZ):0
    const v=streamValue(g,s,o,{key:u.key,x:u.x,y:u.y,level:u.level||0,unit:u,wait,horizon,plan})
    out.value.set(u.uid,v)
    out.gross+=v.gross;out.incoming+=v.immediate
    out.units++;out.flow+=Math.min(2.4,v.gross/Math.max(25,25*clamp(horizon/30,1,3)))
  }
  return out
}
