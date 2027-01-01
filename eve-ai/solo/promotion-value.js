// Evaluate the next rank, not an archetype's permanent priority.
// One table contains controlled lane deltas. Economy, deployment windows,
// awakenings and off-file support are evaluated from the public position.
import {STAR_INTERVAL} from '../shared/chess.js'
import {guards} from '../shared/pace.js'
import {CARDS as C,BASE,SUDDEN,START_FUNDS,TICK_RATE as HZ,ROWS,others} from '../shared/cards.js'
import {units,seconds} from '../shared/promotion-book.js'
import {stat,promotedAwake} from '../shared/promotions.js'
import {cooldown as recharge} from '../shared/battle.js'
import {funds} from './finance.js'
import {price} from '../shared/tarot.js'
import {promotionPreview} from '../shared/career-time.js'
import {RULE_VERSION} from '../shared/version.js'
import {incomeRate,CROP_FIRST,CROP_NEXT,AUTO} from '../shared/drops.js'
import {boost} from '../shared/overtime.js'
import {promotions} from './promotion-data.js'
import {scout} from './scouting.js'
import {clamp} from './random.js'
import {output} from './output.js'

const sat=x=>clamp(x,0,1)
const mean=a=>(a[0]+a[1])/200
const layers=seconds.length
const matchups=Object.create(null)
if(promotions.rules===RULE_VERSION)for(const s of ['p','z']){
  const foe=Object.keys(promotions[others(s)])
  for(const [k,bytes] of Object.entries(promotions[s])){
    const values=atob(bytes)
    if(values.length!==foe.length*layers)continue
    const prior=Array(layers).fill(0),matrix=Object.create(null)
    for(let j=0;j<foe.length;j++){
      const v=Array(layers)
      for(let n=0;n<layers;n++){
        v[n]=(values.charCodeAt(j*layers+n)-128)/100
        prior[n]+=v[n]/foe.length
      }
      matrix[foe[j]]=v
    }
    matchups[k]={prior,matrix}
  }
}
export function matchupGain(k,lv,opponents){
  const block=matchups[k]
  if(!block||!Number.isFinite(block.prior[lv]))return 0
  let value=block.prior[lv]*3,weight=3
  for(const card of opponents){
    const row=block.matrix[card]
    if(row){value+=row[lv];weight++}
  }
  return value/weight
}
function purchase(g,s,key){
  const {before,after}=promotionPreview(g,s,key)
  return {fee:price(after,s,key),cooldown:recharge(after,key)/HZ,
    oldFee:price(before,s,key),oldCooldown:recharge(before,key)/HZ}
}
function statistic(key,lv,k){
  return stat({key,level:lv+1},k)/Math.max(.01,stat({key,level:lv},k))-1
}
export function promotionContext(g,s,o){
  const p=s==='p',team=g[s],opponents=g[others(s)].deck
  const production=p?o.farms:o.graves
  const openings=p?o.rows.filter(r=>r.first>4&&r.p.length<4).length:
    o.rows.filter(r=>r.fire<output.pea.focus&&r.graves.length<2).length
  const risk=p?o.threat:o.finish
  const danger=p||g.p.stat.broken>=2?risk:Math.max(15,risk)
  const income=incomeRate(g,s),rate=boost(g)*income
  const normal=mean(CROP_NEXT)/rate
  const gross=Math.max(0,(funds(g,s,normal).mean-team.money)/normal)
  const window=clamp(normal*2+Math.min(30,danger*.5),C[BASE[s]].cd,normal*3.5)
  return {p,team,opponents,production,openings,risk,danger,gross,window,rate}
}
// Value only future deployments. Levelling a farm never changes another
// farm already on the board. The first rank saves money at placement;
// a production bonus must survive long enough to be collected. Discount
// distant deployments, and stop adding new ones at overtime.
export function recurring(g,s,o,ctx,key){
  if(s!=='p'||key!==BASE.p||g.sudden)return 0
  const {team,rate}=ctx,lv=team.levels[key]||0
  if(lv>=2||!g.guard)return 0
  const cd=Math.max(1,C[key].cd)
  const wait=Math.max(seconds[lv],((team.cd[key]||0)-g.tick)/HZ)
  const left=(g.start+SUDDEN-g.tick)/HZ-wait
  const horizon=STAR_INTERVAL/HZ
  if(left<=0||o.finish<4&&g.p.stat.broken>=2)return 0
  const safe=guards(g,s)>0?1:sat((ctx.danger-wait)/horizon)
  const uses=team.stat.byCard[key]||0
  const flow=sat((uses+1)/(1+o.age/cd))
  const need=sat((ROWS*2-ctx.production)/ROWS)
  const repeat=flow*(.65+.35*need)
  // Integrate a diminishing return over the remaining deployments.
  // Ignore crops that would land after the first attacker arrives.
  const span=4*horizon,casts=repeat*span*(-Math.expm1(-left/span))/cd
  const base=C[key].cost,step=purchase(g,s,key)
  const current=Math.max(0,step.oldFee-step.fee)
  let gain=current
  if(lv){
    const cycle=mean(CROP_NEXT)/rate,first=mean(CROP_FIRST)/rate
    const turns=o.rows.reduce((total,r)=>{
      const time=Math.min(r.eta,left*.5+cd)
      return total+sat(time/first)+sat((time-first)/cycle)
    },0)/ROWS
    gain+=base/2*statistic(key,lv,'sun_value')*turns
  }
  return safe*casts*gain
}
export function promotionValue(g,s,o,ctx,key){
  const {p,team,opponents,production,openings,risk,danger,gross,window,rate}=ctx
  const lv=team.levels[key]||0,d=C[key],v=scout[key],step=units[key]?.steps[lv]
  if(!step||!seconds[lv]||g.sudden&&(d.economy||d.producer))return 0
  const {fee,cooldown,oldFee,oldCooldown}=purchase(g,s,key)
  const remaining=(Math.max(team.cd[key]||0,team.nextPlay||0)-g.tick)/HZ
  const expense=fee+(d.mushroom&&!promotedAwake(key,lv+1)?C.coffee.cost:0)
  const funded=Math.max(0,(expense-team.money)/Math.max(1,gross))
  const wait=Math.max(remaining,seconds[lv],funded)
  const pace=Math.max(1,cooldown,expense/Math.max(1,gross))
  const casts=Math.max(0,(window-wait)/pace)
  const uses=team.stat.byCard[key]||0
  const confidence=sat((uses+1.5)/(1+o.age/Math.max(1,d.cd)))
  const likely=expense>team.money&&funded>window?0:sat((casts+1)/3)*(.74+.26*confidence)
  const urgency=1/(1+seconds[lv]/Math.max(4,danger))
  const currency=(oldFee-fee)/START_FUNDS
  const haste=1-cooldown/Math.max(.05,oldCooldown)
  const awake=d.mushroom&&promotedAwake(key,lv+1)&&!promotedAwake(key,lv)
  const direct=matchupGain(key,lv,opponents)
  let benefit=direct*4+currency*1.4+haste
  if(p){
    const multi=(stat({key,level:lv+1},'max_health',d.hp)/Math.max(1,stat({key,level:lv},'max_health',d.hp))-1)
    benefit+=(v.wall?.6:.22)*multi+statistic(key,lv,'damage')+statistic(key,lv,'attack_rate')
    if(awake){
      const free=team.deck.includes('coffee')?.33:1
      benefit+=free*(v.line||v.farm?1.4:.65)
    }
    // Single-file experiments cannot see a new adjacent lane or extra range.
    for(const a of step.effects||[]){
      if(a.kind==='melon_scatter')benefit+=sat(o.rows.filter(r=>r.flag||r.mobs.length).length/3)
      if(a.kind==='snapdragon_range')benefit+=.8*sat(o.rows.filter(r=>r.lead||r.open).length/2)
      if(a.kind==='coffee_area')benefit+=.28*Math.min(3,o.plants.filter(u=>u.asleep).length)
    }
    if(d.requires&&!o.plants.some(u=>u.key===d.requires)&&!team.deck.includes(d.requires))return 0
    if(d.mushroom&&!awake&&!promotedAwake(key,lv)&&!team.deck.includes('coffee')&&!d.requires)
      benefit*=.25
  }
  if(d.economy||d.producer&&!d.quick&&d.producer!=='feed'){
    const cycle=mean(CROP_NEXT)/rate
    const initial=mean(CROP_FIRST)/rate+AUTO/100
    const viable=Math.max(0,window-wait-initial)
    const harvests=viable?1+viable/cycle:0
    const extra=statistic(key,lv,'sun_value')
    const turn=sat((risk-wait)/cycle)*sat(openings/2)
    benefit+=turn*(.35+1.1*sat((ROWS+1-production)/ROWS)+extra*harvests*.35)
    if(!harvests||!openings)benefit*=.55
  }
  const tempo=1/(1+Math.max(0,wait-seconds[lv])/Math.max(1,window))
  const activity=.5*v.impact+.2*v.siege+.3*v.repeat
  const potential=step.special ? .23+activity*.24 : .13*activity
  const value=clamp(benefit+potential,-.25,1.65)
  return (37+Math.min(24,uses*7)+23*activity+106*value*likely*tempo)*(.56+.44*urgency)
}
