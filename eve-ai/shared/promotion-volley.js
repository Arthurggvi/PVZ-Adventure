// Native launch sequences adapted from the Adventure 1.3 research volley scripts.
// The attack clock only queues releases. Every projectile snapshots its own payload.
import {CARDS, COLS, ROWS, TICK_RATE as Hz} from './cards.js'
import {coversLane,laneGap} from './lanes.js'
import {emit,wound,target} from './field.js'
import {stat} from './promotions.js'
import {stun} from './promotion-status.js'
import {hostile,troop} from './aim.js'
import {roll} from './plant-placement.js'
import {launchCorn} from './promotion-corn.js'

// ComponentAttackBulletThreePea._burst_spacing and _sync_volley_cycle.
// Empty edge lanes transfer their quota to the center muzzle.
export function laserClock(u,period,rate){
  const gaps=u.level*3-1
  const gap=2*Math.min(.20*Hz,period/rate*.84/gaps)
  return {gap,period:Math.max(period,gap*gaps*rate/.84)}
}
export function extraShots(g,u,a,first,arm,rate=1,pulses){
  const level=u.level
  let count=0,gap=2
  switch(u.key){
    case 'three':
      count=level*(u.y===0||u.y===ROWS-1?2:1)-1
      gap=(pulses||laserClock(u,CARDS.three.period,rate)).gap
      break
    case 'boom':count=roll(g,u,2)?2:0;gap=.16*Hz/rate;break
    case 'cactus':if(level===4){count=4;gap=.115*Hz/Math.min(1.75,rate)}break
    case 'dandelion':count=level===4?3:level>=2?1:0;gap=.22*Hz/rate;break
  }
  for(let i=1;i<=count;i++){
    arm(g,u,Math.ceil(first+gap*i),{...a,index:i,round:g.tick})
  }
}

export function chargeBonus(g,u){
  let count=0
  for(const v of g.units){
    if(u===v||v.hp<=0||v.born>g.tick||v.side!==u.side||v.echo)continue
    if(Math.abs(v.x-u.x)<=1&&Math.abs(v.y-u.y)<=1&&['electric','reed','citron'].includes(v.key))count++
  }
  return count
}
export function chargeDuration(g,u,rate=1){
  const bonus=u.level===4?chargeBonus(g,u):0
  return Math.ceil((8*Hz-Math.round(.3*Hz)*bonus)/rate)
}

export function laser(g,u,onlyUnits,index,interval){
  const fold=u.y===0||u.y===ROWS-1
  for(let row=Math.max(0,u.y-1);row<=Math.min(ROWS-1,u.y+1);row++){
    const center=fold&&row===u.y
    if(index>=u.level&&!center)continue
    const damage=CARDS.three.damage*(index>=(center?2:1)?.5:1)
    const contacts=[]
    let stop=COLS
    for(const v of g.units){
      if(!coversLane(v,row)||v.x<u.x-.25||v.hp<=0||v.born>g.tick)continue
      if(v.key==='barrier'||v.iceShell>0)stop=Math.min(stop,v.x)
    }
    for(let i=0,n=g.units.length;i<n;i++){
      const v=g.units[i]
      if(!coversLane(v,row)||v.x<u.x-.25||v.x>stop||!hostile(g,v)||onlyUnits&&v.key==='grave')continue
      if(!wound(g,v,damage,'p','pierce',u))continue
      if(contacts.length<6)contacts.push(v.x)
      if(v.hp<=0)continue
      if(u.level>=2)v.stall=Math.max(v.stall||0,g.tick+Hz)
      if(u.level>=3)v.degrade=Math.max(v.degrade||0,.3)
      if(u.level===4)stun(g,v,6)
    }
    if(!onlyUnits&&stop===COLS&&!g.units.some(v=>v.key==='grave'&&v.y===row&&v.hp>0))target(g,row,damage,u)
    emit(g,'bolt',u.x,u.y,{key:u.key,uid:u.uid,ax:stop,ay:row,level:u.level,volley:index||0,interval,contacts})
  }
}

export function launchLob(g,u,ammo,row,q,damage,focus,lob,ordinal=0){
  const send=(v,d,y=row,delay=0)=>lob(g,'p',ammo,u.x,y,v,Math.round(d),undefined,u.y,focus,u,delay)
  const level=u.level
  if(!level){send(q,damage);return}
  if(ammo==='kernel'||ammo==='butter')return launchCorn(g,u,ammo,row,q,damage,send)
  if(ammo==='melon'){
    const scale=stat(u,'damage')*(level>=3?1.75:1)*(level===4?1.65:1)
    const a=send(q,damage*scale,row,Math.ceil(ordinal*.04*Hz))
    a.volley=ordinal
  }else if(ammo==='cabbage'){
    const a=send(q,damage)
    let flags=0
    for(let i=0;i<level;i++)if(roll(g,u,10)<3)flags|=1<<i
    if(flags&1)a.damage*=2
    a.cabbage=flags
  }else if(ammo==='apple'){
    const gem=1+roll(g,u,4),a=send(q,damage)
    if(gem<=level){a.gem=gem;a.damage=Math.round(damage*(gem===4?5:1.5))}
  }else send(q,damage)
}

// Dandelion promotion rules prefer one target per row before revisiting a row.
export function extraAim(g,u,a,fire){
  const remaining=u.level===4?4:2
  const selected=new Set()
  const rows=[u.y,u.y+1,u.y-1].filter(r=>r>=0&&r<ROWS)
  const start=(u.cursor||0)%rows.length
  for(let pass=0;pass<remaining&&selected.size<remaining;pass++){
    let changed=false
    for(let step=0;step<rows.length;step++){
      const index=(start+step)%rows.length,row=rows[index]
      if(selected.size>=remaining)break
      let best
      for(const v of g.units){
        if(selected.has(v.uid)||!coversLane(v,row)||v.x<u.x-.25||!troop(v)||!hostile(g,v,'jump'))continue
        if(!best||v.x<best.x)best=v
      }
      if(!best)continue
      if(!selected.size)u.cursor=(index+1)%rows.length
      selected.add(best.uid);changed=true
      fire(g,u,0,row,1,null,true,{aim:best.uid})
    }
    if(!changed)break
  }
  if(!selected.size)fire(g,u,0,a.row,1,null,a.focus)
}
export function launchSeeds(g,u,a,fire){
  // Plant058Pamegranate._emit_promoted distributes capacity over the six
  // animated launch marks. A kill during a volley only affects the next one.
  const extra=a.extraSeeds??(4+(u.level===4?(u.seeds||0):0))
  const index=a.index,count=Math.floor((index+1)*extra/6)-Math.floor(index*extra/6)
  for(let i=0;i<=count;i++){
    fire(g,u,index,u.y,1,null,a.focus,{pod:i})
  }
}
