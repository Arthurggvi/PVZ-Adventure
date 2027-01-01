// 舞王带的是会补位的小队。旗帜只在玩家支付成功时下令一次，旗手阵亡也不撤回已下的命令。
// 阴霾采用 1.3 scripts/adventure/haze/plan.gd 的日间第 4、13、16 波，各取前九个岗位。
import {COLS,FRONT,ROWS,TICK_RATE as Hz} from './cards.js'
import {emit,job,summoned,pose,roomLeft} from './field.js'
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
export const planFor=(key,x)=>key==='hazeFlag'?MISSIONS[x-FRONT]:ordinary
export const banners=id=>id==='flag'||id==='hazeFlag'
const offsets=[0,1,-1,2,-2,1,-1,2,-2]
export function banner(g,u,x,y,roll){
  const plan=planFor(u.key,x)
  const army=u.key==='hazeFlag'
  const armyId=u.uid
  u.standard=plan.kind
  // 车和步兵共用行军队列，扣费后只抽一次，复活、镜像和预览都不会重发。
  const armor=army&&roll(g,5)===0&&roomLeft(g)>plan.ranks.length
  if(army){
    pose(g,u,'call',24);u.hold=g.tick+24
    u.guardUntil=g.tick+6*Hz
    g.hazeGuardUntil=u.guardUntil
    orderRaid(g,u,roll)
  }
  emit(g,'wave',COLS-1,y,{key:u.key,uid:u.uid,order:plan.kind,side:'z',size:plan.ranks.length+Number(armor)})
  // 同一个命令发出，第一队随旗落地，第二队跟进。前后不重叠，给范围技留瞄准时间。
  // 边路向场内展开，双电台、双伞兵始终相邻，仍可被同一枚范围灰烬拦住。
  const step=y===ROWS-1?-1:1
  for(let i=0;i<plan.ranks.length;i++){
    const row=(y+step*offsets[i]+ROWS)%ROWS
    const dt=1+i*3+(i>=5?19:0)
    job(g,'march',dt,{armyId,rank:i,order:plan.kind,key:plan.ranks[i],y:row})
  }
  if(armor)job(g,'march',3*Hz,{armyId,rank:plan.ranks.length,order:plan.kind,key:'hazeArmor',y})
}
export function arrive(g,a){
  const u=summoned(g,a.key,COLS-.06,a.y)
  if(!u)return
  u.army=a.armyId
  if(a.order!=='LINE')hazeMission(g,u,a.order,a.rank)
  emit(g,'march',u.x,u.y,{key:u.key,uid:u.uid,side:'z',order:a.order,rank:a.rank})
}
