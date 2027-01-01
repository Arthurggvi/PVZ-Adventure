import { CARDS, COLS, ROWS, TICK_RATE as Hz,vehicle } from './cards.js'
import { alive,around,bodyMax,near,stat,supports } from './promotions.js'
import { emit,freeze,job,slow,wound,zone,attackable,roomLeft } from './field.js'
import { hardTime } from './promotion-control.js'
import { immune,origin } from './promotion-damage.js'
import { settleBean } from './sun-bean.js'
import { push } from './zombie-skills.js'

const valid=v=>v.side==='z'&&v.hp>0&&v.key!=='grave'&&!CARDS[v.key].fixed
export function stun(g,v,ticks){
  if(v.hp<=0||v.key==='loom'||v.key==='grave'||immune(g,v))return false
  const dt=hardTime(g,v,ticks)
  if(!dt)return false
  v.stun=Math.max(v.stun||0,g.tick+dt)
  return true
}
export function knock(g,v,cells,ticks=5,arc=false){
  if(!valid(v)||vehicle(v))return false
  return push(g,v,cells,ticks,arc)
}
export function charm(g,v,source){
  if(!valid(v)||v.echo||v.dropping||v.stone||v.burrow||v.warpUntil>g.tick)return false
  if(CARDS[v.key].heavy&&!(source?.key==='fume'&&['giant','neongiant','atlas'].includes(v.key)&&v.hp<bodyMax(v)*.2))return false
  if(v.beanLeft)settleBean(g,v)
  v.side='p';v.turned=g.tick;v.charge=0;v.reverse=false;v.retreat=false;v.biting=0
  if(source?.key==='hypno'&&source.level===4)v.hypnoBlast=true
  emit(g,'charm',v.x,v.y,{key:v.key,uid:v.uid})
  return true
}
export function attackRate(g,u){
  let rate=stat(u,'attack_rate')
  if(u.coffeeEnd>g.tick)rate+=.5
  if(g.tierGuards&&supports(g).umbrellas.some(v=>v.key==='umbrella'&&v.level>=3&&!v.ladderMute&&alive(g,v)&&near(u,v)))rate+=.3
  if(!u.level)return rate
  switch(u.key){
    case 'cactus':rate+=(u.high?0:.5)+(u.level>=2?.2:0)+(u.level>=3?.2:0);break
    case 'scaredy':
      if(u.level>=2)rate+=.8
      if(u.level>=3){
        const species=new Set()
        around(g,u,q=>{if(q.type==='p'&&CARDS[q.key].mushroom)species.add(q.key)})
        rate+=.5*species.size
      }
      break
    case 'magic':rate+=.15;break
    case 'fume':rate+=.1*Math.min(7,u.fumeStacks||0);break
  }
  return rate
}
export function chill(g,v,source,points,deep=false){
  if(!valid(v))return
  if(deep)v.deepCold=true
  v.icePoints=Math.min(10,(v.icePoints||0)+points)
  if(v.icePoints<10)return
  v.icePoints=0
  const was=v.stun>g.tick
  freeze(g,v,3*Hz);slow(g,v,8*Hz)
  if(!was&&v.stun>g.tick&&source?.key!=='pomegranate')wound(g,v,20,'p','under',source)
}
export function burn(g,v,source,seconds=2,factor=1){
  if(!valid(v)||!(seconds>0))return
  if(!v.burn||v.burn.end<=g.tick)v.burn={next:g.tick+Hz/2,end:0}
  v.burn.end=Math.max(v.burn.end,g.tick+Math.round(Hz*seconds))
  v.burn.factor=factor
  v.burn.owner=origin(source)
}
export function ignitePoints(g,v,source,points){
  if(!valid(v))return
  v.firePoints=(v.firePoints||0)+points
  if(v.firePoints<10)return
  v.firePoints=0
  job(g,'promotion',1,{effect:'fireBlast',x:v.x,y:v.y,owner:origin(source)})
}
export function triggerFire(g,v,source){
  if(v.explosiveFire)ignitePoints(g,v,source,1)
  if(v.ghostFire){
    if(v.burn&&v.burn.end>=g.tick)v.burn.end+=Hz
    else burn(g,v,source,1)
  }
}
export function pepperMark(g,v,source){
  if(!valid(v)||!source.level)return
  burn(g,v,source)
  if(source.level>=2)v.explosiveFire=true
  if(source.level>=3)v.ghostFire=true
  if(source.level>=4)v.seedFire=origin(source)
}
export function resin(g,x,y,source,durationTicks){
  for(let xx=Math.max(0,x-1);xx<=Math.min(COLS-1,x+1);xx++){
    zone(g,'sap',xx,y,durationTicks)
    const a=g.zones.find(q=>q.kind==='sap'&&q.x===xx&&q.y===y)
    a.owner=origin(source)
  }
}
// Only actual leftward world segments can reflect. No 3x3 proximity trigger
// for allied fire. The reflected star keeps a constant physical speed.
export function reflect(g,a){
  if(a.mirrorStar){
    let closest,dist=Infinity
    for(const v of g.units){
      if(!valid(v)||v.x<a.x||!attackable(g,v,'air'))continue
      const d=(80*(v.x-a.x))**2+(100*(v.y-a.y))**2
      if(d<dist){dist=d;closest=v}
    }
    if(closest&&dist>0){
      a.dx=(closest.x-a.x)*a.mirrorStar/Math.sqrt(dist)
      a.dy=(closest.y-a.y)*a.mirrorStar/Math.sqrt(dist)
    }
    return false
  }
  if(!g.tierGuards||a.reflected||!(a.dx<0)||a.arc)return false
  const pea=a.key==='pea'||a.key==='fire'||a.key==='snow',star=a.key==='star'
  if(!pea&&!star&&a.key!=='carbon'&&a.key!=='magic')return false
  let first,t=Infinity
  for(const q of supports(g).umbrellas){
    if(!alive(g,q)||q.stun>g.tick||q.iceShell>0||q.disarmUntil>g.tick||q.ladderMute||q.x>a.x)continue
    const fraction=Math.max(0,(q.x+.30-a.x)/a.dx)
    if(fraction>1||fraction>=t||Math.abs(a.y+(a.dy||0)*fraction-q.y)>.42)continue
    first=q;t=fraction
  }
  if(!first)return false
  const speed=1.5*Math.hypot(a.dx*80,(a.dy||0)*100)
  a.x+=a.dx*t;a.y+=(a.dy||0)*t
  a.dx=speed/80;a.dy=0;a.reflected=true
  if(a.side==='z'){
    wound(g,first,Math.max(1,Math.round(.02*bodyMax(first))),'z','direct',a.owner||a.source)
    a.owner=origin(first);a.side='p';a.source=first.uid
  }else{
    const boosted=first.level===4&&(star||pea)
    a.damage=Math.max(1,Math.round((a.damage||0)*(boosted?.6:.5)))
    if(boosted&&star)a.mirrorStar=speed
    if(boosted&&pea){a.through=[];a.mirrorPea=a.damage}
  }
  emit(g,'block',first.x,first.y,{key:first.key,uid:first.uid,ax:a.x,ay:a.y})
  return true
}
export function deathEffects(g,v,kind){
  if(v.type==='p'){
    if(v.key==='nut'&&v.level)bowling(g,v)
    if(v.key==='hypno'&&v.level>=2&&!v.asleep&&!(v.iceShell>0)){
      const score=q=>64*(q.x-v.x)**2+100*(q.y-v.y)**2
      const targets=g.units.filter(q=>valid(q)&&alive(g,q)).sort((a,b)=>score(a)-score(b))
      let left=4
      for(const q of targets)if(charm(g,q,v)&&!--left)break
    }
    return
  }
  if(v.side!=='z'||v.prism)return
  if(v.ghostFire||v.seedFire)spreadFire(g,v,true)
  if(v.flameTrail&&(kind==='burn'||kind==='fire'))around(g,v,q=>burn(g,q,v.flameTrail))
  if(v.cactusMark)job(g,'promotion',1,{effect:'quills',x:v.x,y:v.y,owner:v.cactusMark,wounds:v.wounds||0})
  if(v.skadi&&!v.skadi.echo&&kind!=='burn'&&kind!=='fire'&&kind!=='mower'&&roomLeft(g)>0){
    // A statue is a hit proxy. It never enters as a new troop, moves, or pays a bounty.
    const u={uid:++g.uid,key:v.key,x:v.x,y:v.y,hp:1,type:'z',side:'z',born:g.tick+1,
      prism:v.skadi,reverse:true,hold:g.tick+9000,stun:g.tick+9000,frozenUntil:g.tick+9000,echo:true,action:'idle',at:g.tick,end:g.tick+9000}
    g.units.push(u)
    emit(g,'frost',u.x,u.y,{uid:u.uid,key:u.key})
  }
}
export function spreadFire(g,v,death){
  if(!death&&v.flareAt>g.tick)return
  v.flareAt=g.tick+4
  const fraction=death?1:.25
  const sec=Math.max(0,((v.burn?.end||0)-g.tick)/Hz)*fraction
  const source=v.seedFire||v.burn?.owner
  if(!source)return
  around(g,v,q=>{
    if(q===v||!valid(q)||q.flareAt>g.tick)return
    if(v.ghostFire&&death)q.ghostFire=true
    if(!v.seedFire)return
    if(!death&&(q.y!==v.y||Math.abs(v.x-q.x)>1))return
    q.flareAt=g.tick+4
    if(sec)burn(g,q,source,sec)
    if(v.firePoints)ignitePoints(g,q,source,v.firePoints*fraction)
  })
  if(death&&v.seedFire)job(g,'promotion',1,{effect:'fireBlast',owner:v.seedFire,x:v.x,y:v.y})
}
export function bowling(g,v){
  job(g,'promotion',1,{effect:'bowling',x:v.x,y:v.y,owner:origin(v),dy:0,hit:[]})
}
export function statusJob(g,a){
  const {effect,owner,x,y}=a
  if(effect==='fireBlast'){
    around(g,a,v=>{if(valid(v))wound(g,v,180,'p','blast',owner)})
    emit(g,'blast',x,y,{key:owner.key})
    return true
  }
  if(effect==='bowling'){
    const step=188/(80*Hz)
    let dy=a.dy
    for(const v of g.units){
      if(!valid(v)||!attackable(g,v)||Math.abs(y-v.y)>.49||Math.abs(x-v.x)>.42||a.hit.includes(v.uid))continue
      // ZombieDamageRouter._special_amount: front plate takes 400 on the
      // first contact and 1,800 on a side bounce. Hits never spill into body.
      const damage=v.armor>0?CARDS[v.key].screen?(a.hit.length?1800:400):800:1800
      a.hit.push(v.uid)
      wound(g,v,damage,'p','bowling',owner)
      dy=y<=.4?1:y>=ROWS-1.4?-1:dy?-dy:(g.seed^v.uid)&1?1:-1
      emit(g,'smash',x,y,{key:'nut'})
    }
    const yy=y+dy*step*.8
    if(yy<0||yy>=ROWS-1)dy=-dy
    if(x<COLS)job(g,'promotion',1,{effect,x:x+step,y:y+dy*step*.8,owner,dy,hit:a.hit})
    return true
  }
  if(effect==='quills'||effect==='prism'){
    // Resolve radial trajectories in concentric sweeps. One animation per wave,
    // a bounded amount of snapshot data regardless of the number of targets.
    const inner=a.radius||0,outer=inner+60
    const ice=effect==='prism'
    for(let i=0,n=g.units.length;i<n;i++){
      const q=g.units[i]
      if(!valid(q)||!attackable(g,q,'all'))continue
      const dx=(q.x-x)*80,dy=(q.y-y)*100,d=Math.hypot(dx,dy)
      if(d<inner||d>=outer)continue
      const angle=Math.atan2(dy,dx)/(Math.PI/8)
      if(d*Math.abs(Math.sin((angle-Math.round(angle))*(Math.PI/8)))>25)continue
      if(ice)chill(g,q,owner,5)
      else q.wounds=Math.min(50,(q.wounds||0)+a.wounds)
      wound(g,q,ice?20:30,'p',ice?'pierce':'direct',owner)
    }
    if(!inner)emit(g,ice?'frost':'shot',x,y,{key:owner.key,uid:owner.uid})
    if(outer<850)job(g,'promotion',2,{effect,x,y,owner,wounds:a.wounds,radius:outer})
    return true
  }
  return false
}
export function tickStatus(g,u){
  const t=g.tick,b=u.burn
  if(u.deepCold&&!(u.slow>t||u.stun>t||u.icePoints>0))delete u.deepCold
  if(b){
    if(b.end<t)delete u.burn
    else if(b.next<=t){
      b.next+=Hz/2
      triggerFire(g,u,b.owner)
      const tick=Math.round(Math.min(40,Math.round(bodyMax(u)*.02))*b.factor)
      if(tick>0)wound(g,u,tick,'p','burn',b.owner)
    }
  }
  if(u.hp<=0)return
  if(u.garlicPoison&&t>=u.garlicNext){
    u.garlicNext+=Hz
    wound(g,u,Math.max(1,Math.round(.02*bodyMax(u)*u.garlicPoison)),'p','bypass',u.garlicSource)
  }
  if(u.cornPoison){
    u.cornNext??=t+Hz
    if(t>=u.cornNext){
      u.cornNext+=Hz
      wound(g,u,Math.max(1,Math.round(.0005*bodyMax(u)*Math.min(5,u.cornPoison))),'p','bypass',u.cornSource)
    }
  }
  if(!u.hp||u.air||u.burrow||vehicle(u))return
  if(u.resin&&u.resin.end<=t)delete u.resin
  if(u.resin||g.zones.length){
    const x=Math.round(u.x)
    const a=g.zones.find(a=>a.kind==='sap'&&a.owner&&a.x===x&&a.y===u.y&&a.end>t)
    if(a){
      if(!u.resin||u.resin.x!==x||u.resin.end!==a.end)u.resin={level:a.owner.level,x,end:a.end}
      if(!a.trail&&a.owner.level>=3){
        u.resin.trail=2
        u.resin.owner=a.owner
      }
    }else if(u.resin?.trail&&u.resin.x!==x&&x>=0&&x<COLS){
      const b=u.resin
      b.x=x;b.trail--
      zone(g,'sap',x,u.y,Math.max(1,b.end-t))
      const tile=g.zones.find(q=>q.kind==='sap'&&q.x===x&&q.y===u.y)
      tile.trail=true;tile.owner=b.owner
    }else if(!a&&u.resin&&u.resin.x!==x)delete u.resin
  }
}
