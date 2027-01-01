// Native launch sequences adapted from the Adventure 1.3 research volley scripts.
// The attack clock only queues releases. Every projectile snapshots its own payload.
import {CARDS, COLS, ROWS, TICK_RATE as Hz} from './cards.js'
import {coversLane,laneGap} from './lanes.js'
import {emit,wound,target} from './field.js'
import {stat} from './promotions.js'
import {stun} from './promotion-status.js'
import {hostile,troop} from './aim.js'
import {roll} from './plant-placement.js'

export function extraShots(g,u,a,first,arm){
  const level=u.level
  let count=0,gap=2
  switch(u.key){
    case 'repeat':count=level;gap=3;break
    case 'three':count=level-1;break
    case 'boom':count=roll(g,u,2)?2:0;gap=3;break
    case 'cactus':if(level===4)count=4;break
    case 'dandelion':count=level===4?3:level>=2?1:0;gap=3;break
    case 'magic':
      if(level===4)while(count<24&&roll(g,u,2))count++
      gap=4
      break
  }
  for(let i=1;i<=count;i++){
    arm(g,u,first+gap*i,{...a,index:u.key==='repeat'?i+1:i,round:g.tick})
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

export function laser(g,u,onlyUnits,index){
  const damage=CARDS.three.damage*(index?.5:1)
  for(let row=Math.max(0,u.y-1);row<=Math.min(ROWS-1,u.y+1);row++){
    let stop=COLS
    for(const v of g.units){
      if(!coversLane(v,row)||v.x<u.x-.25||v.hp<=0||v.born>g.tick)continue
      if(v.key==='barrier'||v.iceShell>0)stop=Math.min(stop,v.x)
    }
    for(let i=0,n=g.units.length;i<n;i++){
      const v=g.units[i]
      if(!coversLane(v,row)||v.x<u.x-.25||v.x>stop||!hostile(g,v)||onlyUnits&&v.key==='grave')continue
      if(!wound(g,v,damage,'p','pierce',u)||v.hp<=0)continue
      if(u.level>=2)v.stall=Math.max(v.stall||0,g.tick+Hz)
      if(u.level>=3)v.degrade=Math.max(v.degrade||0,.3)
      if(u.level===4)stun(g,v,6)
    }
    if(!onlyUnits&&stop===COLS&&!g.units.some(v=>v.key==='grave'&&v.y===row&&v.hp>0))target(g,row,damage,u)
    emit(g,'bolt',u.x,u.y,{key:u.key,ax:stop,ay:row})
  }
}

export function launchLob(g,u,ammo,row,q,damage,focus,lob){
  const send=(v,d,y=row)=>lob(g,'p',ammo,u.x,y,v,Math.round(d),undefined,u.y,focus,u)
  const level=u.level
  if(!level){send(q,damage);return}
  if(ammo==='kernel'){
    const targets=level>=2?g.units.filter(v=>troop(v)&&hostile(g,v,'air')):[]
    const count=level===4?7:5
    const base=damage*(level===4?1.35:1.15)
    for(let i=0;i<count;i++){
      const v=targets.length?targets[roll(g,u,targets.length)]:q
      const a=send(v,base*(i?(i>4?.25:.15):1),v?.y??row)
      a.pulseSeed=roll(g,u,4294967296)
      a.arc+=i
      a.nativeArc=a.arc*26/21
    }
    return
  }
  if(ammo==='melon'){
    const scale=stat(u,'damage')*(level>=3?1.75:1)*(level===4?1.65:1)
    send(q,damage*scale)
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
  const rows=[a.row,u.y,u.y-1,u.y+1].filter((r,i,all)=>r>=0&&r<ROWS&&all.indexOf(r)===i)
  for(let pass=0;pass<remaining&&selected.size<remaining;pass++){
    let changed=false
    for(const row of rows){
      if(selected.size>=remaining)break
      let best
      for(const v of g.units){
        if(selected.has(v.uid)||!coversLane(v,row)||v.x<u.x-.25||!troop(v)||!hostile(g,v,'jump'))continue
        if(!best||v.x<best.x)best=v
      }
      if(!best)continue
      selected.add(best.uid);changed=true
      fire(g,u,0,row,1,null,true,{aim:best.uid})
    }
    if(!changed)break
  }
  if(!selected.size)fire(g,u,0,a.row,1,null,a.focus)
}
export function launchSeeds(g,u,a,fire){
  const total=10+(u.level===4?(u.seeds||0):0)
  for(let i=a.index;i<total;i+=6){
    fire(g,u,i%6,u.y,1,null,a.focus,{seed:i})
  }
}
