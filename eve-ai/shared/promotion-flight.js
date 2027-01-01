// Secondary missiles are snapshots, not references to live plants. Only the
// carrier identifies the damage owner after a dig, transformation or reconnect.
import {CARDS, TICK_RATE as Hz, vehicle} from './cards.js'
import {byId, emit, freeze, job, slow, wound} from './field.js'
import {hostile, troop} from './aim.js'
import {laneGap, nearestLane} from './lanes.js'
import {roll} from './plant-placement.js'
import {origin} from './promotion-damage.js'
import {maxHp,stat} from './promotions.js'
import {burn, charm, chill, ignitePoints, knock, pepperMark, stun, triggerFire} from './promotion-status.js'
import {chargeBonus} from './promotion-volley.js'
import {strengthened} from './tarot.js'

const tau=2*Math.PI
const live=(g,v)=>troop(v)&&hostile(g,v,'air')
const credit=a=>a.owner||a.source
const statusDamage=(g,v,n,a)=>wound(g,v,Math.round(n),'p','pierce',credit(a))
const square=(g,x,y,r,f)=>{
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(Math.abs(v.x-x)<=r&&laneGap(v,y)<=r&&live(g,v))f(v)
  }
}
function subshot(g,a,angle,speed,damage,variant,skip){
  const b={key:'star',side:'p',x:a.x,y:a.y,t:g.tick,source:a.source,owner:a.owner,focus:true,
    dx:speed*Math.cos(angle)/(80*Hz),dy:speed*Math.sin(angle)/(100*Hz),damage:Math.round(damage),variant,skip}
  g.shots.push(b)
  return b
}
function circle(g,a,n,damage,type,skip,offset=0){
  for(let i=0;i<n;i++)subshot(g,a,offset+i*tau/n,300,damage,type,skip)
}
function schedule(g,a,kind,delay,data={}){
  job(g,'promotionFlight',delay,{type:kind,x:a.x,y:a.y,source:a.source,owner:a.owner,...data})
}
export function attackJob(g,a){
  switch(a.type){
    case 'seed':g.shots.push({...a.seed,t:g.tick});break
    case 'meteor':
      square(g,a.x,a.y,.5,v=>statusDamage(g,v,120,a))
      emit(g,'splat',a.x,a.y,{key:'star'})
      circle(g,a,8,20,'red')
      circle(g,a,8,20,'red',0,tau/16)
      break
    case 'glow':
      square(g,a.x,a.y,1,v=>{
        if(v.glowUntil>g.tick)return
        v.glowUntil=g.tick+3
        statusDamage(g,v,1,a)
      })
      if(a.end>g.tick+3)schedule(g,a,'glow',3,{end:a.end})
      break
  }
  return true
}
export function starVolley(g,u){
  if(u.level!==4)return
  u.starCount=((u.starCount||0)+1)%3
  if(u.starCount)return
  const pool=g.units.filter(v=>live(g,v))
  if(!pool.length)return
  const v=pool[roll(g,u,pool.length)]
  const a={x:Math.round(v.x),y:v.y,source:u.uid,owner:origin(u)}
  emit(g,'mark',a.x,a.y,{key:'star'})
  schedule(g,a,'meteor',10)
}
export function starExtras(g,u,a,angle){
  if(u.level>=2)subshot(g,a,angle-Math.PI/5,300,a.damage*.3,'violet')
  if(u.level>=3)subshot(g,a,angle,320,a.damage*.3,'blue')
}
export function prepareShot(g,u,a,index,opts){
  const level=u.level
  if(!level)return
  const k=u.key
  switch(k){
    case 'pea':
      if(roll(g,u,2)){
        a.key='fire';a.heated=true;a.tempered=true;a.damage=Math.round(a.damage*1.2)
      }
      if(level>=2)a.through=[]
      if(level>=3){
        a.damage=Math.round(a.damage*(1+(u.hotBlood||0)*.05))
        u.hotBlood=Math.min((u.hotBlood||0)+1,14)
      }
      break
    case 'repeat':{
      a.damage=Math.round(a.damage*stat(u,'damage')*(index>1?.8:1))
      const variant=roll(g,u,4)+1
      if(variant<=level)a.variant=['','frost','shock','morning','kaguya'][variant]
      break
    }
    case 'split':if(index>0)a.damage=Math.round(a.damage*.7);break
    case 'fume':
      a.damage=Math.round(a.damage*stat(u,'damage'))
      if(level>=2){delete a.stop;u.fumeStacks=Math.min(7,(u.fumeStacks||0)+1)}
      if(level===4){
        const mutation=roll(g,u,1000)
        if(mutation<75)a.mutation=mutation<15?'charm':'explode'
      }
      break
    case 'scaredy':
      if(level===4)a.damage=Math.round(a.damage*(1+Math.min(10,Math.floor(g.p.money/10)*.01)))
      break
    case 'puff':if(level>=2)delete a.stop;break
    case 'cactus':
      a.round=opts.round??g.tick
      if(index)a.extra=true
      break
    case 'citron':{
      const family=level===4?chargeBonus(g,u):0
      u.refunds=0;u.chargeTicks=8*Hz-family*6
      a.damage=Math.round(a.damage*(1+family*.3))
      a.through=[];a.nextCell=a.x+1
      break
    }
    case 'electric':a.dx*=.8;break
    case 'pomegranate':
      if(level>=2)a.seedHeat=(opts.seed??index)%2===0
      if(level>=3){
        const seed={...a,fresh:false,damage:Math.round(a.damage*.4)}
        schedule(g,a,'seed',2,{seed})
        schedule(g,a,'seed',5,{seed})
      }
      break
    case 'dandelion':a.aim=opts.aim||0;break
    case 'magic':{
      const draw=roll(g,u,4)+1
      if(draw<=level){
        a.suit=draw
        if(draw===3||level>=2)a.through=[]
        if(draw===4)a.returns=true
      }
      break
    }
  }
}

function strength(a,suit){
  const n=a.suit===suit?1:a.owner.level>=2?.3:0
  return a.orbit?n*.5:n
}
export function powerFor(g,a,v,n){
  const s=a.owner
  if(!s?.level||a.loki)return n
  if(s.key==='pea'&&s.level>=2)n*=[1.1,.45,.25][a.through.length]||0
  if(s.key==='boom'&&s.level>=3)n+=Math.max(0,maxHp(v)-v.hp)*.09
  if(s.key==='magic'&&a.suit)n*=1+strength(a,1)
  if((s.key==='seeker'||s.key==='scaredy')&&s.level>=2&&v.armor>0)n*=2
  if(s.key==='cactus'&&a.extra)n*=.1
  return Math.round(n)
}
function suitHit(g,a,v){
  const s=a.owner
  stun(g,v,Math.round(6*strength(a,1)))
  if(strength(a,3))burn(g,v,s,strength(a,3))
  if(strength(a,4)){
    v.degrade=Math.max(v.degrade||0,.3*strength(a,4))
    ignitePoints(g,v,s,2*strength(a,4))
  }
  if(a.orbit||a.divided||!strength(a,2))return
  a.divided=true
  const count=a.suit===2?6:2
  for(let i=0;i<count;i++){
    const angle=i*tau/count
    const b=subshot(g,a,angle,0,a.damage*.4,'orbit',v.uid)
    b.key='magic';b.suit=a.suit;b.through=[]
    b.orbit={x:a.x,y:a.y,angle}
  }
}
export function deflect(g,a){
  if(a.orbit){
    const t=g.tick-a.t,angle=a.orbit.angle+t*tau/Hz
    a.dx=a.orbit.x+Math.cos(angle)-a.x
    a.dy=a.orbit.y+Math.sin(angle)-a.y
    return t<Hz
  }
  if(a.guided||a.key==='cactus'&&a.high&&a.owner?.level){
    let q=byId(g,a.aim)
    if(!q||!a.guided&&!q.air||a.through?.includes(q.uid)){
      let distance=Infinity
      q=null
      for(const v of g.units){
        if(!a.guided&&!v.air||!live(g,v)||a.through?.includes(v.uid))continue
        const d=(v.x-a.x)**2+laneGap(v,a.y)**2
        if(d<distance){distance=d;q=v}
      }
      a.aim=q?.uid||0
    }
    if(q){
      const angle=Math.atan2((nearestLane(q,a.y)-a.y)*100,(q.x-a.x)*80)
      a.dx=300*Math.cos(angle)/(80*Hz);a.dy=300*Math.sin(angle)/(100*Hz)
    }
  }
  if(a.variant==='morningStar'&&g.tick-a.t>=5){
    circle(g,a,3,a.damage*.45,'lightStar',a.skip)
    return false
  }
  return true
}
export function pierce(g,a,v,dealt){
  const s=a.owner
  if(!s?.level||a.loki)return true
  if(s.key==='pea')return a.through.length<3
  if(s.key==='magic'){
    if(a.suit===3&&!a.orbit)return true
    return a.through.length<(strength(a,3)?2:1)
  }
  if(s.key==='citron'){
    if(v.hp>0)return false
    a.damage-=strengthened(g,'p',s.key)&&!s.echo?Math.ceil(dealt/2):dealt
    return a.damage>0
  }
  return true
}

export function torchHit(g,a,v,splash=false){
  if(v.hp<=0||v.side!=='z'||!a.torch&&!(splash&&a.key==='fire'))return
  const s=a.torch||a.owner
  if(!s)return
  if(a.torch)burn(g,v,s,2,.5)
  triggerFire(g,v,s)
  if(!a.torch)return
  if(s.level>=2)ignitePoints(g,v,s,(splash?.125:.5)*(a.reflected?.5:1))
  if(s.level>=3)knock(g,v,12/80)
}
function coldPea(g,v,s){
  slow(g,v,3*Hz)
  if(s.level>=2)chill(g,v,s,2,s.level>=3)
  if(s.level>=3&&!(v.stun>g.tick)){
    freeze(g,v,4)
    if(v.stun>g.tick)wound(g,v,20,'p','under',s)
  }
}
function appleStatus(g,v,a){
  const s=a.owner
  if(a.gem===1)stun(g,v,.75*Hz)
  if(a.gem===2){burn(g,v,s,5);ignitePoints(g,v,s,2)}
  if(a.gem===3){slow(g,v,7*Hz);chill(g,v,s,2)}
}
function poison(g,a,v){
  if(a.owner.level<3||v.hp<=0||!troop(v))return
  v.cornPoison=Math.min(5,(v.cornPoison||0)+1)
  v.cornSource=a.owner
}
export function landing(g,a,direct){
  const s=a.owner
  if(a.cob){
    square(g,a.x,a.y,1.56,v=>{
      if(laneGap(v,a.y)<=1&&wound(g,v,a.damage,'p','ash',credit(a)))torchHit(g,a,v,true)
    })
    emit(g,'splat',a.x,a.y,{key:'cherry'})
    return
  }
  if(!s?.level||a.loki)return
  if(a.key==='apple'&&a.gem&&a.gem!==4)square(g,a.x,a.y,1.49,v=>{
    if(v!==direct)appleStatus(g,v,a)
  })
  if(a.cabbage)square(g,a.x,a.y,1.49,v=>{
    if(v!==direct&&(a.cabbage&1)&&Math.abs(v.x-a.x)<=.5&&laneGap(v,a.y)===0)statusDamage(g,v,a.damage,a)
    if(a.cabbage&4){stun(g,v,Hz);knock(g,v,1,Hz/2,true)}
    if(a.cabbage&8)wound(g,v,600,'p','blast',s)
  })
  if(a.key==='kernel'&&s.level>=2){
    // Six independent 20% strikes share the one visible arc. Resolve at the
    // landing position rather than retargeting enemies outside the 3x3 area.
    const choices=[]
    square(g,a.x,a.y,1.49,v=>choices.push(v))
    for(let i=0;i<6&&choices.length;i++){
      const j=roll(g,a,choices.length),v=choices[j]
      if(wound(g,v,Math.max(1,Math.round(a.damage*.2)),'p','under',s))poison(g,a,v)
      if(v.hp<=0)choices.splice(j,1)
    }
  }
}
export function onHit(g,a,v,power,damage,splash=false){
  const s=a.owner
  if(!damage||v.side!=='z')return
  torchHit(g,a,v,splash)
  if(a.loki&&a.variant==='morningStar'){circle(g,a,3,power*.45,'lightStar',v.uid);return}
  if(a.loki)return
  if(!s?.level)return
  if(s.key==='pepperpult'){pepperMark(g,v,s);return}
  if(s.key==='dandelion'&&s.level>=2){burn(g,v,s,3);return}
  if(splash)return
  if(a.variant==='red'){ignitePoints(g,v,s,1);return}
  if(a.variant==='violet'){stun(g,v,4);return}
  if(a.variant==='blue'){chill(g,v,s,2);return}
  if(a.variant==='morningStar'){
    circle(g,a,3,a.damage*.45,'lightStar',v.uid)
    return
  }
  if(a.variant==='lightStar')return
  switch(s.key){
    case 'pea':
      if(a.tempered)knock(g,v,.3)
      if(s.level===4)square(g,v.x,v.y,1.2,q=>{
        if(q!==v&&((q.x-v.x)*80)**2+(laneGap(q,v.y)*100)**2<=96**2)statusDamage(g,q,power*.25,a)
      })
      break
    case 'snow':
      if(a.key!=='snow')break
      coldPea(g,v,s)
      square(g,v.x,v.y,.8,q=>{
        if(v!==q&&statusDamage(g,q,power*.5,a))coldPea(g,q,s)
      })
      break
    case 'repeat':
      if(a.variant==='frost'){slow(g,v,3*Hz);chill(g,v,s,1,true)}
      if(a.variant==='shock'){
        stun(g,v,8)
        if(!(v.armor>0&&CARDS[v.key].screen)&&!vehicle(v))knock(g,v,.3)
      }
      if(a.variant==='morning')circle(g,a,5,power*.4,'morningStar',v.uid)
      if(a.variant==='kaguya'){
        schedule(g,a,'glow',1,{end:g.tick+3*Hz})
        emit(g,'fume',a.x,a.y,{key:'star'})
      }
      break
    case 'fume':
      if(s.level>=3){v.degrade=Math.max(.3,v.degrade||0);burn(g,v,s,2,.45)}
      if(a.mutation==='charm'&&charm(g,v,s))delete a.mutation
      if(a.mutation==='explode'){
        delete a.mutation
        square(g,v.x,v.y,1.49,q=>wound(g,q,360,'p','blast',s))
        emit(g,'splat',v.x,v.y,{key:'cherry'})
      }
      break
    case 'cactus':
      if(s.level>=2){
        const marks=v.quillRound??={}
        if(marks[s.uid]===a.round)return
        marks[s.uid]=a.round
        v.wounds=Math.min(50,(v.wounds||0)+20)
      }
      break
    case 'apple':appleStatus(g,v,a);break
    case 'cabbage':
      if(a.cabbage&2){burn(g,v,s,3);ignitePoints(g,v,s,1.5)}
      break
    case 'corn':if(a.key==='kernel')poison(g,a,v);break
    case 'citron':if(s.level>=2)knock(g,v,.15);break
    case 'seeker':
      if(s.level>=3){
        freeze(g,v,5*Hz);slow(g,v,8*Hz)
        v.fragile=(v.fragile||0)+20
      }
      break
    case 'electric':if(s.level>=3)stun(g,v,2);break
    case 'magic':if(a.suit)suitHit(g,a,v);break
    case 'pomegranate':
      if(s.level>=2){
        if(a.seedHeat)burn(g,v,s,2)
        else chill(g,v,s,2)
      }
      break
  }
}
// Death hooks run inside wound(), so mark before a potentially fatal hit.
export function markHit(a,v){
  const s=a.owner
  if(!s?.level||a.loki||v.side!=='z'||v.echo||!troop(v))return
  if(s.key==='snow'&&s.level===4&&a.key==='snow')v.skadi=s
  if(s.key==='cactus'&&s.level>=3)v.cactusMark=s
}

export function thunder(g,a){
  if(a.owner?.level<2||!a.nextCell||a.x<a.nextCell)return
  a.nextCell++
  square(g,a.x,a.y,1.49,v=>{
    if(statusDamage(g,v,80,a))stun(g,v,Hz/2)
  })
  emit(g,'bolt',a.x,a.y-1,{key:'citron',ax:a.x,ay:a.y})
}
export function arcJump(g,a,from,damage){
  if(!(a.owner?.level>=2))return
  let chosen,best=Infinity
  for(const v of g.units){
    if(!live(g,v)||v===from||laneGap(v,from.y)>1||Math.abs(v.x-from.x)>2)continue
    const d=(v.x-from.x)**2+laneGap(v,from.y)**2
    if(d<best){chosen=v;best=d}
  }
  if(!chosen)return
  emit(g,'bolt',from.x,from.y,{ax:chosen.x,ay:chosen.y,key:'electric'})
  if(wound(g,chosen,damage,'p','under',a.owner)&&a.owner.level>=3)stun(g,chosen,2)
}
// Only level-four electric balls participate. Pair within each owner group,
// once per two ticks, and credit a given victim at most once for this group.
export function matrix(g){
  if(g.tick%2)return
  let groups
  for(const a of g.shots)if(a.key==='electric'&&a.owner?.level===4){
    groups??={}
    ;(groups[a.source]??=[]).push(a)
  }
  if(!groups)return
  for(const balls of Object.values(groups)){
    if(balls.length<2)continue
    const seen=new Set()
    for(let i=0;i<balls.length;i++)for(let j=i+1;j<balls.length;j++){
      const a=balls[i],b=balls[j],dx=b.x-a.x,dy=b.y-a.y
      const len=dx*dx+dy*dy||1
      if(g.tick%6===0)emit(g,'bolt',a.x,a.y,{key:'electric',ax:b.x,ay:b.y})
      for(const v of g.units){
        if(seen.has(v.uid)||!live(g,v))continue
        const t=Math.min(1,Math.max(0,((v.x-a.x)*dx+(v.y-a.y)*dy)/len))
        if((v.x-a.x-dx*t)**2+laneGap(v,a.y+dy*t)**2>.16)continue
        seen.add(v.uid)
        wound(g,v,5,'p','under',a.owner)
      }
    }
  }
}
