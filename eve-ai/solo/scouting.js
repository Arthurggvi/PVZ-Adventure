// Shared card model for BP, reply generation and the live economy. Magnitudes
// are dimensionless: one opening bank, one lane crossing, one reload, etc.
// No card gets a draft rank in this file. Named exceptions describe mechanics.
import {BASE,CARDS as C,COLS,FRONT,PICKS,START_FUNDS as start,TICK_RATE as hz,others} from '../shared/cards.js'
import {relation,partners} from '../shared/draft.js'
import {COFFEE_TICKS} from '../shared/plant-placement.js'
import {banners,planFor} from '../shared/waves.js'
import {RULE_VERSION} from '../shared/version.js'
import {fire,crush} from './board.js'
import {lanes} from './lanes.js'
import {clamp} from './random.js'

const bit=v=>v?1:0
const sat=v=>clamp(v,0,1),plain={tick:0,p:{tarot:''}}
const usable=lanes.rules===RULE_VERSION
const sides=['p','z']
const pool=s=>[BASE[s],...PICKS[s]]
const median=a=>a.sort((x,y)=>x-y)[a.length>>1]
const medianSpeed=median(PICKS.z.map(id=>C[id].speed).filter(Boolean))
const medianHp=median(PICKS.z.map(id=>C[id].hp-(C[id].deathHP||0)))
const baseDps=C.pea.damage*hz/C.pea.period
const cadence=C.pea.cd*2
const referenceCross=FRONT/medianSpeed

export function describe(d){
  const id=d.id,p=d.side==='p',farm=!!(d.producer||d.economy)
  const host=C[d.requires],wake=d.mushroom?C.coffee.cost:0
  const dependency=host&&!host.economy?host.cost:0
  const setup=dependency+d.cost+wake
  const hp=Math.max(1,d.hp-(d.deathHP||0))
  const delay=(d.mushroom?COFFEE_TICKS/hz:0)+(d.edge||p||d.enemy?0:30/hz)
  const period=Math.max(d.cd,d.mushroom?C.coffee.cd:0)
  const first=Math.max(d.initial,host?.initial||0)+delay
  const fastReload=sat(cadence/period)
  const firstCast=1/(1+first/(cadence*1.6))
  const repeat=fastReload*.55+firstCast*.45
  const line=p&&!!d.line,wall=!!d.wall,air=!!d.air,trap=!!d.trap
  const aim=p&&d.period?fire(plain,{key:id,x:5})||d.damage*hz/d.period||0:0
  const mobile=!!(d.speed&&!d.enemy),crossing=mobile?(d.edge?COLS:FRONT)/d.speed+delay:Infinity
  const direct=!!d.enemy
  const strike=p?line?1:0:bit(mobile)
  const burst=p&&!!d.quick&&!farm&&!direct&&id!=='coffee'
  const shield=p?bit(wall):bit(d.screen||d.armor>0||d.fixed&&!d.boss)
  const blocker=p?bit(wall||trap||burst):bit(!direct&&!d.edge&&hp>=C.grave.hp)
  const capacity=sat(hp/(p?C.nut.hp:medianHp*1.4))
  const reach=mobile?sat(referenceCross/(crossing*1.25)):0
  const flank=bit(air||d.hover||d.leap)
  const breach=p?bit(direct||burst):bit(direct||crush({key:id})||d.job&&!d.line)
  const impact=p?sat(aim/(2*baseDps)):sat(.52*capacity+.42*reach+.30*(flank||breach))
  const pace=(p?line?(.68+.32*sat(aim/baseDps)):direct?.65:0:
      mobile?.34+.5*reach+.16*sat(hp/C.grave.hp):direct?.44:0)
  const saver=sat(1-setup/(1.5*start))
  const tempo=pace*(.48+.52*repeat)*(.32+.68*saver)
  const stop=p?Math.max(blocker,bit(direct),.65*bit(d.antiAir),.5*impact):Math.max(blocker,shield,bit(direct),.8*capacity)
  const siege=p?sat(impact*bit(line)+bit(direct)):sat(impact*bit(mobile)+.5*bit(breach||direct))
  const wave=banners(id)?planFor(id,FRONT).ranks.length:0
  const cheap=setup<=start&&!d.requires
  const core=!!(strike&&cheap)
  const power=usable?(lanes.power[id]||0)/100:0
  return {id,p,farm,setup,hp,period,delay,first,repeat,core,cheap,firstCast,aim,wall,air,trap,burst,
    line,direct,strike,mobile,crossing,shield,blocker,capacity,flank,breach,impact,tempo,stop,siege,wave,power,
    partner:partners(id),upgrades:[],edge:Object.create(null)}
}

export const scout=Object.create(null)
for(const s of sides)for(const id of pool(s))scout[id]=describe(C[id])
for(const s of sides)for(const k of pool(s)){
  const a=scout[k]
  for(const id of a.partner)scout[id]?.upgrades.push(k)
  for(const j of pool(others(s))){
    const p=s==='p'?k:j,z=s==='p'?j:k
    const col=usable?lanes.z.indexOf(z):-1
    const effect=col<0?0:(lanes.matrix[p]?.[col]||0)/100
    // Interactions from the rule book outrank a small four-board probe.
    const direct=relation(k,j)
    a.edge[j]=clamp(direct*.72+(s==='p'?1:-1)*effect*(direct?.4:.87),-1,1)
  }
}
export const matchEdge=(id,k)=>scout[id]?.edge[k]||0
export const forceCost=(id,hand,tarot)=>scout[id].setup+bit(tarot==='strength'&&hand[1]===id)*C[id].cost
export const requiresWake=id=>!!C[id]?.mushroom&&!C[id].producer&&!!C[id].line
export function modelFor(side,hand){
  const a={start:0,reach:0,answers:0,farm:0,wall:0,air:0,mobile:0,breach:0,tempo:0,late:0,damage:0,core:0}
  const wake=hand.includes('coffee')
  for(const id of hand){
    const v=scout[id],d=C[id]
    if(!v||d.economy)continue
    const awake=!d.mushroom||wake
    if(awake){
      a.start+=bit(v.core&&v.first<=cadence&&(!v.p||!d.mushroom))
      a.reach+=v.strike
      a.core+=bit(v.core)
      a.answers+=v.stop
      a.air+=bit(d.antiAir||d.air)
      a.damage+=v.aim
      a.late+=v.siege*sat(v.setup/start)
      a.mobile+=bit(v.mobile)
      a.breach+=v.breach+v.flank
      a.tempo+=v.tempo
      a.farm+=bit(v.farm)
    }
    a.wall+=v.shield
  }
  return a
}
