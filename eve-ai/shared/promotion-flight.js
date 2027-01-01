// Secondary missiles are snapshots, not references to live plants. Only the
// carrier identifies the damage owner after a dig, transformation or reconnect.
import {CARDS, COLS, TICK_RATE as Hz, vehicle} from './cards.js'
import {byId, emit, freeze, job, slow, wound} from './field.js'
import {hostile, troop} from './aim.js'
import {laneGap, nearestLane} from './lanes.js'
import {roll} from './plant-placement.js'
import {origin} from './promotion-damage.js'
import {bodyMax,stat} from './promotions.js'
import {burn, chill, ignitePoints, knock, pepperMark, stun, triggerFire} from './promotion-status.js'
import {chargeBonus} from './promotion-volley.js'
import {poisonCorn} from './promotion-corn.js'
import {appleReach,coldReach,matrixContact} from './promotion-hulls.js'
import {accelerateStar,forkStar,galaxyPositions,galaxyContact} from './promotion-repeater.js'

const tau=2*Math.PI
const live=(g,v)=>troop(v)&&hostile(g,v,'air')
const credit=a=>a.owner||a.source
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
function schedule(g,a,kind,delay,data={}){
  job(g,'promotionFlight',delay,{type:kind,x:a.x,y:a.y,source:a.source,owner:a.owner,...data})
}
export function attackJob(g,a){
  switch(a.type){
    case 'toss':g.shots.push({...a.shot,t:g.tick});break
    case 'seed':g.shots.push({...a.seed,t:g.tick});break
    case 'meteor':meteorImpact(g,a);break
    case 'secondRing':redStars(g,a,true);break
    case 'glow':{
      const {end}=a,born=a.born??end-3*Hz,seed=a.seed??a.source
      const points=galaxyPositions(seed,(g.tick-born)/Hz)
      square(g,a.x,a.y,2.5,v=>{
        if(v.glowUntil>g.tick||!galaxyContact(a,v,points))return
        v.glowUntil=g.tick+3
        wound(g,v,1,'p','direct',a.owner)
      })
      if(end>=g.tick+3)schedule(g,a,'glow',3,{end,born,seed})
      break
    }
  }
  return true
}
// starfruit_battle_runtime.gd。坠落追到最后一块有效格，红星两圈共用本格排除名单。
const meteorTarget=(g,v)=>troop(v)&&hostile(g,v,'all')&&v.x>=-.5&&v.x<COLS-.5
const fall=Math.ceil(.61*Hz)
function follow(g,a){
  const v=byId(g,a.aim)
  if(v&&meteorTarget(g,v)){a.x=Math.round(v.x);a.y=v.y}
}
export function steerMeteors(g){
  for(const a of g.jobs)if(a.type==='meteor')follow(g,a)
}
function redStars(g,a,second){
  const offset=second?tau/24:0,speed=300*(second?1.03:1.39)
  for(let i=0;i<12;i++){
    const direction=offset+tau*i/12
    const q=subshot(g,a,direction,speed,CARDS.star.damage*.3,'red')
    q.x+=25*Math.cos(direction)/80
    q.y+=25*Math.sin(direction)/100
    q.ignore=a.ignore
    q.range=80*3.2
    q.volley=i
  }
}
function meteorImpact(g,a){
  follow(g,a)
  const hits=new Set()
  a.ignore=[]
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(v.y!==a.y||Math.round(v.x)!==a.x||!meteorTarget(g,v))continue
    a.ignore.push(v.uid)
    wound(g,v,120,'p','under',a.owner,false,{target:v.uid,hits})
  }
  emit(g,'splat',a.x,a.y,{key:'star',star:true,variant:'red',meteor:true,source:a.source})
  redStars(g,a,false)
  schedule(g,a,'secondRing',Math.ceil(.15*Hz),{ignore:a.ignore})
}
export function starVolley(g,u){
  if(u.level!==4)return
  u.starCount=((u.starCount||0)+1)%3
  if(u.starCount)return
  const pool=g.units.filter(v=>meteorTarget(g,v))
  if(!pool.length)return
  const v=pool[roll(g,u,pool.length)]
  const a={x:Math.round(v.x),y:v.y,source:u.uid,owner:origin(u)}
  emit(g,'mark',a.x,a.y,{key:'star',source:u.uid,aim:v.uid})
  schedule(g,a,'meteor',fall,{born:g.tick,aim:v.uid})
  g.meteorUntil=g.tick+fall
}
export function starExtras(g,u,a,angle,next,dx,dy){
  // starfruit_volley.gd 取两条实际瞄准方向的角平分线，基础五角并非等分。
  const x=Math.cos(angle),y=Math.sin(angle)
  const between=Math.atan2(y+Math.sin(next),x+Math.cos(next))
  const violet=subshot(g,a,between,300*1.13,a.damage*.3,'violet')
  violet.x+=(dx*.5+5*Math.cos(between))/80
  violet.y+=(dy*.5+5*Math.sin(between))/100
  violet.volley=a.volley+1
  if(u.level<3)return
  const blue=subshot(g,a,angle,300*1.38,a.damage*.3,'blue')
  blue.x+=10*x/80
  blue.y+=10*y/100
  blue.volley=a.volley+2
}
export function prepareShot(g,u,a,index,opts){
  const level=u.key==='gatling'?u.baseLevel:u.level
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
    case 'gatling':case 'repeat':{
      if(k==='repeat')a.damage=Math.round(a.damage*stat(u,'damage')*(index>1?.8:1))
      else if(!u.level)a.owner.ammo=level
      const variant=roll(g,u,4)+1
      if(variant<=level)a.variant=['','frost','shock','morning','kaguya'][variant]
      if(a.variant==='morning'||a.variant==='kaguya')a.pulseSeed=u.pulseSeed
      break
    }
    case 'split':if(index>0)a.damage=Math.round(a.damage*.7);break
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
      u.refunds=0;u.chargeTicks??=8*Hz-family*6
      a.damage=Math.round(a.damage*(1+family*.3))
      a.through=[];a.nextCell=a.x+1
      break
    }
    case 'electric':a.dx*=.8;break
    case 'pomegranate':
      // _ammo_serial advances per emitted payload, including the two delayed
      // copies. Each extra seed has its own .025 s offset and rotated muzzle.
      for(let i=0;i<(level>=3?3:1);i++){
        const seed=i?{...a,seedEcho:i,damage:Math.round(a.damage*.4)}:a
        if(level>=2){
          seed.seedHeat=!u.seedSerial
          u.seedSerial=seed.seedHeat?1:0
        }
        const delay=(opts.pod||0)*.025+i*.12
        if(delay>0)schedule(g,a,'seed',Math.ceil(delay*Hz),{seed})
      }
      break
    case 'dandelion':
      a.aim=opts.aim||0
      if(a.aim){a.seekSeed=true;a.sourceLane=u.y}
      break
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
  if(s.key==='boom'&&s.level>=3&&troop(v)){
    // BloomerangDamage.bonus_for reads body HP. Breaking off a helmet
    // alone never counts as lost health and bosses cap just the bonus.
    const max=bodyMax(v),bonus=Math.floor(Math.max(0,max-v.hp+(v.armor||0))*.09)
    n+=CARDS[v.key].boss?Math.min(bonus,Math.floor(max*.0008)):bonus
  }
  if(s.key==='magic'&&a.suit)n*=1+strength(a,1)
  if((s.key==='seeker'||s.key==='scaredy')&&s.level>=2&&v.armor>0)n*=2
  if(s.key==='cactus'&&a.extra)n*=.1
  return Math.round(n)
}
function suitHit(g,a,v,receipt){
  const s=a.owner
  stun(g,v,Math.round(6*strength(a,1)))
  if(strength(a,3))burn(g,v,s,1,strength(a,3))
  if(strength(a,4)){
    v.degrade=Math.max(v.degrade||0,.3*strength(a,4))
    ignitePoints(g,v,s,(a.suit===4?2:1)*(a.orbit?.5:1))
  }
  if(a.orbit||a.divided||!strength(a,2))return
  a.divided=true
  const count=a.suit===2?6:2
  for(let i=0;i<count;i++){
    const angle=i*tau/count
    const b=subshot(g,a,angle,0,a.damage*.4,'orbit',v.uid)
    b.key='magic';b.suit=a.suit;b.through=[]
    if(receipt?.target&&receipt.target!==v.uid)b.ignore=[receipt.target]
    b.orbit={x:a.x,y:a.y,angle}
    b.x+=Math.cos(angle)*.24
    b.y+=Math.sin(angle)*.24
  }
}
export function deflect(g,a){
  if(a.orbit){
    const t=(g.tick-a.t)/Hz
    if(t>=3)return false
    const age=t+1/Hz,angle=a.orbit.angle+age*1.35,r=.24+.76*Math.min(1,age/.65)
    a.dx=a.orbit.x+Math.cos(angle)*r-a.x
    a.dy=a.orbit.y+Math.sin(angle)*r-a.y
    return true
  }
  if(a.guided||a.key==='cactus'&&a.high&&a.owner?.level){
    let q=byId(g,a.aim)
    if(!q||!a.guided&&!q.air||a.through?.includes(q.uid)){
      let distance=Infinity
      q=null
      for(const v of g.units){
        if(!a.guided&&!v.air||!live(g,v)||a.through?.includes(v.uid))continue
        const d=((v.x-a.x)*80)**2+(laneGap(v,a.y)*100)**2
        if(d<distance){distance=d;q=v}
      }
      a.aim=q?.uid||0
    }
    if(q){
      let angle=Math.atan2((nearestLane(q,a.y)-a.y)*100,(q.x-a.x)*80)
      if(a.key==='cactus'){
        const heading=Math.atan2(a.dy*100,a.dx*80),delta=angle-heading
        const limit=tau*1.6/Hz
        if(a.steered||Math.cos(delta)>0)
          angle=heading+Math.max(-limit,Math.min(limit,Math.atan2(Math.sin(delta),Math.cos(delta))))
        a.steered=true
      }
      a.dx=300*Math.cos(angle)/(80*Hz);a.dy=300*Math.sin(angle)/(100*Hz)
    }
  }
  if(a.variant==='morningStar'||a.variant==='lightStar')return accelerateStar(g,a)
  return true
}
export function pierce(g,a,v,dealt,pool){
  const s=a.owner
  if(!s?.level||a.loki)return true
  if(s.key==='pea')return a.through.length<3
  if(s.key==='magic'){
    if(a.suit===3&&!a.orbit)return true
    return a.through.length<(strength(a,3)?2:1)
  }
  if(s.key==='citron'){
    if(!pool?.casualty||!pool.resolved||!pool.unspent)return false
    a.damage=Math.floor(a.damage*Math.min(1,pool.unspent/pool.resolved))
    return a.damage>0
  }
  return true
}

export function torchHit(g,a,v,splash=false,reacted=false){
  if(v.hp<=0||v.side!=='z'||!a.torch&&!(splash&&a.key==='fire'))return
  const s=a.torch||a.owner
  if(!s)return
  if(a.torch)burn(g,v,s,2,.5)
  if(!reacted)triggerFire(g,v,s)
  if(!a.torch)return
  if(s.level>=2)ignitePoints(g,v,s,(splash?.125:.5)*(a.reflected?.5:1))
  if(s.level>=3)knock(g,v,12/80)
}
function coldPea(g,v,s,prism=false){
  if(s.level>=2)chill(g,v,s,prism?7:2,s.level>=3)
  if(v.armor>0&&CARDS[v.key].screen)return
  slow(g,v,3*Hz)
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
function cabbageLanding(g,a,direct,receipt){
  // CabbageLanding._apply uses one hit scope. Black replaces a gold or
  // ordinary impact, and giant knock-up is independent of splash damage.
  const flags=a.cabbage,black=!!(flags&8),gold=!!(flags&1),giant=!!(flags&4)
  if(!(black||gold||giant))return
  const hits=receipt?.hits||(g.tierAuras?new Set():undefined)
  const center=Math.round(a.x)
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    const dx=Math.abs(Math.round(v.x)-center),dy=laneGap(v,a.y)
    if(dx>1||dy>1||!live(g,v))continue
    if(v!==direct&&(black||gold&&!dx&&!dy)){
      const hit={target:v.uid,hits}
      if(black)hit.bossCap=300
      wound(g,v,black?600:a.damage,'p',black?'pierce':'under',a.owner,false,hit)
    }
    if(giant&&v.hp>0){knock(g,v,1,Math.ceil(.36*Hz),true);stun(g,v,Hz)}
  }
}
export function landing(g,a,direct,receipt){
  const s=a.owner
  if(a.cob){
    square(g,a.x,a.y,1.56,v=>{
      if(laneGap(v,a.y)<=1&&wound(g,v,a.damage,'p','ash',credit(a)))torchHit(g,a,v,true)
    })
    emit(g,'splat',a.x,a.y,{key:'cherry'})
    return
  }
  if(!s?.level||a.loki)return
  if(a.key==='apple'&&a.gem&&a.gem!==4&&(!direct||receipt?.recipient)){
    const targets=[]
    square(g,a.x,a.y,2,v=>{
      if(v!==direct&&v.uid!==receipt?.recipient&&appleReach(a,v))targets.push(v)
    })
    for(const v of targets)if(live(g,v))appleStatus(g,v,a)
  }
  if(a.cabbage)cabbageLanding(g,a,direct,receipt)
}
export function onHit(g,a,v,power,damage,splash=false,receipt){
  const s=a.owner
  if(!splash&&(a.variant==='morning'||a.variant==='morningStar')){
    torchHit(g,a,v)
    forkStar(g,a,receipt?.target||v.uid,subshot)
    return
  }
  if(!damage||v.side!=='z')return
  torchHit(g,a,v,splash,receipt?.fireSplash)
  if(a.loki)return
  if(!s?.level&&!s?.ammo)return
  if(s.key==='pepperpult'){pepperMark(g,v,s);return}
  if(s.key==='dandelion'&&s.level>=2){burn(g,v,s,3);return}
  if(splash)return
  if(a.variant==='red'){ignitePoints(g,v,s,1);return}
  if(a.variant==='violet'){stun(g,v,4);return}
  if(a.variant==='blue'){chill(g,v,s,2);return}
  if(a.variant==='lightStar')return
  switch(s.key){
    case 'pea':
      if(a.tempered)knock(g,v,.3)
      if(s.level===4)square(g,a.x,a.y,1.2,q=>{
        if(q!==v&&q.uid!==receipt?.target&&((q.x-a.x)*80)**2+(laneGap(q,a.y)*100)**2<=96**2)
          wound(g,q,Math.round(power*.25),'p','direct',s,false,receipt?.hits?{target:q.uid,hits:receipt.hits}:undefined)
      })
      break
    case 'snow':
      if(a.key!=='snow')break
      coldPea(g,v,s,a.radial==='prism')
      square(g,a.x,a.y,2,q=>{
        if(q===v||q.uid===receipt?.target||laneGap(q,Math.round(a.y))>1||!coldReach(a,q))return
        // Cold extract shares damage and slow. Only direct hits build
        // freeze charge and run deep cold's on-freeze damage.
        const hit={target:q.uid,hits:receipt?.hits}
        if(s.level===4&&!a.radial)hit.mark='skadi'
        if(!wound(g,q,Math.round(power*.5),'p','direct',s,false,hit))return
        const struck=hit.recipient===q.uid?q:byId(g,hit.recipient)
        if(!struck||struck.hp<=0||struck.armor>0&&CARDS[struck.key].screen)return
        slow(g,struck,3*Hz)
        if(s.level>=3)struck.deepCold=true
      })
      break
    case 'gatling':case 'repeat':
      if(a.variant==='frost'){slow(g,v,5*Hz);chill(g,v,s,1)}
      if(a.variant==='shock'){
        if(!receipt?.hadShield&&!vehicle(v))knock(g,v,.2)
        stun(g,v,8)
      }
      if(a.variant==='kaguya'){
        a.galaxySeed=a.pulseSeed??a.source
        schedule(g,a,'glow',3,{born:g.tick,end:g.tick+3*Hz,seed:a.galaxySeed})
      }
      break
    case 'cactus':
      if(a.radial==='quills'){
        if(a.wounds)v.wounds=Math.min(50,(v.wounds||0)+a.wounds)
        return
      }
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
    case 'corn':if(a.key==='kernel')poisonCorn(g,a,v);break
    case 'citron':if(s.level>=2)knock(g,v,.15);break
    case 'seeker':
      if(s.level>=3){
        freeze(g,v,5*Hz);slow(g,v,8*Hz);v.deepCold=true
        v.fragile=Math.min(100,(v.fragile||0)+20)
      }
      break
    case 'electric':if(s.level>=3)stun(g,v,2);break
    case 'magic':if(a.suit)suitHit(g,a,v,receipt);break
    case 'pomegranate':
      if(s.level>=2){
        if(a.seedHeat)burn(g,v,s,2)
        else chill(g,v,s,2)
      }
      break
  }
}
// wound() installs this mark only after redirection, before death hooks run.
export function markHit(a,v){
  const s=a.owner
  if(!s?.level||a.loki||a.radial||v.side!=='z'||v.echo||!troop(v))return
  if(s.key==='snow'&&s.level===4&&a.key==='snow')return 'skadi'
  if(s.key==='cactus'&&s.level>=3)return 'cactusMark'
}

export function thunder(g,a){
  if(a.owner?.level<2||!a.nextCell||a.x<a.nextCell)return
  const x=a.nextCell++,hits=new Set()
  square(g,x,a.y,1.5,v=>{
    const receipt={target:v.uid,hits}
    if(!wound(g,v,80,'p','under',a.owner,false,receipt))return
    const q=receipt.recipient===v.uid?v:byId(g,receipt.recipient)
    if(q)stun(g,q,Hz/2)
  })
  emit(g,'bolt',x,a.y-1,{key:'citron',ax:x,ay:a.y,uid:a.source})
}
export function arcJump(g,a,from,damage,chain){
  if(!(a.owner?.level>=2))return
  let chosen,best=Infinity
  for(const v of g.units){
    if(!live(g,v)||v===from||chain?.visited.has(v.uid)||laneGap(v,from.y)>1||Math.abs(v.x-from.x)>2)continue
    const d=((v.x-from.x)*80)**2+(laneGap(v,from.y)*100)**2
    if(d<best){chosen=v;best=d}
  }
  if(!chosen)return
  const receipt={target:chosen.uid,hits:chain?.hits}
  if(!wound(g,chosen,damage,'p','under',a.owner,false,receipt))return
  chain?.visited.add(chosen.uid)
  chain?.visited.add(receipt.recipient)
  emit(g,'bolt',from.x,from.y,{ax:chosen.x,ay:nearestLane(chosen,from.y),key:'electric',jump:true,uid:a.source})
  const q=receipt.recipient===chosen.uid?chosen:byId(g,receipt.recipient)
  if(q&&a.owner.level>=3)stun(g,q,2)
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
    const seen=new Set(),hits=new Set()
    for(let i=0;i<balls.length;i++)for(let j=i+1;j<balls.length;j++){
      const a=balls[i],b=balls[j]
      if(a.x===b.x&&a.y===b.y)continue
      if(g.tick%6===0)emit(g,'bolt',a.x,a.y,{key:'electric',ax:b.x,ay:b.y})
      for(const v of g.units){
        if(seen.has(v.uid)||!live(g,v)||!matrixContact(a,b,v))continue
        seen.add(v.uid)
        wound(g,v,5,'p','under',a.owner,false,{target:v.uid,hits})
      }
    }
  }
}
