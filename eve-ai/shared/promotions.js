// The selected route is cumulative. Zombie traits, in contrast, replace the preceding rank.
// The generated book contains only data and can also be read by the renderer.
import { CARDS,TICK_RATE as Hz } from './cards.js'
import {handSpeed} from './overtime.js'
import { units, scales } from './promotion-book.js'
import { careerPrice, careerDelay } from './career-time.js'
export { tickPromotions } from './promotion-tick.js'
const table=Object.create(null)
for(const [key,card] of Object.entries(units)){
  if(card.z)continue
  const attrs=Object.create(null)
  table[key]=[null,...card.steps.map(row=>{
    for(const e of row.effects)if(e.kind==='stat'){
      const a=attrs[e.stat]??={add:0,scale:1,factor:1}
      a.add+=e.flat||0
      a.scale+=e.percent||0
      a.factor*=e.final_multiplier??1
    }
    const stats=Object.create(null)
    for(const [k,a] of Object.entries(attrs)){
      const base=k==='sun_cost'?card.cost:k==='cooldown'?card.cd:k==='max_health'?card.hp:1
      stats[k]=Math.max(0,Math.round((base+a.add)*a.scale*a.factor*1e6)/1e6)
    }
    return stats
  })]
}
export function stat(u,name,fallback=1){
  return (u.level&&table[u.key]?.[u.level]?.[name]!=null)?table[u.key][u.level][name]:fallback
}
export function promotedPrice(g,side,key,at=g.tick){
  const team=g[side]
  const level=team.levels?.[key]
  let cost=table[key]?.[level]?.sun_cost??CARDS[key].cost
  if(level&&side==='z')cost=careerPrice(g,key,level,cost,at)
  return Math.max(0,cost-(team.rebate?.[key]||0))
}
export function promotedCooldown(g,key){
  const d=CARDS[key]
  const level=g[d.side]?.levels?.[key]
  let cd=table[key]?.[level]?.cooldown??d.cd
  if(level&&d.side==='z')cd=careerDelay(g,key,level,cd)
  return Math.ceil(cd*Hz/handSpeed(g,d))
}
export function promotedAwake(k,level){
  return !!level&&['puff','sunshroom','scaredy','fume','doom','hypno','magnet'].includes(k)
}
export const ruleOf=u=>u.level&&!u.silenceEnd?units[u.key]?.steps[u.level-1]?.rules?.[0]:undefined
const followers=new Set(['backup','neonbackup','sledmate'])
export const tierOf=u=>u.level?units[followers.has(u.key)?'basic':u.key]?.steps[u.level-1]?.stats:undefined
export const bodyMax=u=>u.bodyMax??(CARDS[u.key].body||CARDS[u.key].hp)
export const maxHp=u=>u.maxHp??CARDS[u.key].hp
export const deathHP=u=>u.echo?0:(u.deathHP??CARDS[u.key].deathHP??0)
// Non-authoritative, frame-local source lists. Keep references, not positions,
// so movement, charm, gear loss and death within the frame take effect at once.
const lookup=new WeakMap()
export function supports(g){
  let ix=lookup.get(g)
  if(ix?.tick===g.tick&&ix.units===g.units&&ix.n===g.units.length&&ix.uid===g.uid)return ix
  ix={tick:g.tick,units:g.units,n:g.units.length,uid:g.uid,economy:[],guards:[],military:[],umbrellas:[],buckets:[],clocks:[]}
  for(const v of g.units){
    if(!v.level||v.echo||v.hp<=0)continue
    switch(v.key){
      case 'sun':case 'grave':if(v.level===4)ix.economy.push(v);break
      case 'bucket':if(v.level===4)ix.buckets.push(v);ix.military.push(v);break
      case 'flag':case 'catapult':ix.military.push(v);break
      case 'clockbucket':ix.clocks.push(v);break
      case 'umbrella':ix.umbrellas.push(v);ix.guards.push(v);break
      case 'tall':case 'plantern':ix.guards.push(v);break
    }
  }
  lookup.set(g,ix)
  return ix
}
export const alive=(g,u)=>u.hp>0&&u.born<=g.tick&&!(u.travel>g.tick)
export const near=(u,v,x=1,y=x)=>Math.abs(u.x-v.x)<=x&&Math.abs(u.y-v.y)<=y
export const around=(g,u,fn,rx=1,ry=rx)=>{
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(alive(g,v)&&near(u,v,rx,ry))fn(v)
  }
}
export function heal(u,n){
  u.hp=Math.min(bodyMax(u)+(u.armor||0),u.hp+n)
}
// No backfill when a promotion completes. A new body snapshots its rank once,
// including delayed entrants. Off-deck copies inherit only by explicit opt-in.
export function initPromotion(g,u,level=g[u.side].levels?.[u.key]||0){
  const step=units[followers.has(u.key)?'basic':u.key]?.steps[level-1]
  if(!step||u.echo)return
  u.level=level
  g.hasPromotions=true
  const z=step.stats
  if(z){
    const traits=step.rules[0]
    if(followers.has(u.key)){
      u.hp=u.bodyMax=u.maxHp=Math.round(CARDS[u.key].body*scales[level].hp)
      u.deathHP=Math.round((CARDS[u.key].deathHP||0)*scales[level].hp)
      return
    }
    if(u.key==='statue'){
      u.hp=u.bodyMax=u.maxHp=z.shell
      u.deathHP=0
      return
    }
    const armor=z.gear&&u.helmet?z.gear[u.helmet-1]:z.hits||z.armor
    if(armor||u.armor)u.armor=armor
    u.hp=u.maxHp=z.body+armor
    u.bodyMax=z.body
    u.deathHP=z.death
    if(z.spawnArmor)u.guardHp=z.spawnArmor
    if(u.key==='bungee')u.cd=u.born+36+Math.round(Hz*traits.linger)
    if(u.key==='flag'||u.key==='bucket'||u.key==='catapult')g.tierAuras=true
    return
  }
  if(level>=4&&CARDS[u.key].economy)g.tierAuras=true
  if(u.key==='umbrella'||u.key==='plantern'||u.key==='tall')g.tierGuards=true
  u.hp=u.maxHp=u.bodyMax=Math.round(stat(u,'max_health',u.hp))
}
