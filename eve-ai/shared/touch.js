// 触控版六槽、日间、带禁选。每项依次为费用、使用后冷却秒数、首轮冷却秒数。
// 来源与继承规则见 notes/v2/economy.md。缺乏同名同机制对战数据的冒险版单位另列。
export const TOUCH = {
  sun:[50,7.5,0], pea:[75,7.5,0], cherry:[150,60,35], nut:[50,30,20],
  mine:[50,30,20], snow:[125,7.5,0], bite:[150,7.5,0], repeat:[150,15,0],
  puff:[0,15,10], sunshroom:[0,7.5,0], fume:[75,7.5,0], gravebuster:[50,30,20],
  hypno:[75,30,20], scaredy:[25,7.5,0], freeze:[25,60,35], doom:[175,60,35],
  squash:[100,30,20], three:[200,15,0], pepper:[125,60,35], spike:[75,30,20],
  torch:[125,7.5,0], tall:[100,30,20], cactus:[175,15,0], split:[100,7.5,0],
  star:[175,15,0], magnet:[100,7.5,0], cabbage:[75,15,0], corn:[50,15,0],
  coffee:[25,7.5,0], garlic:[75,7.5,0], umbrella:[75,30,20], melon:[200,15,0],
  gatling:[250,50,35], twin:[150,50,35], gloom:[150,50,35], winter:[200,50,35],
  rock:[125,50,35], reed:[100,15,0], boom:[150,15,0],
  iceberg:[0,30,20], sunbean:[50,30,20], endurian:[75,30,20],
  grave:[50,7.5,0], basic:[25,15,10], cone:[50,30,35], pole:[75,30,20],
  bucket:[100,30,20], paper:[50,15,0], door:[100,15,0], football:[150,30,20],
  dancer:[125,30,20], icecar:[125,60,20], jack:[100,15,0], pogo:[125,60,35],
  ladder:[125,30,20], catapult:[100,60,20], giant:[200,60,35], imp:[25,30,20],
  flag:[175,30,20], bungee:[125,30,20], explorer:[75,30,20], bobsled:[50,30,35],
  balloon:[100,30,20], digger:[125,30,20], yeti:[50,30,20]
}
// 保留触控原表，将星棋的改制卡与发育节奏调整单列。
export const DUEL_TIMES={electric:[60,20],scaredy:[3.75,0],sun:[10,0],grave:[10,0],imp:[35,20],frostimp:[50,20],rocketimp:[35,0],nut:[20,10],umbrella:[22,10],torch:[15,0]}
export const DUEL_COST={pea:50,repeat:125,sunbean:0,tall:75,scaredy:15,three:175,jack:125,flag:225,boom:125,winter:0,torch:75,twin:50,gatling:50,gloom:50,rock:50,bite:125,cactus:150}
// 单发基础伤害。黄油定伤、控制、伤害间隔与费用沿用原规则。
export const DUEL_DAMAGE={corn:25,repeat:23,cabbage:50,dandelion:60,magic:40}
export const OPENING_LANES=[1,3]
const half=new Set(['mine','squash','cherry','pepper','doom','freeze','iceberg'])
const normal=new Set(['nut','tall','door','endurian'])
export function applyTouch(cards){
  for(const d of Object.values(cards)){
    const ref=TOUCH[d.id]
    if(ref){
      ;[d.cost,d.cd,d.initial]=ref
      d.touch=DUEL_COST[d.id]===undefined&&!DUEL_TIMES[d.id]
      if(DUEL_COST[d.id]!==undefined)d.cost=DUEL_COST[d.id]
      d.suddenDivisor=normal.has(d.id)?1:half.has(d.id)?2:3
    }else{
      if(!Number.isFinite(d.cost)||!Number.isFinite(d.cd))throw Error('缺少对战费用或冷却 '+d.id)
      d.initial=d.boss?d.cd:d.cd>=45?35:d.cd>=20?20:0
      d.suddenDivisor=d.keep?1:d.quick?2:3
    }
    // 冒险版的改制牌也要单独指定首轮等待，不能由改长后的 CD 重新推断。
    if(DUEL_TIMES[d.id])[d.cd,d.initial]=DUEL_TIMES[d.id]
    if(DUEL_DAMAGE[d.id]!==undefined){
      d.damage=DUEL_DAMAGE[d.id]
      if(ref)d.touch=false
    }
    d.keep=d.suddenDivisor===1
  }
}
