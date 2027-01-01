import { CARDS,TICK_RATE as Hz } from './cards.js'
import { alive, around, near, bodyMax, supports } from './promotions.js'
import { drop } from './drops.js'
import { byId, emit, freeze, job, wound } from './field.js'
import { grantGuard } from './promotion-zombie.js'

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
    if(loss&&(!u||!immune(g,u)))amount=Math.max(0,Math.round(amount*(1-loss)))
  }
  if(!buff)return amount
  return u&&u.side===side&&aura(g,u)?amount*2:amount
}
export function protect(g,v,kind){
  if(!v||v.echo)return
  let guard,dist=Infinity
  if(v.type==='z'&&v.key!=='grave'&&g.tierAuras){
    for(const u of supports(g).buckets){
      if(u===v||!u.armor||u.side!==v.side||u.echo||
          !alive(g,u)||!near(u,v))continue
      const d=(u.x-v.x)**2+(u.y-v.y)**2
      if(d<dist){dist=d;guard=u}
    }
  }else if(v.type==='p'&&g.tierGuards){
    for(const u of supports(g).guards){
      if(u.type!=='p'||u.level<2||u.echo||u.ladderMute||!alive(g,u)||!near(u,v))continue
      if(kind==='blast'){
        if(u.key==='umbrella')return u
        if(u.key==='plantern')guard=u
      }
      if(!guard&&u.key==='tall'&&v.x+1===u.x&&v.y===u.y)guard=u
    }
  }
  return guard
}
export function immune(g,v){
  if(v.type!=='p')return false
  if(v.key==='tall'&&v.level===4||v.key==='pumpkin'&&v.level>=3||v.shell>0&&v.shellLevel>=3)return true
  if(g.tierGuards)for(const u of supports(g).guards)if(u.key==='plantern'&&u.level>=3&&!u.echo&&alive(g,u)&&near(u,v)&&!u.ladderMute)return true
  return false
}
export function shellDeath(g,v){
  const level=v.key==='pumpkin'?v.level:v.shellLevel
  if(v.key!=='pumpkin'){delete v.shellLevel;delete v.shellMax}
  if(level!==4||v.echo)return
  around(g,v,q=>{if(q.side==='z')freeze(g,q,7*Hz)})
  const cd=g.p.cd.pumpkin
  if(cd>g.tick)g.p.cd.pumpkin=g.tick+Math.ceil((cd-g.tick)/2)
  emit(g,'frost',v.x,v.y,{key:'pumpkin',uid:v.uid})
}
export function suffered(g,u,loss){
  if(u.echo||loss<=0)return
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
    const coins=Math.floor(after*20/max)-Math.floor(before*20/max)
    // Coins are round-local only. Never modify community currency here.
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
  if(k==='pomegranate'&&l===4)u.seeds=Math.min(24,(u.seeds||0)+1)
  if(k==='citron'&&l>=3&&u.refunds<6){
    u.refunds++
    u.cd=Math.max(g.tick,u.cd-Math.round((u.chargeTicks||8*Hz)*.1))
  }
}
export function sapEcho(g,v,loss,side,source){
  if(!v.resin||v.resin.end<=g.tick||v.resin.level!==4||loss<=0)return
  const n=Math.round(loss*.15)
  if(!n)return
  around(g,v,q=>{
    if(q!==v&&q.side===v.side&&q.resin?.end>g.tick&&Math.abs(q.y-v.y)+Math.abs(Math.round(q.x)-Math.round(v.x))<=1)
      wound(g,q,n,side,'sapEcho',source)
  })
}
