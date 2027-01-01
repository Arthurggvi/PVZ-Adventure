// 舞王带的是会补位的小队。旗帜只在玩家支付成功时下令一次，旗手阵亡也不撤回已下的命令。
// 阴霾采用 1.3 scripts/adventure/haze/plan.gd 的日间第 4、13、16 波，各取前九个岗位。
import {COLS,FRONT,ROWS,TICK_RATE as Hz} from './cards.js'
import {emit,job,summoned,pose,roomLeft} from './field.js'
import {charge} from './path-haze-orders.js'
import {hazeMission} from './haze.js'
import {orderRaid} from './haze-impact.js'

const jobs=['hazeLine','hazeRifle','hazeMG','hazePack','hazeOfficer','hazeRadio','hazeArmor','hazeFlame']
const build=(kind,name,order,face)=>({kind,name,face,ranks:[...order].map(v=>jobs[+v])})
export const MISSIONS=[
  build('LIGHT','压制','211001100','hazeMG'),
  build('DROP','空降','000102100','hazeLine'),
  build('BARRAGE','炮击','550010010','hazeRadio')
]
const ordinary={kind:'LINE',name:'大波来袭',face:'flag',ranks:['basic','basic','basic','basic','cone','basic','basic','basic','basic']}
export const planFor=(key,x)=>key==='hazeFlag'?MISSIONS[Math.max(0,x-FRONT)]:ordinary
export const banners=id=>id==='flag'||id==='hazeFlag'
const lines=['cone','pole','bucket','football']
const companies=[
  ['hazeArmor','hazePack','hazePack'],
  ['hazeArmor','hazeMG','hazeMG'],
  ['hazeArmor','hazeFlame','hazeFlame'],
  ['hazeArmor','hazeArmor','hazeOfficer','hazeRadio','hazeRadio']
]
const extra=(id,level)=>id==='flag'?level*ROWS:level===4?14:level*3
export function bannerSlots(g,id){
  return 10+extra(id,g.z.levels?.[id]||0)
}
const offsets=[0,1,-1,2,-2,1,-1,2,-2]
export function banner(g,u,x,y,roll){
  const plan=planFor(u.key,x)
  const army=u.key==='hazeFlag'
  const armyId=u.uid,level=u.level||0
  u.standard=plan.kind
  // Fixed promoted vehicles replace the unpromoted random vehicle entirely.
  const armor=army&&!level&&roll(g,5)===0&&roomLeft(g)>plan.ranks.length
  if(army){
    pose(g,u,'call',24);u.hold=g.tick+24
    u.guardUntil=g.tick+6*Hz
    g.hazeGuardUntil=u.guardUntil
    orderRaid(g,u,roll)
  }
  const size=plan.ranks.length+Number(armor)+extra(u.key,level)
  emit(g,'wave',COLS-1,y,{key:u.key,uid:u.uid,order:plan.kind,side:'z',size})
  const step=y===ROWS-1?-1:1
  const lane=i=>(y+step*offsets[i]+ROWS)%ROWS
  let rank=0
  const send=(dt,key,row,whistle=false)=>{
    const a={armyId,rank:rank++,order:plan.kind,key,y:row}
    if(level)a.level=level
    if(whistle)a.whistle=true
    job(g,'march',dt,a)
  }
  // The nine original positions, adjacent parachutists and batteries remain
  // intact. Promoted formations file in over the first 1.2 s of each wave.
  for(let i=0;i<plan.ranks.length;i++)
    send(1+i*3+(!level&&i>=5?19:0),plan.ranks[i],lane(i))
  if(armor)send(3*Hz,'hazeArmor',y)
  let car=0
  for(let b=0;b<level;b++){
    if(!army){
      for(let row=0;row<ROWS;row++)send(1+(b+1)*2*Hz,lines[b],row)
      continue
    }
    const group=companies[b]
    for(let i=0;i<group.length;i++){
      const key=group[i],row=key==='hazeArmor'?lane(car++):lane((i+b)%ROWS)
      send(1+24+b*5*Hz,key,row,i===group.length-1)
    }
  }
}
export function arrive(g,a){
  const u=summoned(g,a.key,COLS-.06,a.y,0,a.level||0)
  if(!u)return
  u.army=a.armyId
  if(a.order!=='LINE'&&a.rank<9)hazeMission(g,u,a.order,a.rank)
  emit(g,'march',u.x,u.y,{key:u.key,uid:u.uid,side:'z',order:a.order,rank:a.rank})
  if(a.whistle)charge(g,{key:'hazeFlag',uid:a.armyId,x:COLS-.06,y:a.y},true)
}
