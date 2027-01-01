import {heavyDiscount,spendHeavy} from './pace.js'
import {CARDS, PICKS, FRONT, ROWS, COLS, TARGET_HP, TICK_RATE as Hz} from './cards.js'
import {roll} from './zombie-placement.js'
import {promotedPrice} from './promotions.js'
import {stockCut} from './career-time.js'
import {emit} from './field.js'

export const TAROTS=Object.freeze(['sun','death','emperor','chariot','strength','tower','justice','star','world'])
export const SUN_DISCOUNT=4
export const JUSTICE_SECONDS=20
export const JUSTICE_INCOME=100
const sides=['p','z']
const lifePeriod=30*Hz, repairPeriod=60*Hz
const elapsed=g=>Math.max(0,g.tick-g.start)

// A separate room-only draw leaves no PRNG state on either player or in replays.
export function dealTarot(g,seed){
  const deck={rng:2166136261}
  for(const c of String(seed))deck.rng=Math.imul(deck.rng^c.charCodeAt(0),16777619)>>>0
  for(const side of sides){
    const pool=[...TAROTS]
    g[side].offers=Array.from({length:3},()=>pool.splice(roll(deck,pool.length),1)[0])
  }
}
export function publicGame(g,side){
  if(!g?.p||!g?.z)return g
  const drawing=g.phase==='tarot'||g.p.offers?.length||g.z.offers?.length
  if(!drawing&&g.draftAction!=='world'&&!g.p.reserve?.length&&!g.z.reserve?.length)return g
  const out={...g,masked:true},reveal=g.p.tarot&&g.z.tarot
  for(const s of sides){
    if(side===s)continue
    const team=g[s]
    out[s]={...team,locked:!!team.tarot,reserved:team.reserve?.length||0,offers:[],reserve:[]}
    if(drawing&&!reveal)out[s].tarot=''
  }
  return out
}
export const strengthened=(g,side,key)=>g[side]?.tarot==='strength'&&key===g[side].deck[1]
export function price(g,side,key,at=g.tick){
  const s=g[side],cost=Math.max(0,promotedPrice(g,side,key,at)-heavyDiscount(g,side,CARDS[key],at))
  const pay=s.tarot==='sun'?cost-(s.discounts?.[key]||0):
    s.tarot==='tower'&&s.half?.includes(key)?Math.ceil(cost/2):strengthened(g,side,key)?cost*2:cost
  return Math.max(0,pay-(s.hazeCredit?.[key]||0))
}
export function front(g,side,y,key){
  const s=g[side],card=CARDS[key]
  if(s.tarot!=='emperor'||s.capital!==y||card?.economy||card?.producer)return FRONT
  return FRONT+(side==='p'?1:-1)
}

function towerTop(g,side){
  const team=g[side]
  const pool=PICKS[side].filter(key=>{
    if(team.deck.includes(key)||team.bans.includes(key))return false
    const d=CARDS[key]
    if(d.requires&&!team.deck.includes(d.requires))return false
    if(d.mushroom&&!team.deck.includes('coffee'))return false
    if(key==='bobsled'&&!team.deck.includes('icecar'))return false
    return !g.sudden||!d.producer
  })
  team.top=pool[roll(g,pool.length)]
}
export function initTarot(g,side){
  const team=g[side]
  switch(team.tarot){
    case 'emperor':team.capital=2;team.capitalAt=g.start;break
    case 'sun':team.discounts={};break
    case 'justice':team.repair=0;break
    case 'tower':team.half=[];towerTop(g,side);break
  }
}
export function tarotPaid(g,side,key){
  spendHeavy(g,side,CARDS[key])
  const team=g[side]
  if(team.hazeCredit?.[key])delete team.hazeCredit[key]
  if(team.tarot==='sun'){
    for(const k of team.deck)team.discounts[k]=k===key?0:(team.discounts[k]||0)+SUN_DISCOUNT
  }else if(team.tarot==='tower'&&!CARDS[key].economy){
    const next=team.top
    team.deck[team.deck.indexOf(key)]=next
    team.half=team.half.filter(k=>k!==key)
    team.half.push(next)
    ;(team.cycle??={})[next]=team.cycle?.[key]||Math.max(1,team.cd[key]-g.tick)
    delete team.cycle[key]
    team.cd[next]=team.cd[key]
    if(CARDS[next].boss){
      team.cd[next]=Math.max(team.cd[next],g.start+CARDS[next].initial*Hz)
      team.cycle[next]=Math.max(team.cycle[next],team.cd[next]-g.tick)
    }
    delete team.cd[key]
    towerTop(g,side)
  }
}
// 在同一逻辑步内合并返费提示，防止一次清场弹出几十个数字。
function proc(g,a,n,bonus=0){
  const same=a.proc?.at===g.tick?a.proc:null
  a.proc={at:g.tick,n:n+(same?.n||0)}
  if(bonus)a.proc.bonus=bonus+(same?.bonus||0)
}
function credit(team,n){
  team.money+=n
  team.stat.earned+=n
}
function reduce(g,team,seconds){
  for(const k of team.deck)team.cd[k]=Math.max(g.tick,(team.cd[k]||0)-Hz*seconds)
  if(team.resupply)stockCut(g,team,Hz*seconds)
}
const sourceUnit=(g,src)=>typeof src==='object'?src:g.units.find(u=>u.uid===src)
export function tarotDamage(g,side,source,amount){
  if(side!=='p'||g.p.tarot!=='strength'||!source)return amount
  const u=sourceUnit(g,source)
  return u&&!u.echo&&strengthened(g,'p',u.key)?amount*2:amount
}
export function tarotDefeat(g,v,side,source){
  if(!side||side===v.side||v.echo)return
  const lost=g[v.side],won=g[side]
  if(lost.tarot==='death'&&!v.line&&!v.reinforced&&!v.dukeGrave&&!CARDS[v.key].fort){
    credit(lost,25);proc(g,lost,25)
    reduce(g,lost,1)
  }
  if(won.tarot!=='chariot'||!source)return
  const id=typeof source==='object'?source.uid:source
  const u=g.units.find(q=>q.uid===id)
  // A projectile in flight can outlive its shooter. The refund still belongs
  // to the team, but the speed and immunity never transfer to another copy.
  if(!id||u?.echo||source.echo)return
  credit(won,15);proc(g,won,15)
  if(u?.hp>0&&u.side===side)u.chariotUntil=g.tick+Hz*1.5
}
function scaleLife(u,bonus){
  if(u.dukeGrave||CARDS[u.key].fort)return
  const armor=u.armor||0,old=u.bodyMax??(u.hp-armor)
  if(old<=0)return
  if(u.baseBody===undefined){
    u.baseBody=old
    u.baseDeath=u.deathHP??CARDS[u.key].deathHP??0
  }
  const body=Math.round(u.baseBody*(10+bonus)/10)
  u.hp=armor+Math.round((u.hp-armor)*body/old)
  u.bodyMax=body
  u.maxHp=(u.maxHp??(old+armor))+body-old
  if(u.baseDeath)u.deathHP=Math.round(u.baseDeath*(10+bonus)/10)
}
const stages=g=>Math.min(6,Math.floor(elapsed(g)/lifePeriod))
export function tarotBorn(g,u){
  if(u.echo)return
  if(u.side==='z'&&strengthened(g,u.side,u.key))scaleLife(u,10)
  else if(g[u.side].tarot==='emperor')scaleLife(u,stages(g))
}
export function justiceLost(g,side){
  const team=g[side]
  if(team.tarot!=='justice')return
  reduce(g,team,JUSTICE_SECONDS)
  credit(team,JUSTICE_INCOME)
  proc(g,team,-JUSTICE_SECONDS,JUSTICE_INCOME)
}
export function tarotTick(g){
  const t=elapsed(g)
  if(!t||t%lifePeriod)return
  for(const side of sides){
    const team=g[side]
    if(team.tarot==='emperor'&&t<=6*lifePeriod){
      for(const u of g.units)if(u.hp>0&&u.side===side&&!u.echo)scaleLife(u,stages(g))
    }
    if(team.tarot==='justice'&&t%repairPeriod===0){
      const gap=side==='p'?g.carts.some(n=>n<=0):g.targets.some(n=>n<=0)
      team.repair=gap?g.tick+repairPeriod:0
    }
  }
}
export function tarotCommand(g,side,cmd){
  const team=g[side],y=cmd.y
  if(!Number.isInteger(y)||y<0||y>=ROWS)return '请选择一路'
  if(cmd.kind==='capital'&&team.tarot==='emperor'){
    if(g.tick<team.capitalAt)return '迁都冷却中'
    if(team.capital===y)return '已在此路'
    team.capital=y;team.capitalAt=g.tick+lifePeriod
  }else if(cmd.kind==='repair'&&team.tarot==='justice'){
    if(!(team.repair>g.tick))return '暂不能修复'
    if(side==='p'){
      if(g.carts[y]!==0)return g.carts[y]<0?'小推车尚在行驶':'此路已有小推车'
      g.carts[y]=1
      g.z.stat.broken=Math.max(0,g.z.stat.broken-1)
    }else{
      if(g.targets[y]>0)return '此路还有靶子'
      g.targets[y]=TARGET_HP
      g.p.stat.broken=Math.max(0,g.p.stat.broken-1)
    }
    team.repair=0
  }else return '操作无效'
  emit(g,cmd.kind,side==='p'?-.8:COLS-.1,y,{side})
  return ''
}
