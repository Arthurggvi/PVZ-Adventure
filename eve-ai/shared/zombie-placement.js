import { front } from './tarot.js'
import { initIce } from './path-assault-ice.js'
import { prepareHaze } from './haze.js'
import { banners, banner, bannerSlots } from './waves.js'
import { CARDS, COLS, FRONT, ROWS, TICK_RATE as Hz } from './cards.js'
import { emit, pose, plantAt, summoned, roomLeft } from './field.js'

export const CANNON_FIRST_LOAD=8*Hz

// Only action resolution may draw from the match PRNG. Hover / preview calls stay pure.
export function roll(g,n){
  let x=g.rng||g.seed||1
  x^=x<<13;x^=x>>>17;x^=x<<5
  g.rng=x>>>0
  return Math.floor(g.rng*n/4294967296)
}
// 1.3 plant_toss.gd::vacancy。落点预览、付费和合手三处共用，不能在预览中抽随机数。
export function tossSpot(g,x,y){
  return Number.isInteger(x)&&Number.isInteger(y)&&x>=0&&x<FRONT&&y>=0&&y<ROWS&&
    !plantAt(g,x,y)&&!g.zones.some(a=>a.x===x&&a.y===y&&a.end>g.tick&&(a.kind==='ice'||a.kind==='crater'))
}
function flyerPartner(g,x,y){
  let nearest,gap=Infinity
  for(const v of g.units){
    if(v.type!=='p'||v.side!=='p'||v.spread||v.hp<=0||v.y!==y||v.x===x||v.travel>g.tick||
      v.born>g.tick||CARDS[v.key].quick&&!v.asleep&&v.key!=='gravebuster')continue
    const dx=Math.abs(v.x-x)
    if(dx>=gap||g.units.some(q=>q.dropping&&q.hp>0&&q.x===v.x&&q.y===y))continue
    nearest=v;gap=dx
  }
  return nearest
}
export function zombieSpotError(g,id,x,y){
  const FRONT=front(g,'z',y,id)
  if(banners(id)&&roomLeft(g)<bannerSlots(g,id))return '场上已满'
  const level=g.z.levels?.[id]||0
  if(level){
    let slots=1
    if(id==='caveman')slots=4
    if(id==='neondancer')slots=level>=3?9:5
    if(id==='neongiant')slots=level===4?4:level>=2?3:2
    if(id==='atlas'||id==='statue'&&level>=2||level===4&&
      (id==='rocketimp'||id==='frostimp'||id==='flyer'&&flyerPartner(g,x,y)))slots=2
    if(slots>1&&roomLeft(g)<slots)return '场上已满'
    if(id==='statue')return x===0?'第一列不可部署':null
  }
  // A grave is a grid object. Ground troops may share a square with one.
  // Left-side selections mark a fireworks destination. The carrier still enters on our side.
  if(id==='parcel'&&x<FRONT)return null
  if(id==='grave'){
    if(g.zones.some(a=>a.kind==='crater'&&a.x===x&&a.y===y&&a.end>g.tick&&
      (a.torch!==a.end||a.graveUntil>g.tick)))return '坑洞还未恢复'
    if(plantAt(g,x,y)?.ladder)return '这里已有扶梯'
  }
  if(CARDS[id]?.enemy){
    const v=plantAt(g,x,y)
    if(!v||v.travel>g.tick||CARDS[v.key].quick&&!v.asleep&&v.key!=='gravebuster')return '请选择植物'
    if(g.units.some(u=>u.dropping&&u.hp>0&&u.x===x&&u.y===y))return '正在空降'
    if(g.units.length>116)return '场上已满'
    return null
  }
  return ''
}

// Also used for summons and clones. Delayed entrants' timers start when they arrive.
export function prepareZombie(g,u,level=0){
  const k=u.key,t=u.born,d=CARDS[k]
  if(d.haze)prepareHaze(g,u)
  if(d.air){u.air=true;u.altitude=k==='balloon'?0:50}
  if(d.hover)u.hover=true
  switch(k){
    case 'balloon':case 'neonballoon':break
    case 'bungee':case 'flyer':
      u.dropping=1;u.visibleAt=t+26;u.cd=t+36+(k==='bungee'?40:19)
      u.action='drop';u.at=t;u.end=t+36
      if(k==='flyer'&&level>=2){u.visibleAt=t+12;u.cd=t+25;u.end=t+16}
      break
    case 'digger':u.burrow=true;break
    case 'rocket':
      u.helmet=level?2:roll(g,3)
      if(u.helmet){u.armor=u.helmet===2?1100:370;u.hp+=u.armor}
      break
    case 'explorer':case 'allstar':u.charge=1;break
    case 'icecar':u.steel=true;break
    case 'catapult':u.steel=true;u.ammo=20;break
    case 'dancer':case 'neondancer':
      // Two moonwalk clips then the .75-second release marker, at 1.3x.
      u.call=t+79;u.entrance=true;u.action='moonwalk';u.at=t;u.end=t+67
      break
    case 'hunter':u.volley=t;break
    case 'fungus':u.cd=t+60;break
    case 'yeti':u.runAt=t+Math.round(1.65/.7*Hz);break
    case 'paparazzo':u.focus=t+5*Hz;break
    case 'punch':
      u.misfire=level>=2?0:Math.max(level?4:1,1+roll(g,7));u.shots=0
      // punch.gd::ready_norm，场内召唤随地站定，场外先推车 1.34 秒。
      u.entryFrom=u.x;u.fireAt=t+(level?30:CANNON_FIRST_LOAD)+(u.x>COLS-1?Math.round(1.34*Hz):0)
      u.embedded=true;break
    case 'restorer':case 'standingclock':u.ring=t+2*Hz;break
    case 'regulator':case 'mainspring':case 'pocketwatch':u.ring=t+5*Hz;break
  }
}

function rise(g,u){
  const d=CARDS[u.key]
  if(!d.edge&&!d.enemy&&!d.economy&&!u.action&&u.born>g.tick){
    u.at=Math.max(g.tick,u.born-10);u.end=u.born;u.action='rise'
  }
}
export function initZombie(g,u,x,y,cmd={}){
  if(u.echo)return
  rise(g,u)
  if(CARDS[u.key].enemy){
    u.eat=plantAt(g,x,y)?.uid
    if(u.key==='flyer'&&tossSpot(g,cmd.tx,cmd.ty)){
      u.tx=cmd.tx;u.ty=cmd.ty
    }
    emit(g,'mark',x,y,{key:u.key})
    if(u.key==='flyer'&&u.level===4){
      const other=flyerPartner(g,x,y)
      const mate=other&&summoned(g,'flyer',other.x,y,0,u.level)
      if(mate){mate.eat=other.uid;emit(g,'mark',other.x,y,{key:u.key})}
    }
  }
  if(u.key==='parcel'){
    if(u.level&&Number.isInteger(cmd.tx)&&cmd.tx>=0&&cmd.tx<=u.x)u.center=cmd.tx
    else if(x<(u.level?front(g,'z',y,u.key):FRONT))u.center=x
  }
  if(u.key==='caveman')initIce(g,u)
  // 附加单位继承同阶和真实入场，但不再调用 initZombie，不消耗新一张卡。
  if(u.level===4&&(u.key==='frostimp'||u.key==='rocketimp')||u.key==='statue'&&u.level>=2){
    const gap=u.key==='statue'?0:u.key==='frostimp'?Hz:12
    const sx=u.x+(u.key==='statue'?.27:0)
    const mate=summoned(g,u.key,sx,y,gap+Math.max(0,u.born-Math.max(g.tick,g.start)),u.level)
    if(mate)rise(g,mate)
  }
  // 持续校射属于直接出牌。旗队、镜像和怀表召回沿用各自的军令。
  if(u.key==='hazeRadio')u.haze.battery=true
  if(banners(u.key))banner(g,u,x,y,roll)
  if(u.key==='loom'){
    u.hold=u.visibleAt=u.climbing=g.tick+80
    pose(g,u,'enter',80)
  }
}
