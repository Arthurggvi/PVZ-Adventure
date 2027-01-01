import { CARDS, COLS, FRONT, ROWS, TICK_RATE as HZ } from './cards.js'
import { byId, emit, graveAt, plantAt, roomLeft, summoned } from './field.js'
import { roll } from './zombie-placement.js'
import { bodyMax } from './promotions.js'
import {keepsake,resumeLife} from './revival.js'

// WhiteDukeConfig / WhiteDukeGraveService。联机没有旗帜波次，入场与主动复生
// 共享近 20 秒的实付记录。每次只消费一个原始 uid，怀表也无法再取同一具尸体。
const HISTORY=20*HZ, PERSONAL=3*HZ, STONE=16*HZ
const liveStone=(u,t)=>u.hp>0&&u.born<=t&&u.key==='grave'&&u.x>=FRONT
export function recordFallen(g,v){
  if(!v.paidTroop||v.echo||v.reinforced||v.side!=='z'||v.type!=='z')return
  if(!g.z.deck.includes('whiteDuke')&&g.z.tarot!=='tower'&&!g.dukeActive)return
  const last=g.casualties??=[]
  last.push({uid:v.line||v.uid,key:v.key,t:g.tick,level:v.level||0,...keepsake(g,v)})
  trim(g)
}
function trim(g){
  const q=g.casualties
  while(q?.length&&q[0].t<g.tick-HISTORY)q.shift()
}
function choose(g,a){return a.splice(roll(g,a.length),1)[0]}
function createGraves(g,n){
  const open=[]
  for(let x=FRONT;x<COLS;x++)for(let y=0;y<ROWS;y++){
    if(graveAt(g,x,y)||plantAt(g,x,y)||g.zones.some(a=>a.x===x&&a.y===y&&a.kind==='crater'&&a.end>g.tick))continue
    open.push({x,y})
  }
  const stones=[]
  while(n-->0&&open.length&&roomLeft(g)>0){
    const {x,y}=choose(g,open)
    // 与普通墓碑共享占格、挡弹和吞墓判定。战斗时钟不会为此变体收获脑光。
    const v=summoned(g,'grave',x,y)
    if(!v)break
    v.dukeGrave=true
    v.hp=v.bodyMax=v.maxHp=175
    v.nextRevival=g.tick+STONE
    stones.push(v)
    emit(g,'dukeStone',x,y,{uid:v.uid})
  }
  return stones
}
function fury(g,v,duration){
  v.furyUntil=Math.max(v.furyUntil||0,g.tick+duration)
  v.inv=Math.max(v.inv||0,g.tick+HZ*.5)
}
// TombStone.spawn_from_grave(..., 0.5)：本体与两类防具分别向上取半，
// 保持满血基准、原等阶和原始掉件阈值。出土减速只影响位移，不减慢攻击。
function revive(g,stone,entry,phase){
  const v=summoned(g,entry.key,stone.x,stone.y,0,entry.level,false,entry.uid)
  if(!v)return false
  const armor=Math.ceil((v.armor||0)/2)
  if(v.armor)v.armor=armor
  v.hp=Math.ceil(bodyMax(v)/2)+armor
  resumeLife(v,entry)
  v.reinforced=v.whiteFire=true
  v.graveSlow=g.tick+4*HZ
  v.emerging=stone.outletUntil=g.tick+HZ
  if(phase)fury(g,v,HZ*.5)
  if(g.watchDead?.length)g.watchDead=g.watchDead.filter(d=>d.line!==entry.uid)
  emit(g,'dukeRise',v.x,v.y,{key:v.key,uid:v.uid})
  return true
}
function outlets(g,preferred){
  if(preferred?.length)return preferred
  const stones=g.units.filter(v=>liveStone(v,g.tick))
  return stones.length?stones:createGraves(g,2)
}
// queue_corpses。直接把预约挂在对局共享的阵亡记录上，多个白爵士不会抽中同一具。
// 新碑数量决定同时出土的上限。借用经济碑时只占用出口，不改它的采收时钟。
function request(g,duke,count,preferred,phase=false,auto=false){
  if(!g.casualties?.length)return
  const free=g.casualties.filter(a=>!a.outlet)
  if(!free.length)return
  const stones=outlets(g,preferred)
  if(!stones.length)return
  const start=preferred?.length?0:roll(g,stones.length)
  for(let i=0;i<count&&free.length;i++){
    const a=choose(g,free)
    a.outlet={master:duke.uid,stone:stones[(start+i)%stones.length].uid,phase,auto}
  }
}
function drain(g){
  const q=g.casualties
  if(!q?.length)return
  // 同帧可能有多个本体、墓碑和主动释放。所有入口共享这一帧的出土预算。
  if(g.dukeBatch?.t!==g.tick)g.dukeBatch={t:g.tick,n:0}
  for(let i=0;i<q.length&&g.dukeBatch.n<8;i++){
    const a=q[i],task=a.outlet
    if(!task)continue
    if(!byId(g,task.master)){delete a.outlet;continue}
    let stone=byId(g,task.stone)
    if(!stone||!liveStone(stone,g.tick)){
      // 碑自身的复生随碑中断。主动技能按 1.3 重新寻找仍然存在的出口。
      if(task.auto){delete a.outlet;continue}
      const pool=outlets(g)
      if(!pool.length){delete a.outlet;continue}
      stone=choose(g,pool)
      task.stone=stone.uid
    }
    if(stone.outletUntil>g.tick||roomLeft(g)<=0)continue
    if(revive(g,stone,a,task.phase)){q.splice(i--,1);g.dukeBatch.n++}
  }
}
function support(g,key,row,level){
  const v=summoned(g,key,COLS-.06,row,0,level)
  if(v)v.whiteFire=v.reinforced=true
}
export function dukeAction(g,duke,skill){
  const second=duke.commander.stage===2
  switch(skill){
    case 'opening':
      request(g,duke,120,createGraves(g,5))
      drain(g)
      break
    case 'phase':
      createGraves(g,(COLS-FRONT)*ROWS)
      request(g,duke,30,g.units.filter(v=>liveStone(v,g.tick)),true)
      drain(g)
      break
    case 'change':
      createGraves(g,1)
      break
    case 'resurrect':{
      const count=second?4:2
      request(g,duke,count,createGraves(g,count))
      drain(g)
      break
    }
    case 'command':
      for(const y of [1,3])support(g,'dancer',y,second?2:1)
      if(second)for(const y of [0,2,4])support(g,'dancer',y,0)
      break
    case 'frenzy':
      for(const v of g.units)if(v.hp>0&&v.born<=g.tick&&v.side==='z'&&v.type==='z'&&
        v.key!=='grave'&&!v.commander&&!CARDS[v.key].fort)fury(g,v,2*HZ)
      break
    case 'breach':
      for(let y=0;y<ROWS;y++)support(g,'paper',y,second?2:1)
  }
}
// 本体计时独立于技能、换行和出土中的碑。多位白爵士不重复推进同一块墓碑。
export function graveClocks(g){
  if(!g.dukeActive&&!g.casualties?.length)return
  trim(g)
  if(!g.dukeActive)return
  let owner
  for(const v of g.units)if(v.key==='whiteDuke'&&v.hp>0&&v.born<=g.tick){
    owner??=v
    const b=v.commander
    b.revivalClock-=b.rate
    if(b.revivalClock<=1e-7){
      b.revivalClock+=PERSONAL
      request(g,v,1)
    }
  }
  if(!owner){
    g.dukeActive=false
    for(const a of g.casualties||[])delete a.outlet
    return
  }
  for(const v of g.units)if(v.dukeGrave&&liveStone(v,g.tick)&&v.nextRevival<=g.tick){
    v.nextRevival=g.tick+STONE
    request(g,owner,1,[v],false,true)
  }
  drain(g)
}
