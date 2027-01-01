import {COLS,TICK_RATE as Hz} from './cards.js'
import {attackable,byId,emit,summoned,vanish,wound} from './field.js'
import {bodyMax,tierOf} from './promotions.js'
import {snowLayer} from './path-assault-ice.js'

// 仅在等阶、力量与皇帝确定生命后初始化。另行携带的小鬼在破冰时才穿雪甲。
export function assaultBorn(g,u){
  switch(u.key){
    case 'statue':
      u.hp=u.maxHp=u.bodyMax=bodyMax(u)*2
      if(u.baseBody)u.baseBody*=2
      break
    case 'frostimp':snowLayer(u);break
    case 'rocketimp':
      u.thrust=12
      if(u.level>=2)u.inv=u.born+12+Hz
      break
    case 'coaster':if(u.level===4)u.chain=3;break
    case 'neondancer':u.call=u.born;break
    case 'neongiant':if(u.level>=3)u.nextToss=u.born+5*Hz;break
    case 'paparazzo':u.focus=u.born;break
    case 'mushroom':u.cd=u.born;break
  }
}
export function replaceGear(g,u){
  if(u.level<3||u.echo||u.silenceEnd)return false
  if(u.key==='frostimp'&&u.snowLayers===1)snowLayer(u)
  else if(u.key==='rocket'&&!u.rehelmet){
    u.rehelmet=true;u.helmet=2;u.armor=tierOf(u).gear[1];u.hp+=u.armor
  }else return false
  emit(g,'clank',u.x,u.y,{key:u.key,uid:u.uid})
  return true
}
export function statueCrack(g,u){
  if(u.firstStone||u.hp>bodyMax(u)/2||u.side!=='z'||u.echo)return
  u.firstStone=true
  emit(g,'clank',u.x,u.y,{key:u.key,uid:u.uid})
  // 最内层沿用原有 defeat 中的替换路径。单发击穿两层时两次出壳都成立。
  if(u.level===4&&!u.silenceEnd)splitOff(g,u,1)
}
export function splitOff(g,u,delay=4){
  const child=summoned(g,'basic',u.x,u.y,delay,u.level)
  if(child&&u.reinforced)child.reinforced=true
  return child
}
export function refundBasic(g,v){
  const n=Math.min(25,v.basicRefund)
  if(!(n>0)||v.echo||v.reinforced||v.side!=='z'||v.level<2||v.silenceEnd)return
  delete v.basicRefund
  const side=g.z
  side.money+=n;side.stat.earned+=n
  const proc=side.proc?.at===g.tick?side.proc:null
  side.proc={...proc,at:g.tick,n:(proc?.n||0)+n}
}
export function thrustStep(u){
  return (u.level>=3?4:2)/12
}
export function finishThrust(g,u){
  delete u.thrust
  if(u.level>=2)u.inv=Math.max(u.inv===u.born+12+Hz?0:u.inv||0,g.tick+Hz)
}
export const litRocket=(g,u)=>u.level>=2&&(u.level===4||g.tick<u.born+(u.level===2?3:6)*Hz)
export function bitePace(g,u){
  let factor=u.rallyBite>g.tick?2:1
  if(!u.echo&&!u.silenceEnd&&(u.skiDash>0||u.key==='rocket'&&litRocket(g,u)))factor*=2
  return factor
}
export function burnCell(g,u,v){
  const receipt={target:v.uid}
  wound(g,v,100000,u.side,'blast',u,false,receipt)
  emit(g,'burn',v.x,v.y,{key:u.key})
  if(u.level!==4||u.echo||u.silenceEnd||receipt.casualty!==v.uid||v.type!=='p')return
  const x=v.x,y=v.y,end=g.tick+6*Hz
  const existing=g.zones.find(a=>a.kind==='crater'&&a.x===x&&a.y===y)
  if(!existing)g.zones.push({kind:'crater',x,y,end,torch:end})
  else if(existing.end<end){
    // 火把不能缩短毁灭菇的坑洞。已有封锁到期以前仍然禁止新建墓碑。
    if(existing.torch!==existing.end)existing.graveUntil=existing.end
    existing.end=existing.torch=end
  }
}
// 投掷前重新扫一遍本行，跳过已封、已被在途雪弹锁定的目标。不会缓存过期的对象引用。
export function snowTargets(g,u){
  const count=u.level===4?3:u.level>=3||u.level===2&&!u.firstSnow?2:1
  const range=u.level>=3?COLS:4
  const list=[]
  for(const v of g.units){
    if(v.type!=='p'||v.side===u.side||v.y!==u.y||v.x>u.x+.26||u.x-v.x>range||
      v.iceShell>0||v.suppressed?.iceShell>0||v.travel>g.tick||!attackable(g,v)||
      v.key==='spike'||v.key==='rock'||v.key==='star'&&v.level)continue
    if(g.shots.some(a=>a.key==='snowball'&&a.aim===v.uid&&!a.missed))continue
    let i=list.length
    while(i&&list[i-1].x<v.x)i--
    if(i>=count)continue
    list.splice(i,0,v)
    if(list.length>count)list.pop()
  }
  return list
}
export function leaveSpore(g,u,x){
  const spore=summoned(g,'fungus',x,u.y)
  if(!spore)return
  spore.mist=u.level;spore.cd=spore.born
  if(u.reinforced)spore.reinforced=true
  const trail=u.spawnedFungi??=[]
  for(let i=trail.length-1;i>=0;i--)if(!byId(g,trail[i]))trail.splice(i,1)
  if(trail.length>=3)vanish(g,byId(g,trail.shift()))
  trail.push(spore.uid)
}
export function trailMist(g,u,from){
  if(u.level<3||u.echo||u.silenceEnd||u.side!=='z'||u.x>=from)return
  u.mistPath=(u.mistPath||0)+from-u.x
  while(u.mistPath>=2-1e-8){
    u.mistPath=Math.max(0,u.mistPath-2)
    leaveSpore(g,u,u.x+u.mistPath)
  }
}
