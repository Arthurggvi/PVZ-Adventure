import { CARDS,TICK_RATE as Hz } from './cards.js'
import { alive, around, near, bodyMax, supports } from './promotions.js'
import { drop } from './drops.js'
import { byId, defeat, emit, freeze, job, wound } from './field.js'
import { grantGuard } from './promotion-zombie.js'
import { emitting,purifying,immunePlant } from './promotion-light.js'

// Persist the attacker's identity without retaining mutable units or serializing a graph.
export function origin(u){
  return {uid:u.uid,key:u.key,...(u.level?{level:u.level}:{}),...(u.echo?{echo:true}:{}),...(u.shaded?{shadeLoss:u.degrade}:{})}
}
export function aura(g,u){
  if(!g.tierAuras||!u||u.echo)return false
  for(const v of supports(g).economy){
    if(v!==u&&v.side===u.side&&v.y===u.y&&
      Math.abs(v.x-u.x)<=1&&v.x!==u.x&&alive(g,v)&&!v.ladderMute)return true
  }
  return false
}
export function promotionPower(g,side,source,amount){
  const buff=g.tierAuras&&supports(g).economy.length
  const shade=side==='p'&&g.hasShades
  if(!source||!buff&&!shade)return amount
  const u=source.side?source:byId(g,source.uid||source)
  // HpComponent.outgoing_damage。分身劣化同时降低出手伤害，已离场的弹源沿用出手快照。
  if(shade){
    const loss=u?.shaded?u.degrade:!u?source.shadeLoss:0
    if(loss&&(!u||!suppressed(g,u)))amount=Math.max(0,Math.round(amount*(1-loss)))
  }
  if(!buff)return amount
  return u&&u.side===side&&aura(g,u)?amount*2:amount
}
export function protect(g,v,kind){
  if(!v||v.echo)return
  let guard,dist=Infinity
  if(v.type==='z'&&v.key!=='grave'&&g.tierAuras){
    for(const u of supports(g).buckets){
      if(u===v||!u.armor||u.side!==v.side||u.echo||u.silenceEnd||
          !alive(g,u)||!near(u,v))continue
      const d=(u.x-v.x)**2+(u.y-v.y)**2
      if(d<dist){dist=d;guard=u}
    }
  }else if(v.type==='p'&&g.tierGuards){
    for(const u of supports(g).guards){
      if(u.type!=='p'||u.level<2||u.echo||u.ladderMute||!alive(g,u)||!near(u,v))continue
      if(kind==='blast'){
        if(u.key==='umbrella')return u
        if(u.key==='plantern'&&emitting(g,u)){
          const d=(u.x-v.x)**2*64+(u.y-v.y)**2*100
          if(d<dist||d===dist&&u.uid<guard.uid){dist=d;guard=u}
        }
      }
      if(!guard&&u.key==='tall'&&v.x+1===u.x&&v.y===u.y&&!(v.shell>0&&v.shellLevel>=2))guard=u
    }
  }
  return guard
}
export function immune(g,v){
  return immunePlant(v)
}
export function suppressed(g,v){
  return v.type==='p'&&(immunePlant(v)||purifying(g,v))
}
export function shellDeath(g,v){
  const level=v.key==='pumpkin'?v.level:v.shellLevel
  if(v.key!=='pumpkin'){delete v.shellLevel;delete v.shellMax;delete v.shellBorn}
  if(level!==4||v.echo)return
  around(g,v,q=>{if(q.side==='z'&&q.key!=='grave'&&Math.abs(Math.round(q.x)-v.x)<=1)freeze(g,q,7*Hz)},1.5,1)
  const cd=g.p.cd.pumpkin
  if(cd>g.tick)g.p.cd.pumpkin=g.tick+Math.ceil((cd-g.tick)/2)
  emit(g,'frost',v.x,v.y,{key:'pumpkin',uid:v.uid})
}
// 咖啡和反弹的代价从本体支付，不能挪给南瓜、临时护甲或高坚果。
export function payHealth(g,u,fraction){
  if(!fraction||u.hp<=0)return u.hp>0
  const lost=Math.min(u.hp,Math.max(1,Math.round(bodyMax(u)*fraction)))
  u.hp-=lost
  if(u.level)suffered(g,u,lost)
  if(!u.hp)defeat(g,u,null,'cost')
  return u.hp>0
}
export function suffered(g,u,loss,totalLoss=loss){
  if(u.echo||totalLoss<=0)return
  if(u.key==='nut'&&u.level>=4){
    const total=(u.guardLoss||0)+loss
    u.guardLoss=total%20
    const n=total-u.guardLoss
    if(n>0)around(g,u,v=>{if(v!==u&&v.type==='p')grantGuard(g,v,n)},2,0)
  }
  if(u.key==='garlic'&&u.level>=3){
    const before=u.garlicLoss||0,after=before+loss,max=bodyMax(u)
    const suns=Math.floor(after*10/max)-Math.floor(before*10/max)
    if(suns>0)drop(g,'p',25*suns,u.x,u.y,u.uid)
    // 日光按本体计，金叶按包括技能护甲的实际损失计。南瓜是独立植株，不能替大蒜刷收益。
    const paid=u.garlicPaid??before
    const coins=Math.floor((paid+totalLoss)*20/max)-Math.floor(paid*20/max)
    u.garlicPaid=paid+totalLoss
    if(u.level===4&&coins>0){
      g.p.goldenLeaves=(g.p.goldenLeaves||0)+coins
      emit(g,'gold',u.x,u.y,{key:u.key,uid:u.uid,coins})
    }
    u.garlicLoss=after
  }
}
export function promotionKill(g,v,side,source){
  if(!source||v.echo||side!=='p'||v.side===side||v.key==='grave')return
  const u=source.side?source:byId(g,source.uid||source)
  const q=u||source
  if(!q.level||q.echo)return
  const k=q.key,l=q.level,team=g.p
  if(k==='cherry'){
    team.cd.cherry=Math.max(g.tick,(team.cd.cherry||0)-Hz)
    if(l>=2){
      const rebates=team.rebate??={}
      rebates.cherry=Math.min(CARDS.cherry.cost,(rebates.cherry||0)+25)
    }
  }
  if(k==='mine'&&l===4||k==='scaredy'&&l===4||k==='squash')drop(g,'p',k==='mine'?50:k==='scaredy'?8:25,v.x,v.y,q.uid)
  if(k==='puff'&&l>=3)job(g,'promotion',1,{effect:'puff',x:Math.round(v.x),y:v.y,level:l})
  if(!u)return
  if(k==='bite'&&l===4&&u.chew>g.tick){
    // 吞噬当帧由 bite 计算初始咀嚼时长。滞后的抛飞击杀只扣仍在进行的咀嚼。
    u.chew=Math.max(g.tick+1,u.chew-Hz)
    u.cd=Math.max(g.tick+1,u.cd-Hz)
    if(u.action==='chew')u.end=u.chew
  }
  if(k==='pomegranate'&&l===4)u.seeds=Math.min(24,(u.seeds||0)+1)
  if(k==='citron'&&l>=3&&u.refunds<6){
    const period=u.chargeTicks||8*Hz
    const refund=Math.floor((u.refunds+1)*period/10)-Math.floor(u.refunds*period/10)
    u.refunds++
    u.cd=Math.max(g.tick,u.cd-refund)
  }
}
export function sapEcho(g,v,loss,side,source){
  if(!v.resin||v.resin.end<=g.tick||v.resin.level!==4||loss<=0)return
  const n=Math.floor(loss*.15)
  if(!n)return
  const hits=new Set([v.uid])
  around(g,v,q=>{
    // board_runtime.gd neighbors includes all eight neighbors and the origin.
    if(q!==v&&q.side===v.side&&!q.jump&&!q.air&&!q.burrow&&q.resin?.end>g.tick&&Math.abs(Math.round(q.x)-Math.round(v.x))<=1)
      wound(g,q,n,side,'sapEcho',v.resin.owner||source,false,{target:q.uid,hits})
  },2,1)
}
