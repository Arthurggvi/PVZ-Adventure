import {CARDS,TICK_RATE as HZ,COLS} from './cards.js'
import {attackable,disarm,emit,pose,vanish,wound} from './field.js'
import {tempo} from './spring.js'

// 1.3 的检测矩形中心在脚点前 24 px，半宽 15。普通受击盒半宽 20。
// 只认前方。地刺层不在探头 mask 中，土豆雷的受击盒右缘就在格心。
function ahead(g,u,dir){
  let first,best=Infinity
  for(const v of g.units){
    if(v.y!==u.y||v.side===u.side||v.key==='spike'||v.key==='rock'||v.iceShell>0||!attackable(g,v))continue
    const dx=(v.x-u.x)*dir
    if(dx<0||dx>=best||dx*80>(v.key==='mine'&&dir<0?39:59))continue
    first=v;best=dx
  }
  return first
}
function phase(g,u,kind,elapsed=0){
  u.bounce={kind,elapsed}
  // 具体结束时刻由动作钟决定，暂停、减速、报时均不会让动作中途过期。
  pose(g,u,kind==='windup'&&u.key==='pogo'?'bonk':kind,2)
  return u.bounce
}
function travel(g,u){
  const b=phase(g,u,'idle')
  if(u.key==='pogo'&&u.springReady===undefined){
    // Spawn phase is independent of combat draws, so a different opening stance
    // never shifts the next jack timer, random card or corn kernel.
    let n=(g.seed^Math.imul(u.uid,0x9e3779b1))>>>0
    n=Math.imul(n^(n>>>16),0x85ebca6b)>>>0
    b.elapsed=n/4294967296*16
  }
  u.springReady=true
  return b
}
function vault(g,u,v,dir){
  const three=u.key==='coaster'&&u.level===4&&!u.silenceEnd&&!u.echo&&g.units.some(q=>
    q.side!==u.side&&q.y===u.y&&q.key!=='spike'&&q.key!=='rock'&&!q.iceShell&&
    Math.abs(q.x-(v.x+dir))<.01&&attackable(g,q))
  const tx=three?u.x+3*dir:u.key==='coaster'||u.level>=2?u.x+2*dir:v.x+dir*24/80
  const duration=Math.ceil(16/tempo(u))
  phase(g,u,'jump')
  u.jump={start:g.tick,end:g.tick+duration,ax:u.x,tx,dir,elapsed:0,aim:v.uid,vault:true}
  emit(g,'jump',u.x,u.y,{key:u.key,uid:u.uid,tx,duration})
}
function testObstacle(g,u,dir,x,next){
  // 跳跃目标本身若是高坚果，起跳即锁定。途中以 25+20 像素阻跳区扫过
  // 两脚点，既能挡第二格，也能让玩家铲掉目标或在飞跃中补高坚果。
  const j=u.jump
  let closest=Infinity,wall=null
  for(const p of g.units){
    if(p.key!=='tall'||p.y!==u.y||p.side===u.side||!attackable(g,p))continue
    const d=(p.x-x)*dir
    if(d>=closest)continue
    const locked=j.aim===p.uid||j.block===p.uid
    if(!locked&&(d<0||d>(next-x)*dir+45/80))continue
    closest=d;wall=p
  }
  return wall
}
function airborne(g,u,rate){
  const b=u.bounce,j=u.jump,dt=rate*tempo(u),before=b.elapsed
  const elapsed=Math.min(16,before+dt),next=j.ax+(j.tx-j.ax)*elapsed/16
  const p=testObstacle(g,u,j.dir,u.x,next)
  if(p){
    j.block=p.uid
    if(elapsed>=2){
      // 到第 0.1 动作秒才折断。中途碰到的高坚果不把骑手传送回起跳点。
      const touch=j.aim===p.uid?0:Math.max(0,(p.x-u.x)*j.dir-45/80)
      const offset=Math.max(touch,Math.abs(j.tx-j.ax)*Math.max(0,2-before)/16)
      u.x+=j.dir*Math.min(Math.abs(next-u.x),offset)
      b.elapsed=Math.max(2,before+(u.x-(j.ax+(j.tx-j.ax)*before/16))*16/(j.tx-j.ax))
      emit(g,'bonk',u.x,u.y,{key:u.key,uid:u.uid,aim:p.uid})
      disarm(g,u)
      return
    }
  }else delete j.block
  if(u.key==='pogo'&&u.level&&!(u.disarmUntil>g.tick))for(const q of g.units){
    if(q.side===u.side||q.y!==u.y||!attackable(g,q)||q.x<Math.min(u.x,next)||q.x>Math.max(u.x,next)||j.over===q.uid)continue
    j.over=q.uid
    wound(g,q,u.level>=2?600:300,u.side,'direct',u)
  }
  u.x=next
  b.elapsed=j.elapsed=elapsed
  if(elapsed<16)return
  delete u.jump
  if(u.key==='coaster'){
    u.chain=Math.min(3,(u.chain||0)+1)
    u.grace=1.65*HZ
    if(u.level&&!u.echo&&!u.silenceEnd){
      const target=ahead(g,u,j.dir)
      if(!target)travel(g,u)
      else if(u.level>=2)vault(g,u,target,j.dir)
      else phase(g,u,'windup')
      return
    }
    phase(g,u,'sway')
    emit(g,'skid',u.x,u.y,{key:u.key,uid:u.uid})
  }else if(ahead(g,u,j.dir))phase(g,u,'windup')
  else travel(g,u)
}
function pedal(g,u,b,dir,rate){
  const level=!u.silenceEnd&&!u.echo?u.level:0
  // 连跳只影响压身和越障。失衡、平骑与连跳宽限均用未加速的动作秒。
  if(b.kind==='sway'){
    b.elapsed+=rate
    if(b.elapsed>=.48*HZ)travel(g,u)
    return
  }
  if(b.kind==='windup'){
    b.elapsed+=rate*tempo(u)
    if(b.elapsed>=.32*HZ){
      const v=ahead(g,u,dir)
      if(v)vault(g,u,v,dir)
      else{u.chain=0;u.grace=0;travel(g,u)}
    }
    return
  }
  u.grace=Math.max(0,(u.grace||0)-rate)
  if(u.grace<=0&&!(level>=3))u.chain=0
  b.elapsed-=rate
  if(b.elapsed<=0){
    b.elapsed=(b.elapsed<=-rate?0:b.elapsed)+.075*HZ
    const target=ahead(g,u,dir)
    if(target){
      if(level>=2)vault(g,u,target,dir)
      else phase(g,u,'windup')
      return
    }
  }
  u.x+=dir*CARDS.coaster.speed*rate/HZ*(level>=3?tempo(u):1)
}
export function bounce(g,u,dir,rate){
  const b=u.bounce||travel(g,u)
  u.end=g.tick+2
  if(b.kind==='jump')airborne(g,u,rate)
  else if(u.key==='coaster')pedal(g,u,b,dir,rate)
  else{
    // 普通跳跳只在触地时选目标，原地再弹一拍，在第二次触地时复查目标。
    if(b.kind==='idle')u.x+=dir*CARDS.pogo.speed*rate/HZ
    const previous=b.elapsed
    b.elapsed+=rate
    if(previous<15&&b.elapsed>=15)emit(g,'spring',u.x,u.y,{key:u.key,uid:u.uid})
    if(b.elapsed>=16){
      const v=ahead(g,u,dir)
      if(!v)travel(g,u)
      else if(b.kind==='windup')vault(g,u,v,dir)
      else phase(g,u,'windup')
    }
  }
  if(dir>0&&u.x>COLS+.3)vanish(g,u)
}
