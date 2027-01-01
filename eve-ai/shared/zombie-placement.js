import { front } from './tarot.js'
import { scales } from './promotion-book.js'
import { prepareHaze } from './haze.js'
import { banners, banner } from './waves.js'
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
export function zombieSpotError(g,id,x,y){
  const FRONT=front(g,'z',y,id)
  if(banners(id)&&roomLeft(g)<10)return '场上已满'
  // A grave is a grid object. Ground troops may share a square with one.
  // Left-side selections mark a fireworks destination. The carrier still enters on our side.
  if(id==='parcel'&&x<FRONT)return null
  if(id==='grave'){
    if(g.zones.some(a=>a.kind==='crater'&&a.x===x&&a.y===y&&a.end>g.tick))return '坑洞还未恢复'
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
export function prepareZombie(g,u){
  const k=u.key,t=u.born,d=CARDS[k]
  if(d.haze)prepareHaze(g,u)
  if(d.air){u.air=true;u.altitude=k==='balloon'?0:50}
  if(d.hover)u.hover=true
  switch(k){
    case 'balloon':case 'neonballoon':break
    case 'bungee':case 'flyer':
      u.dropping=1;u.visibleAt=t+26;u.cd=t+36+(k==='bungee'?40:19)
      u.action='drop';u.at=t;u.end=t+36
      break
    case 'digger':u.burrow=true;break
    case 'rocket':
      u.helmet=roll(g,3)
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
      u.misfire=1+roll(g,7);u.shots=0
      // punch.gd::ready_norm，场内召唤随地站定，场外先推车 1.34 秒。
      u.entryFrom=u.x;u.fireAt=t+CANNON_FIRST_LOAD+(u.x>COLS-1?Math.round(1.34*Hz):0)
      u.embedded=true;break
    case 'restorer':case 'standingclock':u.ring=t+2*Hz;break
    case 'regulator':case 'mainspring':case 'pocketwatch':u.ring=t+5*Hz;break
  }
}

export function initZombie(g,u,x,y,cmd={}){
  if(u.echo)return
  const d=CARDS[u.key]
  if(!d.edge&&!d.enemy&&!d.economy&&!u.action&&u.born>g.tick){
    u.at=Math.max(g.tick,u.born-10);u.end=u.born;u.action='rise'
  }
  if(CARDS[u.key].enemy){
    u.eat=plantAt(g,x,y)?.uid
    if(u.key==='flyer'&&tossSpot(g,cmd.tx,cmd.ty)){
      u.tx=cmd.tx;u.ty=cmd.ty
    }
    emit(g,'mark',x,y,{key:u.key})
  }
  if(u.key==='parcel'&&x<FRONT)u.center=x
  if(u.key==='caveman'){
    // The three frozen imps follow a common carrier until shoved or freed.
    for(let i=0;i<3;i++){
      const imp=summoned(g,'frostimp',u.x-.75-i,y,Math.max(0,u.born-Math.max(g.start,g.tick)))
      if(!imp)break
      const scale=scales[u.level||0]
      imp.bodyMax=Math.round(CARDS.frostimp.carriedBody*scale.hp*(imp.bodyMax||CARDS.frostimp.body)/CARDS.frostimp.body)
      imp.armor=Math.round(600*scale.armor)
      imp.hp=imp.maxHp=imp.bodyMax+imp.armor;imp.stone=u.uid
      if(u.level){
        imp.level=u.level
        imp.deathHP=Math.round((imp.deathHP||CARDS.frostimp.deathHP)*scale.hp)
      }
      if(imp.baseBody!==undefined){
        imp.baseBody=Math.round(CARDS.frostimp.carriedBody*scale.hp)
        imp.baseDeath=Math.round(CARDS.frostimp.deathHP*scale.hp)
      }
      if(!i)u.push=imp.uid
    }
  }
  // 持续校射属于直接出牌。旗队、镜像和怀表召回沿用各自的军令。
  if(u.key==='hazeRadio')u.haze.battery=true
  if(banners(u.key))banner(g,u,x,y,roll)
  if(u.key==='loom'){
    u.hold=u.visibleAt=u.climbing=g.tick+80
    pose(g,u,'enter',80)
  }
}
