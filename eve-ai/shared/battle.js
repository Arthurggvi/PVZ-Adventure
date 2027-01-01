import { hazeJob, hazeTick } from './haze.js'
import {counterfire} from './guard.js'
import { carts } from './mowers.js'
import {beginFinish,photoFinish} from './finish.js'
import {accelerate,boost} from './overtime.js'
import { CARDS, ROWS, COLS, START_FUNDS, GOAL, TICK_RATE as Hz } from './cards.js'
import { initTarot, front, price, strengthened, tarotPaid, tarotCommand, tarotTick } from './tarot.js'
import { promotedCooldown, tickPromotions } from './promotions.js'
import { stockPaid,stockReady } from './career-time.js'
import { shellDeath } from './promotion-damage.js'
import { OPENING_LANES } from './touch.js'
import { cell, fieldStar, startCast, useStar, promotions, frozenCell } from './chess.js'
import { age, emit, summoned, vanish, plantAt, graveAt } from './field.js'
import { plantFields, plantTurn, projectileTurn, spell, plantSpotError, plantPriceError, afterPlant } from './plants.js'
import { zombieTurn, trick, zombieFieldTick } from './zombies.js'
import { zombieSpotError, initZombie } from './zombie-placement.js'
import { harvest, initSky, plantFarm, skyAndExpiry } from './drops.js'
import { enterBoss, bossTick } from './bosses.js'
import { graveClocks } from './white-duke.js'
import { standardWave } from './black-general.js'

// 前六列种植，后三列部署。车、靶和画面右侧的增援点都不占格。
export function setupField(g) {
  g.star=fieldStar(g.start)
  initSky(g)
  for(const side of ['p','z']){
    const v=g[side]
    v.money=START_FUNDS
    v.ability=g.star.next
    initTarot(g,side)
    for(const key of v.deck){
      const initial=Math.ceil(CARDS[key].initial*Hz/(strengthened(g,side,key)?2:1))
      v.cd[key]=g.start+initial
      ;(v.cycle??={})[key]=initial
    }
  }
  for(const y of OPENING_LANES){
    plantFarm(g,summoned(g,'sun',0,y))
    plantFarm(g,summoned(g,'grave',COLS-1,y))
  }
}
export function result(g,winner,reason) {
  if(g.phase==='over')return
  g.phase='over';g.winner=winner;g.reason=reason
}
export function priceError(g,side,key) {
  const s=g[side]
  if(!s?.deck?.includes(key))return '请从手牌中选择'
  const a=CARDS[key]
  if(g.sudden&&(a.economy||a.producer))return '决胜时不能新增生产单位'
  if(g.spar?.bot===side&&s.nextPlay>g.tick)return '出牌间隔中'
  if(s.cd[key]>g.tick)return '还在冷却'
  if(s.money<price(g,side,key))return side==='p'?'阳光不足':'脑力不足'
  return side==='p'?plantPriceError(g,key):''
}
export function spotError(g,side,key,x,y) {
  if(!cell(x,y)||CARDS[key]?.side!==side)return '请点棋盘内'
  if(g.units.length>116)return '场上已满'
  const match=side==='p'?plantSpotError(g,key,x,y):zombieSpotError(g,key,x,y)
  if(match===null)return ''
  if(match)return match
  if(side==='p'){
    if(x>=front(g,side,y,key))return '不能越过前线'
    if(plantAt(g,x,y))return '这个格子有植物了'
    if(frozenCell(g,x,y)&&key!=='pepper')return '冰道上不能种植'
  }else{
    if(x<front(g,side,y,key))return '不能越过前线'
    if(key==='grave'&&graveAt(g,x,y))return '这里已有墓碑'
  }
  return ''
}
export function cooldown(g,key) {
  const ticks=promotedCooldown(g,key)
  return strengthened(g,CARDS[key].side,key)?Math.ceil(ticks/2):ticks
}
export function play(g,side,cmd) {
  const {kind,x,y,id}=cmd
  const player=g[side]
  if(kind==='skill')return startCast(g,side,cmd)
  if(kind==='capital'||kind==='repair')return tarotCommand(g,side,cmd)
  if(kind==='dig'){
    if(!cell(x,y))return '请选择格子'
    const u=side==='p'?plantAt(g,x,y):graveAt(g,x,y)
    if(!u||CARDS[u.key].quick&&!u.asleep||u.travel>g.tick||u.iceShell>0)return '不能移除'
    if(u.shell>0){
      u.shell=0;shellDeath(g,u);delete u.ladder;delete u.ladderMute
      emit(g,'dig',x,y,{side})
    }else vanish(g,u,'dig')
    return ''
  }
  if(kind!=='play')return '操作无效'
  const why=priceError(g,side,id)||spotError(g,side,id,x,y)
  if(why)return why
  const d=CARDS[id],t=g.tick,edge=d.edge?COLS-.06:id==='parcel'?Math.max(front(g,side,y,id),x):x
  const cost=price(g,side,id)
  const u=summoned(g,id,edge,y,side==='z'&&!d.enemy&&!d.economy&&!d.edge?30:0,player.levels?.[id]||0)
  if(!u)return '场上已满'
  player.money-=cost
  if(g.spar?.bot===side&&g.spar.delay)player.nextPlay=t+g.spar.delay
  const ticks=cooldown(g,id)
  ;(player.cycle??={})[id]=ticks
  player.cd[id]=t+ticks
  if(id==='basic'&&u.level>=2){
    if(cost>0)u.basicRefund=Math.min(25,cost)
    if(u.level===4)stockPaid(g,ticks)
  }
  const st=player.stat
  st.spent+=cost;st.plays++;st.byCard[id]=(st.byCard[id]||0)+1
  if(d.boss)enterBoss(g,u)
  else if(side==='z'&&cost>0&&!d.economy&&!d.enemy)u.paidTroop=true
  emit(g,'play',u.x,y,{side,key:id,uid:u.uid})
  if(d.economy)plantFarm(g,u)
  if(side==='p')afterPlant(g,u)
  else if(!d.economy&&!d.boss)initZombie(g,u,x,y,cmd)
  tarotPaid(g,side,id)
  return ''
}
export function step(g){
  const t=g.tick,elapsed=age(g)
  const change=accelerate(g,elapsed)
  if(change)emit(g,change,(COLS-1)/2,(ROWS-1)/2,{speed:boost(g)})
  beginFinish(g)
  counterfire(g)
  tarotTick(g)
  skyAndExpiry(g)
  useStar(g)
  promotions(g)
  if(g.z.resupply)stockReady(g)
  tickPromotions(g)
  if(g.frostPlots||g.rockBeds)plantFields(g)
  zombieFieldTick(g)
  hazeTick(g)
  standardWave(g)
  graveClocks(g)
  for(let i=0;i<g.jobs.length;){
    const a=g.jobs[i]
    if(t<a.t){i++;continue}
    g.jobs.splice(i,1)
    if(!hazeJob(g,a)&&!spell(g,a))trick(g,a)
  }
  for(let i=0,n=g.units.length;i<n;i++){
    const u=g.units[i]
    if(u.hp<=0||u.born>t)continue
    if(u.commander){bossTick(g,u);continue}
    if(u.dukeGrave||CARDS[u.key].fort||u.emerging>t)continue
    if(u.expires<=t){vanish(g,u);continue}
    if(u.fling&&u.travel<=t)delete u.fling
    if(u.travel>t||u.stun>t||u.hold>t||u.asleep||u.ladderMute){
      if(u.stun>t&&u.cd>t-1)u.cd++
      continue
    }
    if(CARDS[u.key].economy)harvest(g,u)
    else if(u.type==='p'){
      if(u.disarmUntil>t&&!CARDS[u.key].producer)continue
      if(u.chariotUntil>t&&u.cd>t&&!CARDS[u.key].producer)u.cd--
      plantTurn(g,u)
    }
    else if(u.key!=='barrier')zombieTurn(g,u)
  }
  projectileTurn(g)
  const entered=carts(g),won=g.p.stat.broken>=GOAL
  if(entered&&won){
    const side=photoFinish(g.finishCheck)
    result(g,side,side==='p'?'同帧破阵 · 破靶在先':'同帧破阵 · 破门在先')
  }
  else if(entered)result(g,'z','越过底线，破门成功')
  else if(won)result(g,'p','三枚靶心全部击破')
  if(g.finishCheck)delete g.finishCheck
  if(g.units.some(v=>v.hp<=0))g.units=g.units.filter(v=>v.hp>0)
  if(t%5===0&&g.zones.length)g.zones=g.zones.filter(a=>a.end>t)
  if(t%10===0&&g.events.length)g.events=g.events.filter(e=>e.t>=t-32)
}
