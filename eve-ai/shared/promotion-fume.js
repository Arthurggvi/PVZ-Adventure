import {TICK_RATE as Hz} from './cards.js'
import {coversLane} from './lanes.js'
import {hostile,troop} from './aim.js'
import {bodyMax,stat} from './promotions.js'
import {burn,charm,chill,stun} from './promotion-status.js'
import {emit,slow,wound} from './field.js'
import {roll} from './plant-placement.js'
import {drop} from './drops.js'
import {hurtHull} from './promotion-hulls.js'

// AdventureFumeHitEffects.MUTATION_WEIGHTS. Draw once at release.
const weights=[
  ['poison',20],['degrade',21],['fear',21],['charm',3],['burn',20],
  ['slow',23],['chill',21],['stun',19],['explode',12],['silence',19],['infusion',21]
]
export function fumeMutation(ticket){
  for(const [kind,weight] of weights)if((ticket-=weight)<0)return kind
}

// AdventureSunBeanEffect is independent of the Touch Sun Bean's finite
// storage. Only actual damage contributes, including the last damaging hit.
export function infusionHit(g,v,amount){
  const credit=(v.infusionCarry||0)+amount*v.sunInfusion
  const packets=Math.floor(credit/25)
  v.infusionCarry=credit-packets*25
  if(packets)drop(g,'p',packets*5,v.x,v.y,v.uid)
}
export function tickFume(g,v){
  if(v.silenceEnd<=g.tick)delete v.silenceEnd
  const p=v.fumePoison
  if(!p)return
  if(p.end<g.tick){delete v.fumePoison;return}
  if(p.next>g.tick)return
  p.next+=Hz/2
  const n=Math.min(40,Math.round(.02*bodyMax(v)))
  if(n)wound(g,v,n,'p','direct',p.owner)
}
function mutate(g,v,kind,owner){
  // Degradation and burn mutations share Hell Touch's non-stacking channels.
  switch(kind){
    case 'poison':
      v.fumePoison={next:v.fumePoison?.next??g.tick+Hz/2,end:g.tick+Hz,owner}
      break
    case 'fear':v.fearUntil=Math.max(v.fearUntil||0,g.tick+Hz);break
    case 'slow':slow(g,v,5*Hz);break
    case 'chill':chill(g,v,owner,1);break
    case 'stun':stun(g,v,Hz);break
    case 'silence':if(v.level)v.silenceEnd=g.tick+2*Hz;break
    case 'infusion':v.sunInfusion=(v.sunInfusion||0)+1;break
  }
}
function explode(g,hit,owner){
  const hits=new Set()
  for(let i=0,n=g.units.length;i<n;i++){
    const q=g.units[i]
    if(!coversLane(q,hit.y)||!troop(q)||!hostile(g,q,'all'))continue
    const [ox,,r,hx]=hurtHull(q)
    if(Math.abs((q.x-hit.x)*80+ox)>40+hx+r)continue
    wound(g,q,360,'p','blast',owner,false,{target:q.uid,hits})
  }
  emit(g,'splat',hit.x,hit.y,{key:'cherry',mutation:'explode',source:owner.uid})
}
// AdventureFumePromotionEffects._on_native_shot and _on_bullet_created.
// The full-row upgrade extends the ordinary 450 px/s projectile. Only the
// alternate Poseidon branch replaces a travelling shot with a pulse.
export function startFume(g,u,a){
  a.damage=Math.round(a.damage*stat(u,'damage'))
  if(u.level===4)a.mutation=fumeMutation(roll(g,u,200))
  u.fumeStacks=Math.min(7,(u.fumeStacks||0)+1)
  emit(g,'fume',u.x,u.y,{key:'fume',uid:u.uid,level:u.level,mutation:a.mutation,fullRow:true})
}
export function fumeHit(g,a,v){
  if(!troop(v))return
  const owner=a.owner
  if(g.tierAuras){
    if(a.received?.includes(v.uid))return
    ;(a.received??=[]).push(v.uid)
  }
  if(a.mutation==='explode'&&!a.consumed){
    a.consumed=true
    explode(g,v,owner)
  }
  if(v.hp<=0)return
  if(owner.level>=3){
    v.degrade=Math.max(v.degrade||0,.3)
    burn(g,v,owner,2,.45)
  }
  if(a.mutation==='charm'){
    if(!a.consumed&&charm(g,v,owner))a.consumed=true
  }else if(a.mutation)mutate(g,v,a.mutation,owner)
}
