// MainGame01Front.tscn 的九列中心相对首格位置、五行中心、种植脚点和灯罩锚点。
// 与 BattleLightSource.coverage_at 共用暖光衰减，联机固定采用实体编号作光缘种子。
import { alive,around,bodyMax,heal,near,supports } from './promotions.js'
import { defeat,emit } from './field.js'
const col=[0,81,160,240,321,402,482,562,641],row=[130,230,330,429,526]
const radius=(78+96)/2*2.5
const glassX=-41+10.015267+35*.8241183,glassY=28-75+.73893064+48*.7768817
const fade=(a,b,x)=>{
  const t=Math.min(1,Math.max(0,(x-a)/(b-a)))
  return t*t*(3-2*t)
}
export function litBy(lamp,v){
  if(!near(lamp,v,2))return false
  if(near(lamp,v))return true
  const x=(col[v.x]-col[lamp.x]-glassX)/radius
  const y=-(row[v.y]-row[lamp.y]-glassY)/radius
  const dist=Math.sqrt(x*x+y*y)
  if(dist>=1.09)return false
  const phase=(lamp.uid%997)/997*2*Math.PI
  const ripple=Math.sin(x*4.6+y*7+phase)*Math.sin(x*7.1-y*3.3-phase)
  const d=dist/(1+(.053*ripple-.034)*fade(.26,.77,dist))
  return 2**(-3.8*d*d)*(1-fade(.25,1,d))*(1-(.14-.10*ripple)*fade(.15,.73,dist))>=1/255
}
export const emitting=(g,u)=>alive(g,u)&&!u.echo&&!u.ladderMute&&!(u.stun>g.tick||u.iceShell>0||u.disarmUntil>g.tick)
export function purifying(g,v){
  if(g.tierGuards)for(const u of supports(g).guards)
    if(u.key==='plantern'&&u.level>=3&&emitting(g,u)&&litBy(u,v))return true
  return false
}
export function blessing(g,lamp){
  if(!emitting(g,lamp))return
  around(g,lamp,v=>{
    if(v.type!=='p'||!litBy(lamp,v))return
    const hp=v.hp,shell=v.shell
    if(v.key!=='plantern')heal(v,Math.max(1,Math.round(.01*bodyMax(v))))
    if(shell>0&&v.shellMax)v.shell=Math.min(v.shellMax,shell+Math.max(1,Math.round(.01*v.shellMax)))
    if(v.hp>hp||v.shell>shell)emit(g,'heal',v.x,v.y,{key:'plantern',ax:lamp.x,ay:lamp.y,uid:v.uid})
  },2)
}

// PlanternProtection.absorb 先确定本次爆炸保护名单，再令最近的灯扣本体血。
// 只在本帧同步爆炸期间保存，不随战斗快照、训练样本或回放传输。
const blastScopes=new WeakMap()
export function covered(g,v,source){
  const scope=blastScopes.get(g)
  return scope?.tick===g.tick&&scope.paid.get(source?.uid??source)?.has(v.uid)
}
export function absorbBlast(g,lamp,side,source,recipient){
  let scope=blastScopes.get(g)
  if(scope?.tick!==g.tick){
    scope={tick:g.tick,paid:new Map()}
    blastScopes.set(g,scope)
  }
  const uid=source?.uid??source
  let paid=scope.paid.get(uid)
  if(!paid){paid=new Set();scope.paid.set(uid,paid)}
  around(g,lamp,v=>{if(v.type==='p')paid.add(v.uid)})
  if(lamp.inv>g.tick||lamp.chariotUntil>g.tick)return 0
  const amount=Math.min(lamp.hp,Math.max(1,Math.round(.05*bodyMax(lamp))))
  lamp.hp-=amount;lamp.hit=g.tick+3;lamp.lastHit=g.tick
  if(side)g[side].stat.damage+=amount
  emit(g,'guard',lamp.x,lamp.y,{key:'plantern',uid:lamp.uid,ax:recipient.x,ay:recipient.y})
  if(!lamp.hp)defeat(g,lamp,side,'blast',source)
  return amount
}

// 1.3 负面抑制既保留旧状态也接受新状态。冰壳耐久和梯子封印不走倒计时。
// 断光时只恢复尚未到期的部分。高坚果与南瓜头的免疫则直接清除。
const timers=['dazzle','stun','clockStop','clockSlow','disarmUntil','slow']
export const immunePlant=v=>v.type==='p'&&(v.key==='tall'&&v.level===4||v.key==='pumpkin'&&v.level>=3||v.shellLevel>=3&&v.shell>0)
export function cleanse(g,u){
  if(!u.suppressed&&!(u.dazzle>g.tick||u.stun>g.tick||u.clockSlow>g.tick||u.disarmUntil>g.tick||u.slow>g.tick||u.iceShell>0||u.ladderMute))return
  const purge=immunePlant(u),lit=!purge&&purifying(g,u)
  let pending=false
  for(const key of timers){
    const end=Math.max(u[key]||0,u.suppressed?.[key]||0)
    if(end<=g.tick)continue
    if(lit){(u.suppressed??={})[key]=end;pending=true}
    u[key]=purge||lit?0:end
  }
  const ice=Math.max(u.iceShell||0,u.suppressed?.iceShell||0)
  if(ice){
    if(lit){(u.suppressed??={}).iceShell=ice;pending=true}
    u.iceShell=purge||lit?0:ice
  }
  const mute=Math.max(u.ladderMute||0,u.suppressed?.ladderMute||0)
  if(mute){
    if(!u.ladder&&mute===1&&!u.ladderMute)delete u.suppressed.ladderMute
    else{
      if(lit){(u.suppressed??={}).ladderMute=mute;pending=true}
      u.ladderMute=purge||lit?0:mute
    }
  }
  if(!pending)delete u.suppressed
}
