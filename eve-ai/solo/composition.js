// Evaluate the whole portfolio, including the price of enabling a sleeper
// or upgrade. Measured purchasing power is a risk prior, never a spending cap.
import {BASE,CARDS as C,others,slots,START_FUNDS,ROWS} from '../shared/cards.js'
import {SUN_DISCOUNT} from '../shared/tarot.js'
import {AUTO,CROP_FIRST,CROP_NEXT,skyRange} from '../shared/drops.js'
import {OPENING_LANES} from '../shared/touch.js'
import {payouts as schedules} from './payout.js'
import {purchasing,reach} from './afford.js'
import {clamp} from './random.js'
import {scout,modelFor,matchEdge} from './scouting.js'
import {output,density,portfolio} from './output.js'

const bit=v=>v?1:0
const sat=x=>clamp(x,0,1)
const meanDelay=a=>(a[0]+a[1])/200
const speedOf=(g,s)=>g.spar?.bot===s?(g.spar.income??100)/100:1
const styles=(g,s)=>g.spar?.bot===s?g.spar.style:'auto'
const starterBank=START_FUNDS
export function curve(g,s,hand,foe,style,until=60){
  const a=g[s],speed=speedOf(g,s),base=C[BASE[s]]
  const first=meanDelay(CROP_FIRST)/speed,repeat=meanDelay(CROP_NEXT)/speed
  const payouts=born=>Math.max(0,Math.floor((until-born-AUTO/100-first)/repeat)+1)
  let cash=starterBank+OPENING_LANES.length*25*payouts(0)
  for(let n=0,t=AUTO/100;t<until;n++){
    t+=meanDelay(skyRange(n))/speed
    if(t<=until)cash+=25
  }
  const threat=modelFor(others(s),foe).tempo,own=modelFor(s,hand)
  const grow=style==='guard'?4:style==='rush'||threat>1.4?2:3
  let count=0
  for(let i=0;i<grow;i++){
    const born=i*base.cd
    if(born<until&&first+repeat<until*1.5){
      cash+=25*payouts(born)-base.cost
      count++
    }
  }
  let opening=Infinity,triggers=0
  for(const id of hand){
    const d=C[id],v=scout[id]
    if(!v||d.economy)continue
    if(v.core&&(!d.mushroom||hand.includes('coffee')))opening=Math.min(opening,v.setup)
    if(d.cost<=base.cost)triggers+=Math.min(3,Math.max(0,1+Math.floor((until-d.initial)/d.cd)))
    // Bloom is one payout, not a permanent producer. Twin adds only the
    // difference over the farm it replaces. No free payout from a feed crop.
    if(!d.producer||d.producer==='feed'||until<d.initial)continue
    if(d.quick){
      const q=schedules[id]
      if(q&&until>=d.initial+q.seconds&&cash>=d.cost)cash+=q.total-d.cost
    }
    else if(d.requires===BASE[s]&&cash>=d.cost)cash+=25*payouts(d.initial)-d.cost
  }
  if(a.tarot==='sun')cash+=SUN_DISCOUNT*(count+triggers)
  if(a.tarot==='death')cash+=25*Math.min(4,own.tempo)
  const cover=(Number.isFinite(opening)?opening:base.cost)+base.cost*Math.min(2,threat)+(style==='rush'?base.cost:0)
  return Math.max(0,cash-cover)
}
export function handQuality(g,s){
  const team=g[s],hand=team.deck,foe=g[others(s)].deck,p=s==='p'
  const h=modelFor(s,hand),f=modelFor(others(s),foe),table=purchasing(g,s)
  let value=0
  // A mix of affordable openers and distinct answers beats several copies
  // of the same answer. A delayed upgrade is an option, not a second body.
  value+=.47*Math.min(2,h.core)+.38*sat(h.tempo)+.3*Math.min(2,h.late)
  value+=.22*Math.min(2,h.answers)+.16*sat(h.wall)+.25*sat(h.breach)
  if(!h.start)value-=p?1.25:.76
  if(!h.reach)value-=3
  if(p){
    if(!h.air&&f.air)value-=1.1
    if(!h.wall&&f.tempo>1)value-=.35
    if(!h.farm&&team.tarot!=='sun')value-=.32
  }else if(!h.breach&&f.wall)value-=.33
  let stranded=0
  for(const id of hand){
    const d=C[id],v=scout[id]
    if(!v||d.economy)continue
    if(d.mushroom&&!hand.includes('coffee')&&d.cost>0)value-=.88
    if(d.requires&&!hand.includes(d.requires))value-=1.3
    if(v.setup>starterBank&&!d.requires)stranded+=1-reach(table,d,true)
    if(team.tarot==='sun')value+=.12*v.repeat*sat(1-d.cost/starterBank)
    if(team.tarot==='death')value+=.1*sat(v.wave/ROWS)
  }
  value-=.34*Math.max(0,stranded-sat(h.farm)*.45)
  for(const k of foe){
    if(C[k].economy)continue
    let best=0
    for(const id of hand)best=Math.max(best,matchEdge(id,k))
    value+=.24*best
  }
  return value
}

// Build the context just once per public node. Search leaves use a cheaper
// posterior. The root prices two horizons, the second ban and substitution.
export function composition(g,actor,full){
  const ban=g.draftAction==='ban',s=ban?others(actor):actor
  const team=g[s],other=g[others(s)],plant=s==='p'
  const hand=!ban&&team.reserve?.length?team.deck.concat(team.reserve):team.deck
  const foe=other.deck,space=slots(g,s)-hand.length
  const us=modelFor(s,hand),them=modelFor(others(s),foe)
  const style=styles(g,s),speed=speedOf(g,s),table=purchasing(g,s)
  const ceiling=full?curve(g,s,hand,foe,style,!ban&&space<=2?150:75):0
  const missing=Object.create(null),answers=Object.create(null)
  for(const k of hand)for(const dep of scout[k]?.partner||[]){
    if(!hand.includes(dep))missing[dep]=(missing[dep]||0)+bit(C[k].cost>0||C[k].producer)
  }
  for(const k of foe){
    if(C[k].economy)continue
    let best=0
    for(const id of hand)best=Math.max(best,matchEdge(id,k))
    answers[k]=best
  }
  // Price a different closing line only after a credible opener exists.
  let finish=null
  if(full&&plant&&!ban&&us.start&&us.reach>=2&&space<=3&&style!=='rush'){
    const shape=density(foe,scout)
    let high=0,width=0,packed=0,rapid=0
    for(const k of hand){
      const q=output[k]
      if(!q?.focus||!C[k].line||C[k].mushroom&&!hand.includes('coffee'))continue
      high=Math.max(high,portfolio(scout[k],shape))
      width=Math.max(width,q.uncovered)
      packed=Math.max(packed,q.pack)
      if(q.delay<=C.pea.cd/3)rapid++
    }
    finish={shape,high,width,packed,rapid}
  }
  return {ban,s,team,plant,hand,foe,space,us,them,table,style,speed,ceiling,missing,answers,full,finish}
}
export function marginal(x,v){
  const {team,hand,space,plant,us,them,foe,table,missing,answers,full,ban}=x
  const id=v.id,d=C[id],awake=hand.includes('coffee')
  const solar=team.tarot==='sun',death=team.tarot==='death',first=hand.length===1
  const strength=team.tarot==='strength'&&first
  const setup=v.setup+bit(strength)*d.cost
  const capital=setup/starterBank,allow=starterBank*x.speed
  const live=v.core&&(!d.mushroom||awake),start=live&&v.first<=C.pea.cd*2
  const urgent=us.start?0:1/Math.max(1,space)
  const speedTax=(1-x.speed)*capital
  // Selectable right now is not the same as usable in time.
  let score=10*v.power+10*v.impact+9*v.repeat+8*v.siege+6*v.stop
  score+=v.tempo*(11+10*sat(them.tempo-us.tempo))+(start?8+urgent*75:0)
  if(!us.core&&live)score+=12
  if(!us.reach&&v.strike)score+=9+urgent*80
  if(!us.wall&&v.shield)score+=7+7*sat(them.tempo)
  if(!us.breach&&v.breach)score+=6+8*sat(them.wall)
  if(plant&&!us.air&&them.air&&d.antiAir)score+=20
  if(plant&&us.farm===0&&v.farm)score+=solar?5:14
  if(!us.answers&&v.stop)score+=7*v.stop
  if(!us.late||us.late<.8)score+=sat(capital)*v.siege*(us.core?15:5)
  if(us.core>=2&&v.cheap&&v.strike)score-=Math.min(15,us.core*3)
  score-=speedTax*17
  let answer=0,risk=0
  for(const k of foe){
    if(C[k].economy)continue
    const edge=v.edge[k]||0
    if(edge>0)answer+=edge*(1-answers[k]*.78)
    else risk-=edge
  }
  score+=Math.min(49,answer*24)-Math.min(32,risk*17)
  const needed=missing[id]||0
  if(needed)score+=Math.min(90,32*needed+56/space)
  if(id==='coffee'&&!needed)score-=hand.some(k=>C[k].mushroom)?0:70
  if(d.mushroom&&!awake){
    if(space<=1&&d.cost>0)return -1000
    score-=d.cost?10:2
  }
  if(d.requires&&!hand.includes(d.requires)){
    // A ban on a remote upgrade is much weaker than denying its enabler.
    if(team.bans.includes(d.requires)||space<=1)return -1000
    score-=28
  }
  if(v.upgrades.length&&full){
    let access=0
    for(const k of v.upgrades)if(!team.bans.includes(k)&&!hand.includes(k))
      access=Math.max(access,scout[k].impact*reach(table,d,true))
    if(space>=2)score+=10*access
  }
  if(solar)score+=(v.repeat*Math.max(0,1-d.cost/starterBank)*SUN_DISCOUNT*2)+(capital>1&&v.siege?6:0)
  if(death)score+=Math.min(28,v.wave*4)+8*v.repeat*sat(1-d.cost/starterBank)
  if(strength)score+=17*(v.impact+v.capacity)-20*Math.max(0,capital-1)
  if(team.tarot==='tower'&&d.requires)score-=17
  if(setup>starterBank){
    const chance=.45*reach(table,d)+.55*reach(table,d,true)
    const room=full?x.ceiling+allow*(us.farm?.5:0):0
    const bridge=full?sat(room/setup):0
    const funding=chance+(1-chance)*.48*bridge
    score-=(1-funding)*Math.min(62,17+capital*8)*(d.requires?.45:1)
    if(full&&us.start&&us.core&&room>=setup&&!v.farm)score+=10*v.siege
  }
  if(x.finish&&v.line&&output[id]?.focus){
    const {shape,high,width,packed,rapid}=x.finish
    const f=output[id],q=portfolio(v,shape)
    // Avoid paying twice for an attack already covered. The teacher sees
    // past prices, whereas a live projection can value a newly viable line.
    const solo=Math.max(0,q-high)
    const reachFiles=Math.max(0,f.uncovered-width)/output.pea.focus
    const stacks=Math.max(0,f.pack-packed)/output.pea.focus
    const pressure=Math.max(0,1-them.tempo/(us.tempo+1))
    const crowd=shape.crowd,options=reachFiles*(.5+pressure)+stacks*crowd
    const stake=sat((x.ceiling-setup)/Math.max(1,setup))
    const convert=reach(table,d,true)
    const funds=d.cost<=starterBank?1:convert+(1-convert)*stake*(us.farm?.85:.52)
    const payoff=Math.min(1,Math.max(.1,rapid/2))
    score+=funds*payoff*(35*solo+22*Math.log1p(options))
    if(rapid>=2&&!solo&&!options&&!d.requires)score-=8
  }
  if(full&&ban&&answer>0)score+=Math.min(22,answer*11)
  if(space===1&&!ban&&Object.values(missing).some(Boolean)&&!needed)score-=92
  return score
}
