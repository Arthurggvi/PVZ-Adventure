// Incremental contribution of an alternative pick. Every statistic is
// available at this turn of BP, before future picks or later bans.
import {BASE,CARDS as C,START_FUNDS as bank,ROWS,slots,others} from '../shared/cards.js'
import {SUN_DISCOUNT} from '../shared/tarot.js'
import {scout} from './scouting.js'
import {reach} from './afford.js'
import {output} from './output.js'

const sat=x=>Math.min(1,Math.max(0,x)),num=x=>Number(!!x)
export const pickAxes=[
  'setup','reload','first','tempo','direct','core','heavy','strike','impact','wall','answer','upgrade',
  'baseReady','disabled','enables','wake','producer','travel','flank','air','breach','block','line','control',
  'extraFire','multi','pack','target','safe','fear','counters','coverage','newCounter','multiplier','answerGain',
  'spawn','cash','reserve','credit','lateCredit','unseen','funded','withFarm','incomeGap','stalled','synergy',
  'solar','death','star','world','cheapTax','frequency','cuts','recycle','health','shields',
  'clock','spare','wallNeed','quickNeed','gap','intensity','discount','sunSpare','free','purpose','shelter',
  'rivalRush','againstWide','rivalLate','rivalIncome','rivalAir','opponentPicks','response','deal'
]
export function pickVector(g,s,x,k){
  const v=scout[k],d=C[k],q=output[k],base=C[BASE[s]],opp=others(s)
  const {hand,foe,space,us,them,team,answers,table,speed,ceiling}=x
  const solar=team.tarot==='sun',death=team.tarot==='death',star=team.tarot==='star',world=team.tarot==='world'
  const cost=v.setup+(team.tarot==='strength'&&hand.length===1?d.cost:0)
  const area=output.pea.focus
  const heavy=cost>bank
  const reachNow=reach(table,d),late=reach(table,d,true)
  const fire=q?.focus||0
  let top=0,cover=0,risk=0,counters=0,use=0
  for(const z of foe){
    if(C[z].economy)continue
    const edge=v.edge[z]||0,prior=answers[z]||0
    risk=Math.max(risk,-edge)
    counters+=Math.max(0,edge)
    top=Math.max(top,edge)
    use+=Math.max(0,edge-prior)
    cover+=Math.max(0,edge)*(1-prior)
  }
  let volley=0,ends=0,solid=0,simple=0,free=0
  for(const id of hand){
    const w=scout[id],c=C[id],f=output[id]
    if(c.economy)continue
    if(!c.mushroom||hand.includes('coffee')){
      volley=Math.max(volley,f?.focus||0);ends=Math.max(ends,f?.uncovered||0);solid=Math.max(solid,f?.pack||0)
    }
    if(c.cost<=base.cost&&c.cd<=base.cd)simple++
    if(!c.cost)free++
  }
  const low=sat(1-d.cost/bank),fast=sat(base.cd/d.cd)
  const repeat=low*fast*sat(1-d.initial/(4*base.cd))
  const demand=sat((cost-bank)/(2*bank)),cash=sat(ceiling/Math.max(1,cost+base.cost))
  const available=sat((ceiling-cost)/Math.max(bank,cost))
  const tempo=sat(them.tempo/(1+us.tempo))
  const cheapNeed=sat(1-simple/3)
  const discounted=SUN_DISCOUNT*Math.max(0,hand.length+space-2)
  return [
    sat(cost/(3*bank)),sat(d.cd/60),sat(d.initial/45),v.tempo,num(v.direct),num(v.core),num(heavy),
    num(v.strike),v.impact,num(v.wall),v.stop,num(d.requires),num(d.requires&&hand.includes(d.requires)),
    num(d.requires&&!hand.includes(d.requires)||d.mushroom&&!hand.includes('coffee')&&d.cost),
    sat((x.missing[k]||0)/2),num(d.mushroom),num(v.farm),sat(v.crossing/45),v.flank,num(v.air),
    v.breach,v.shield,num(d.line),sat(q?.control||0),sat((fire-volley)/area),
    sat(((q?.files||0)-fire)/(area*2)),sat(((q?.pack||0)-solid)/(area*3)),sat(((q?.uncovered||0)-ends)/area),
    1-risk,risk,Math.min(1,counters/3),sat(cover/2),sat(use),top,sat(v.stop*(1-us.answers/3)),
    sat(v.wave/(ROWS*2)),cash,available,reachNow,late,(1-late)*demand,demand*available,
    num(us.farm)*demand,(1-speed)*demand,sat(1-available)*demand,
    num(v.upgrades?.some(u=>hand.includes(u))),num(solar),num(death),num(star),num(world),
    cheapNeed*low,repeat,num(solar)*repeat,num(death)*fast,sat(v.hp/C.grave.hp),num(v.shield&&!us.wall),
    sat(base.cd/Math.max(d.cd,1))*sat(1-d.initial/50),sat(space/3),sat(1-us.wall),
    cheapNeed*fast,num(heavy)*tempo,sat(them.tempo/3),num(solar)*sat(discounted/Math.max(1,d.cost)),
    num(solar&&free===0&&!d.cost),num(!d.cost),
    sat(v.siege*sat(1-us.late/2)),sat(v.stop*tempo),sat(them.tempo/2),
    sat((q?.cross||0)/area)*sat(them.mobile/3),sat(them.late/2),sat(them.farm),sat(them.air),
    sat(foe.length/slots(g,opp)),sat(them.tempo*repeat),sat(v.power*.5+.5)
  ]
}
