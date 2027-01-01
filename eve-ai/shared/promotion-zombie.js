// AdventureZombieTierTraits: entering, walking, gear loss, protection and on-death
// hooks. All sub-units are born via summoned() to keep original entry animations.
import { CARDS, TICK_RATE as Hz } from './cards.js'
import { alive,around,near,supports,heal,ruleOf,tierOf } from './promotions.js'
import { emit, summoned, wound, attackable, vanish, disarm } from './field.js'
import { litRocket } from './path-assault.js'
import { bladeResponse } from './path-city.js'
export function grantGuard(g,v,n){
  if(n>0&&v.hp>0&&!v.echo){v.guardHp=(v.guardHp||0)+n;v.guardAt=g.tick}
}
function speedBoost(g,u,speed,duration){
  u.rankBoost=speed
  u.rankBoostEnd=g.tick+Math.round(duration*Hz)
}
export function loseTierGear(g,u){
  const r=ruleOf(u)
  if(!r||u.echo)return
  switch(u.key){
    case 'cone':
      around(g,u,v=>{
        if(v.side===u.side&&v.type==='z'&&(r.radius_cells||u===v))speedBoost(g,v,r.multiplier,r.duration)
      },r.radius_cells)
      break
    case 'paper':
      u.inv=g.tick+Math.round(r.immunity*Hz)
      grantGuard(g,u,r.armor)
      break
    case 'bucket':
      if(u.level>=3)around(g,u,v=>{
        if(v.side===u.side&&v.type==='z'&&v.key!=='grave')grantGuard(g,v,200)
      })
      break
  }
}
export function tierSpeed(g,u){
  const r=ruleOf(u)
  let speed=u.chariotUntil>g.tick?2:1
  if(u.furyUntil>g.tick)speed*=2
  if(u.graveSlow>g.tick)speed*=.5
  if(u.rankBoostEnd>g.tick)speed*=u.rankBoost
  if(u.sledBoost)speed*=u.sledBoost
  if(u.rallyRun>g.tick)speed*=2
  if(u.level&&!u.echo&&!u.silenceEnd){
    switch(u.key){
      case 'clockdoor':speed*=[1,1.1,1.2,1.4,1.7][u.level];break
      case 'explorer':if(g.tick<u.born+(u.level>=3?6:3)*Hz)speed*=2;break
      case 'rocket':if(litRocket(g,u))speed*=2;break
      case 'parcel':if(u.level>=2)speed*=2;break
      case 'neonballoon':if(u.level>=2&&u.air)speed*=2;break
    }
  }
  if(!r)return speed
  switch(u.key){
    case 'pole':return speed*(u.spent?r.after_speed:r.pole_speed)
    case 'paper':return speed*(u.lost?r.speed||1:1)
    case 'football':return speed*(r.base_speed+(u.tierHits||0)*(r.hit_speed_step||0))
    case 'icecar':return speed*(1+Math.max(0,r.speed_bonus-(u.tierHits||0)*r.hit_decay))
    case 'balloon':return speed*(u.air?r.fly_speed:1)
    case 'digger':return speed*(u.burrow?r.dig_speed:r.walk_speed||1)
    case 'yeti':return speed*(1+(u.tierHits||0)*r.hit_speed)
    default:return speed*(r.speed||1)
  }
}
export function biteAmount(g,u,v,n){
  const tier=tierOf(u),r=ruleOf(u)
  let factor=tier?.bite||1
  if(u.flagBiteEnd>g.tick)factor*=u.flagBite
  if(u.key==='paper'&&r)factor*=(r.normal_bite||1)*(u.lost?r.bite||1:1)
  if(u.key==='yeti'&&r)factor*=r.bite_factor||1
  if(u.key==='imp'&&r)v.degrade=Math.max(v.degrade||0,r.degradation)
  if(u.key==='football'&&r?.bite_step){
    if(u.tierPrey!==v.uid){
      u.tierPrey=v.uid;u.tierBiteAt=g.tick
      if(!r.keep_degradation_counter)u.tierDecay=0
    }
    const count=Math.floor((g.tick-u.tierBiteAt)/(Hz*r.bite_interval))
    factor*=1+count*r.bite_step
    v.degrade=Math.max(v.degrade||0,r.initial_degradation+((u.tierDecay||0)+count)*r.degradation_step)
  }
  return Math.round(factor*n)
}
export function tierDefense(g,u,n){
  const r=ruleOf(u)
  let block=0,damage=1
  switch(u.key){
    case 'pole':if(r?.pole_dr&&!u.spent)damage-=r.pole_dr;break
    case 'football':case 'icecar':damage-=r?.reduction||0;break
    case 'dancer':if(r&&!u.called)damage-=r.pre_summon_dr;break
    case 'bungee':block=r?.block||0;break
  }
  if(g.tierAuras&&u.type==='z'&&u.key!=='grave'){
    for(const v of supports(g).military){
      if(v.side!==u.side||!alive(g,v)||v.silenceEnd)continue
      if(v.key==='flag'){block+=ruleOf(v).block;continue}
      if((v.key!=='bucket'&&v.key!=='catapult')||!near(v,u))continue
      const a=ruleOf(v)
      if(v.key==='bucket'&&(u===v||v.level>=2))damage*=1-(u===v?a.self_reduction||a.reduction:a.reduction)
      if(v.key==='catapult'&&u!==v)damage*=1-a.aura_dr
    }
  }
  if(damage<.30)damage=1-Math.min(.90,.70+(.30-damage)*.30)
  return Math.max(0,Math.round((n-block)*damage))
}
export function gearReduction(v){
  const r=ruleOf(v)
  return v.key==='door'?r?.reduction||0:v.key==='ladder'?r?.gear_reduction||0:0
}
export function tierBlast(g,u,damage,x=u.x,y=u.y,radius=1){
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(v.side!==u.side&&v.key!=='grave'&&Math.abs(v.y-y)<=radius&&
        Math.abs(Math.round(v.x)-Math.round(x))<=radius&&attackable(g,v,'all'))
      wound(g,v,damage,u.side,'blast',u)
  }
  emit(g,'blast',x,y,{key:u.key,uid:u.uid})
}
export function tierDeath(g,u){
  const r=ruleOf(u)
  if(!r||u.echo)return
  switch(u.key){
    case 'icecar':case 'digger':case 'imp':
      if(r.death_blast)tierBlast(g,u,r.death_blast,u.x,u.y,u.key==='imp'?0:1)
      if(r.death_imps)for(let i=0;i<r.death_imps;i++){
        const child=summoned(g,'imp',u.x,u.y,1,3)
        if(child&&u.reinforced)child.reinforced=true
      }
      break
    case 'giant':
      if(r.death_crush)for(const v of g.units){
        const dx=Math.round(u.x)-Math.round(v.x)
        if(v.type==='p'&&v.y===u.y&&dx>=0&&dx<=1&&alive(g,v))wound(g,v,100000,u.side,'crush',u)
      }
      break
    case 'jack':if(u.opened)tierBlast(g,u,r.blast);break
    case 'dancer':if(r.death_dancer){
      const child=summoned(g,'backup',u.x,u.y,1,u.level)
      if(child&&u.reinforced)child.reinforced=true
    }break
  }
}
export function tierZombieTick(g,u){
  if(!u.echo&&!u.silenceEnd&&u.side==='z'){
    if(u.key==='allstar'&&u.tackleReady<=g.tick){u.charge=1;delete u.tackleReady}
    if(u.key==='rocketimp'&&u.level>=2&&u.thrust>0&&!(u.inv>g.tick))u.inv=g.tick+1
    if(u.key==='neonpaper'&&u.level>=2&&u.armor>0&&g.tick-u.born>=3*Hz)disarm(g,u)
    if(u.key==='bull'&&!u.firstKnives){
      u.firstKnives=true
      bladeResponse(g,u)
    }
  }
  const r=ruleOf(u)
  if(!r||u.echo)return
  const age=g.tick-u.born
  if(u.key==='flag'){
    if(!u.commanded){
      u.commanded=true
      if(r.spawn_immunity)for(const v of g.units)if(v.side===u.side&&v.type==='z'&&v.key!=='grave'&&alive(g,v)){
        v.inv=Math.max(v.inv||0,g.tick+r.spawn_immunity*Hz)
        speedBoost(g,v,r.spawn_speed,r.spawn_immunity)
      }
    }
    if(age>0&&r.interval&&age%(Hz*r.interval)===0){
      for(const v of g.units)if(v.side===u.side&&v.type==='z'&&alive(g,v)){
        v.flagBite=r.bite_multiplier;v.flagBiteEnd=g.tick+Hz*r.bite_duration
      }
    }
  }
  if(age>0&&age%Hz===0){
    if(r.armor_per_second)grantGuard(g,u,r.armor_per_second)
    if(r.heal_per_second||r.heal)heal(u,r.heal_per_second||r.heal)
  }
  if(u.popBlast<=g.tick){
    vanish(g,u)
    tierBlast(g,u,r.landing_blast)
  }
}
