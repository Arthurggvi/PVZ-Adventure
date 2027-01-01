// 阴霾普通阶段，按 1.3 的原生个体执行，不套用夜战、波次强化或饰品。
// 卡牌表单独加载，使卡池注册与运行时的导入关系无环。
export {registerHaze} from './haze-cards.js'
export {hazeJob,hazeDeath} from './haze-impact.js'
import {descent} from './airdrop.js'
import {BASE} from './haze-cards.js'
import {CARDS, COLS, FRONT, ROWS, TICK_RATE as Hz} from './cards.js'
import {cap, defeat, emit, pose, wound} from './field.js'
import {maxHp} from './promotions.js'
import {hazeRank} from './path-haze.js'
import {charge,reinforce} from './path-haze-orders.js'
import {plotSalvo} from './path-haze-radio.js'
import {LINE,RIFLE,MG,PACK,OFFICER,RADIO,ARMOR,FLAME,active,locked,sweeping,frames,micros,
  smooth,cue,command,release,cover,contact,front,target,line,hit,burn} from './haze-stance.js'
import {explode,queue,stepSites} from './haze-impact.js'

export function prepareHaze(g,u){
  const d=CARDS[u.key]
  if(!d.haze||u.haze)return
  const war=g.haze??={issued:0,whistle:g.start-10*Hz,salvo:g.start-20*Hz,flare:g.start-80*Hz}
  const role=d.job,style=++war.issued*618%1000/1000
  const h=u.haze={job:role,style,mode:'walk',volleys:0,
    wait:frames(.95+1.53*style+(role===MG||role===RADIO?1.68:0))}
  // 车头另由模型向右偏 59px，碰撞基准仍为宿主。直接出兵时沿用阴霾的纵深差。
  const edge=u.x===COLS-.06
  if(role===ARMOR){
    if(edge)u.x+=43/80
    h.wait=frames(2.3);h.volley=frames(3.34);h.contact=0;h.burst=0
    cover(g,u,frames(3.54))
  }else if(role===FLAME){
    if(edge)u.x-=(113+55*style)/80
    h.wait=frames(.86+style)
  }
}

// 旗手由主战场支付并组织。只接入普通阶段第 4、13、16 波，没有独立抽卡随机源。
export function hazeMission(g,u,event,rank=0){
  const h=u.haze
  if(!h)return
  const first=rank===0
  if(event==='LIGHT'){
    if(first){
      g.haze.flare=g.tick+frames(1.121)
      cue(g,u,'light')
    }
    if(h.job===RIFLE||h.job===MG){
      h.light=true
      u.x-=(37+h.style*67)/80
      h.wait=frames(1.06+h.style*.672)
    }
  }else if(event==='DROP'){
    if(first)cue(g,u,'drop')
    if(rank<2){
      u.x=cap(line(g,u.y)-1-rank%2,3,7)+22/80
      u.air=true;u.dropping=1;u.altitude=337
      command(g,u,'drop',frames(4.26+(rank ? .43 : 0)))
    }
  }else if(event==='BARRAGE'){
    if(first){
      g.haze.salvo=g.tick+7*Hz
      cue(g,u,'battery')
    }
    if(h.job===RADIO){
      // 11 列缩为 9 列：通讯兵的集结前移收回一列，校射起点至多在
      // 僵尸部署区第一列。否则右边种植时，首发必定压住己方两名通讯兵。
      u.x-=Math.max(0,71+35*h.style-80)/80
      h.corrections=3
      h.markX=cap(line(g,u.y)+2,5,FRONT);h.markY=u.y
      const level=hazeRank(u)
      if(level){
        h.preset={x:h.markX,y:h.markY}
        h.battery=true;h.corrections=0
      }
      if(level>=2)preparePair(g,u)
      else command(g,u,'call',frames(3.72+1.12*rank))
    }
  }
}

// 冻结/黄油/星裁会打断架枪、吹哨、无线电校射和喷火。移动减速不直接拖慢
// 战役时钟；单纯卧倒、空降、冲锋遇到硬控则暂停。逆时草不能留下幽灵火线。
function interrupt(g,u){
  const h=u.haze
  if(sweeping(u))return
  if(h.mode==='aim'||h.mode==='burst'||h.mode==='call'||h.mode==='burn')
    release(g,u,h.battery?0:4)
}
function enterRank(g,u){
  const h=u.haze,level=hazeRank(u)
  if(!level||h.entered)return
  h.entered=true
  if(h.job===FLAME&&level>=2)h.jetRows=1
  if(h.job===RADIO)h.battery=true
  if(!u.line&&level>=2&&(h.job===RADIO||h.job===RIFLE))h.wait=0
}
export function hazeTick(g){
  if(!g.haze)return
  for(const v of g.units){
    const h=v.haze
    if(!h||v.hp<=0)continue
    if(v.warpUntil>g.tick){
      if(h.mode!=='walk')release(g,v,4)
      continue
    }
    if(v.born>g.tick)continue
    if(v.side!=='z'){
      if(h.mode!=='walk')release(g,v,5)
      continue
    }
    if(v.level){
      enterRank(g,v)
      if(h.job===OFFICER)reinforce(g,v)
      // The normal unit turn is skipped during stun, movement and disarm.
      // Keep one clock for the whole promoted burst, including those frames.
      if(sweeping(v)&&h.at<g.tick){
        h.firedAt=g.tick
        h.left--
        burst(g,v,false)
        continue
      }
    }
    if(h.mode!=='walk'&&locked(g,v)){
      interrupt(g,v)
      if(h.mode!=='walk')v.end=g.tick+h.left
    }
  }
  stepSites(g)
}
function descend(g,u){
  const h=u.haze
  if(h.left<=0){
    u.air=false;u.altitude=0;delete u.dropping
    cover(g,u,frames(.637))
    cue(g,u,'land')
    return
  }
  const point=descent(u.y,h.left,h.duration,h.style)
  // 1.3 直到开伞着陆才恢复地面命中层，低于 25px 的视觉高度不能提前改判。
  u.altitude=Math.max(25,Math.round(-point.oy))
}

// orders._shoot。击发当帧选取最前面的目标，曳光只负责表现。
function fire(g,u,aim,n,gun=0){
  const victim=aim&&aim.hp>0?aim:null
  hit(g,victim,n,u)
  emit(g,'hTrace',victim?victim.x:-1,u.y,{ax:u.x,ay:u.y,uid:u.uid,key:u.key,aim:victim?.uid||0,gun})
}
function aim(g,u){
  const h=u.haze,age=(g.tick-g.haze.flare)/Hz,level=hazeRank(u)
  if(h.job===MG){
    h.volleys++
    const white=smooth(0,.275,age)*(1-smooth(8.6,11.7,age))
    const seconds=level?(level>=3?16:8):h.light&&h.volleys===1?4.62:white>.2?3.28:2.26
    command(g,u,'burst',frames(seconds))
  }else{
    const v=target(g,u)
    if(level&&!v){release(g,u,0);return}
    h.volleys++
    const base=age>=0&&age<10?86:62
    const damage=level>=4?800:level===3?300:level===2||level===1&&h.volleys===1?180:base
    fire(g,u,v,damage)
    // 23 frames of aiming are part of the 109 / 40 frame firing interval.
    release(g,u,level>=3?17/Hz:!level&&h.light ? .658 : 4.3)
    pose(g,u,'shoot',frames(.456))
  }
}
function burst(g,u,touch){
  const h=u.haze,level=hazeRank(u)
  if(level===4){
    if(!target(g,u)){release(g,u,0);return true}
    if(!h.left){
      // Continue the current clip and accumulator without a reload frame.
      h.left=16*Hz;h.duration+=h.left;u.end=g.tick+h.left
    }
  }
  if(!h.left||!level&&touch){release(g,u,6.05);return !touch}
  // Retain the fractional interval, consuming misses without banking shots.
  h.burst-=micros()
  if(h.burst<=0){
    const v=target(g,u)
    if(v||!level)fire(g,u,v,13)
    h.burst+=level>=2?51000:level?76500:153000
  }
  return true
}
// 单卡的火力请求与旗帜任务独立。沿用普通电台的引导和连续校射的报点、爆炸、误伤。
const batteryFront=(g,u)=>front(g,u.y,hazeRank(u)?FRONT:FRONT-1,2)
function preparePair(g,u){
  command(g,u,'call',frames(3.9))
  cue(g,u,'radio')
}
function firePromotedBattery(g,u){
  const h=u.haze
  if(!h.targets?.length){
    const p=h.preset||batteryFront(g,u)
    if(!p)return release(g,u,0)
    h.targets=plotSalvo(g,u,p)
    delete h.preset
  }
  const aim=h.targets.shift()
  if(!aim)return release(g,u,0)
  queue(g,u,aim.x,aim.y,true)
  h.corrections=h.targets.length
  if(h.corrections)command(g,u,'call',frames(1.593))
  else{
    delete h.targets
    if(batteryFront(g,u))preparePair(g,u)
    else release(g,u,0)
  }
}
function fireBattery(g,u){
  const h=u.haze
  if(hazeRank(u))return firePromotedBattery(g,u)
  if(h.corrections){
    // 第二发在首发时已经标定，移走目标、补种或跳棋不会带走准星。
    queue(g,u,h.markX,h.markY,true)
    h.corrections=0
    if(batteryFront(g,u))preparePair(g,u)
    else release(g,u,0)
    return
  }
  const p=batteryFront(g,u)
  if(!p)return release(g,u,0)
  h.markX=front(g,u.y,p.x-1,2)?.x??p.x
  h.markY=u.y
  h.corrections=1
  queue(g,u,p.x,u.y,true)
  command(g,u,'call',frames(1.593))
}
function call(g,u){
  const h=u.haze,war=g.haze,t=g.tick
  if(h.corrections>0){
    // 连续校射记住呼叫时的行列，不逐发追踪补种或位移后的新目标。
    war.salvo=t
    queue(g,u,h.markX,h.markY,true)
    if(--h.corrections>0){
      h.markX--
      command(g,u,'call',frames(1.593))
    }else release(g,u,12.46)
    return
  }
  release(g,u,9)
  if(h.job===OFFICER){
    h.volleys++
    charge(g,u)
  }else if(t-war.salvo>10*Hz){
    const p=front(g,u.y,COLS-1,3)
    queue(g,u,p?.x??cap(Math.round(u.x)-3,3,COLS-1),u.y)
    war.salvo=t
  }
}
function sprint(g,u,rate){
  const h=u.haze,level=hazeRank(u),v=target(g,u),bite=contact(g,u)
  // Passing the obstacle just hit must not expend the second charge on
  // the same shield or the same surviving plant.
  const touched=v&&v.uid!==h.lastPack&&(v===bite||(u.x-v.x)*80<57)
  if(h.armed&&(touched||!h.explosions&&(!h.left||u.x*80< -53))){
    const x=cap(Math.round(touched?v.x:u.x),0,COLS-1)
    h.armed=false
    if(!level){
      defeat(g,u,null,'blast')
      explode(g,x,u.y,'pack',u)
      return true
    }
    h.explosions=(h.explosions||0)+1
    h.lastPack=touched?v.uid:0
    if(h.explosions===1)u.hp=Math.ceil(maxHp(u)/2)
    explode(g,x,u.y,'pack',u)
    if(u.hp>0)command(g,u,'rush',frames(5.25))
    return true
  }
  if(touched&&!h.spent){
    h.spent=true
    hit(g,v,158,u)
    wound(g,u,117,null,'direct')
    if(u.hp>0)cover(g,u,frames(1.14))
    return true
  }
  if(!h.left){cover(g,u,frames(.92));return true}
  if(bite&&bite.uid!==h.lastPack)return false
  u.biting=0
  u.x-=BASE*(h.job===PACK?3.6:3.12)*rate/Hz
  return true
}

// operations._drive。装甲车不啃咬。压住坚果时仍可开枪；履带只会卷入
// 处于冲锋后卧倒或伤残匍匐的本队步兵。射击与近身碾压各有自己的时钟。
function drive(g,u,rate){
  const h=u.haze,level=hazeRank(u),v=target(g,u),press=v&&(u.x-v.x)*80<73
  const foot=u.x+59/80
  if(h.contact>0)h.contact--
  if(press&&(level?!(h.tracks?.[v.uid]>g.tick):!h.contact)){
    h.contact=frames(.861)
    if(level){
      const tracks=h.tracks??={}
      for(const id in tracks)if(tracks[id]<=g.tick)delete tracks[id]
      tracks[v.uid]=g.tick+h.contact
    }
    wound(g,v,2800,'z','crush',u)
    emit(g,'hCrush',v.x,v.y,{uid:u.uid,key:u.key})
  }
  for(const w of g.units){
    if(!active(g,w)||w.side!=='z'||w.y!==u.y||w.haze.job===ARMOR)continue
    if(!w.haze.injured&&w.haze.mode!=='down')continue
    const gap=(foot-w.x)*80
    if(gap>=-14&&gap<=93)defeat(g,w,null,'hazeRoll')
  }
  if(!h.wait){
    if(--h.volley<=0){
      h.volley=frames(3.18+.65*h.style)+1
      h.wait=frames(1.77)
      cue(g,u,'bolt')
    }else{
      h.burst-=micros()
      if(h.burst<=0){
        h.burst+=97000+Math.round(52000*h.style)
        if(level>=2){
          h.volleys++
          fire(g,u,target(g,u),14,0)
          if(u.hp>0)fire(g,u,target(g,u),14,1)
        }else fire(g,u,v,14,h.volleys++%2)
      }
    }
  }
  u.x-=(press&&!level?BASE*.16:CARDS[u.key].speed)*rate/Hz
}
function projector(g,u,rate){
  const h=u.haze,level=hazeRank(u),wide=level>=2,full=level>=3
  const top=wide?Math.max(0,u.y-1):u.y,bottom=wide?Math.min(ROWS-1,u.y+1):u.y
  let gap=Infinity
  for(let row=top;row<=bottom;row++){
    const aim=front(g,row,u.x+15/80)
    if(aim)gap=Math.min(gap,(u.x-aim.x)*80)
  }
  const found=full?gap<=400:gap<318
  if(h.mode==='walk'){
    if(!found||h.wait>0)return false
    command(g,u,'burn',frames(3.38))
    h.burst=541000
    cue(g,u,'ignite')
    return true
  }
  if(!h.left){
    if(level<4||!found){release(g,u,level===4?0:1.89);return true}
    // Extend in place. Keep the muzzle, damage pulse and movement clocks.
    h.left=frames(3.38);h.duration+=h.left;u.end=g.tick+h.left
  }
  h.reach=(full?356:264)*smooth(.489,1.063,(h.duration-h.left)/Hz)
  h.burst-=micros()
  if(h.burst<=0&&h.reach>0){
    h.burst+=242000
    const right=Math.min(COLS-1,Math.floor(u.x+.4/80))
    const left=Math.max(0,Math.ceil(u.x-(h.reach+44)/80))
    for(let row=top;row<=bottom;row++)for(let x=right;x>=left&&u.hp>0;x--){
      const v=front(g,row,x,x)
      if(v)burn(g,v,full?92:Math.round(92-63*smooth(67,294,(u.x-x)*80)),u)
    }
  }
  u.x-=BASE*(gap<63 ? .1 : 1.124)*rate/Hz
  return true
}

function walk(g,u){
  const h=u.haze
  const level=hazeRank(u),gun=h.job===MG||h.job===RIFLE
  if(h.job===LINE||h.job===OFFICER&&h.volleys||h.job===PACK&&h.explosions)return false
  if(h.wait)return !!(level&&gun&&h.volleys&&(level===4||h.volleys<3)&&target(g,u)&&contact(g,u))
  if(h.battery){
    if(!batteryFront(g,u))return false
    u.biting=0;u.bite=0
    preparePair(g,u)
    return true
  }
  // 爆破手贴到工事后也能点火。不要让通用啃咬把冲锋入口永久挡住。
  if(gun&&level!==4&&h.volleys>=3||h.job!==PACK&&!(gun&&level)&&contact(g,u))return false
  if(h.job===PACK){
    command(g,u,'rush',frames(5.25))
    cue(g,u,'charge')
  }else if(h.job===OFFICER&&g.tick-g.haze.whistle>13*Hz){
    command(g,u,'call',frames(2))
  }else if(h.job===RADIO&&g.tick-g.haze.salvo>10*Hz){
    preparePair(g,u)
  }else if(gun&&target(g,u)){
    command(g,u,'aim',frames(h.job===MG?1.57:!u.line&&level>=2&&!h.volleys ? .5 : 1.12))
    cue(g,u,'bolt')
  }else return false
  u.biting=0
  return true
}
// 返回 false 时仍然由常规僵尸逻辑寻敌、啃咬、换行与走路。被策反时丢弃
// 原方的所有主动指令。伤残者不能再举枪，但保留宿主的普通啃咬。
export function hazeTurn(g,u,rate){
  if(!u.haze)prepareHaze(g,u)
  const h=u.haze
  if(!h||u.side!=='z'||u.retreat||u.reverse||u.yuckEnd>g.tick)return false
  if(u.level){
    enterRank(g,u)
    if(h.job===OFFICER)reinforce(g,u)
    if(h.firedAt===g.tick)return true
  }
  if(h.injured){
    if(contact(g,u))return false
    if(u.action!=='crawl'||u.end<=g.tick)pose(g,u,'crawl',Hz)
    u.biting=0
    u.x-=BASE*.59*rate/Hz
    return true
  }
  if(locked(g,u)){interrupt(g,u);return true}
  if(h.mode!=='walk'&&h.at===g.tick)return true
  // 原生进场边界：未走到战场的车只允许等候、行进，不能从地图外射击。
  if(u.x>COLS-.05&&h.mode!=='down'&&h.mode!=='drop'){
    if(h.job!==ARMOR)return false
    u.x-=CARDS[u.key].speed*rate/Hz
    return true
  }
  if(h.wait>0)h.wait--
  if(h.left>0){
    h.left--
    if(u.action===h.mode)u.end=g.tick+h.left
  }
  if(h.mode==='drop'){descend(g,u);return true}
  if(h.mode==='down'){if(!h.left)release(g,u,1.62);return true}
  if(h.job===ARMOR){drive(g,u,rate);return true}
  if(h.job===FLAME)return projector(g,u,rate)
  if(h.mode==='walk')return walk(g,u)
  if(h.mode==='rush')return sprint(g,u,rate)
  if(h.mode==='call'&&h.battery){
    if(!h.corrections&&!h.preset&&!batteryFront(g,u)){release(g,u,0);return false}
    if(!h.left)fireBattery(g,u)
    return true
  }
  const touch=contact(g,u)
  const aiming=h.mode==='aim'&&hazeRank(u)
  if(aiming&&!target(g,u)){release(g,u,0);return false}
  if(h.mode==='burst')return burst(g,u,touch)
  if(!h.left){
    if(h.mode==='aim')aim(g,u)
    else if(h.mode==='call')call(g,u)
  }
  return !!aiming||!touch
}
