// Estimate the value of advancing this particular hand slot across
// future deployments. Skills do not retroactively change units on board.
// Future offers are priced as a distribution. No seed or hidden clock.
import {CARDS as C,BASE,GOAL,SUDDEN,TICK_RATE as HZ} from '../shared/cards.js'
import {STAR_INTERVAL} from '../shared/chess.js'
import {seconds} from '../shared/promotion-book.js'
import {tierOf,ruleOf} from '../shared/promotions.js'
import {guards,heavySaving} from '../shared/pace.js'
import {scout} from './scouting.js'
import {output} from './output.js'
import {matchupGain} from './promotion-value.js'

const sat=x=>Math.min(1,Math.max(0,x)),span=STAR_INTERVAL/HZ,coin=C[BASE.z].cost
const packet=output.pea.focus
const health=k=>Math.max(1,C[k].hp-(C[k].deathHP||0))
function pressureAt(key,level,dps){
  const q={key,level},a=tierOf(q),r=ruleOf(q)
  const base=health(key)
  const hp=a?Math.max(1,a.body+a.armor-a.death+(a.spawnArmor||0)):base
  const speed=r?.base_speed||r?.speed||1
  const advance=Math.min(span,scout[key].crossing/Math.max(.5,speed))
  const recover=Math.min(dps,r?.heal||0)*advance
  const protectedHP=hp+recover+Math.min(1,r?.immunity||0)*dps
  const bite=(a?.bite||1)*(r?.bite||r?.bite_factor||1)
  const delivered=sat(1-dps*advance/protectedHP)
  return {hp:protectedHP,hold:sat(protectedHP/(advance*dps)),delivered,bite}
}
export function veteran(g,o,ctx,key){
  const d=C[key],v=scout[key],a=g.z,t=g.tick,lv=a.levels[key]||0
  if(a.tarot==='star'||!v.mobile||v.farm||v.direct||d.boss||!seconds[lv]||!tierOf({key,level:lv+1})||g.sudden)return 0
  if(g.p.stat.broken>=GOAL-1&&o.finish<seconds[lv]+C[BASE.z].cd||o.threat<5)return 0
  const deadline=(g.start+SUDDEN-t)/HZ
  const clock=guards(g,'z')?deadline:Math.min(deadline,o.finish)
  const remaining=Math.max(0,((a.cd[key]||0)-t)/HZ)
  const wait=Math.max(seconds[lv],remaining)
  if(clock<=wait)return 0
  const cost=Math.max(coin/2,d.cost-heavySaving(d,Math.min(span,d.cd)))
  const earnings=Math.max(1,ctx.gross)
  const debt=Math.max(0,cost-a.money)/earnings
  const first=Math.max(debt,wait)
  if(first>=clock)return 0
  // Use realised exposure to this card, with a prior for a just-unlocked
  // threat. A 550-cost vehicle is not available on every cooldown.
  const uses=a.stat.byCard[key]||0
  const available=Math.max(0,o.age-d.initial)
  const played=sat((uses+1)/(2+available/d.cd))
  const share=sat(earnings*d.cd/(cost*2))
  const repeat=(played+share)/2
  const dps=Math.max(packet*2,...o.rows.map(r=>r.fire*.75))
  // A normal offer takes one piece from each pair. Use the mean
  // opportunity gap. The realised offer is still checked by available().
  const offer=span*2
  const planned=Math.min(6*span,clock)
  let income=0,prior=pressureAt(key,lv,dps)
  for(let j=lv;j<seconds.length;j++){
    const ready=Math.max(first,(j-lv)*offer+seconds[j])
    if(ready>=planned)break
    const after=pressureAt(key,j+1,dps)
    const gain=Math.max(0,after.hp/prior.hp-1)
    const reach=Math.max(0,after.delivered-prior.delivered)
    const bite=Math.max(0,after.bite/prior.bite-1)*after.delivered
    const tested=matchupGain(key,j,ctx.opponents)
    const yieldPerCast=Math.max(0,gain*.55+reach*.6+.25*sat(bite)+tested)
    const rounds=repeat*(planned-ready)/d.cd
    const viability=sat(span/v.crossing)*(.5+.5*after.hold)
    income+=coin*2*yieldPerCast*rounds*viability/(1+j-lv)
    prior=after
  }
  return income
}
