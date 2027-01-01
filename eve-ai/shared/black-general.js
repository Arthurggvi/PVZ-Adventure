import { COLS, ROWS, TICK_RATE as HZ } from './cards.js'
import { clips } from './boss-clips.js'
import { attackable, byId, emit, summoned, vanish, wound } from './field.js'
import { roll } from './zombie-placement.js'

// 黑将军原版 80 px 格宽，横轴以第 1 列中心为 0。战场逻辑和瞄准预告共用停止线。
export const STOP_LINE=1.5, HOME=COLS-.25, RUN_SPEED=300/80
const TYPES=['basic','cone','pole','bucket','football'],PHASE_ROWS=[[0,4],[1,3],[2]]
const STEP=80/(20*2) // MoveComponent.DEFAULT_ORI_SPEED × Zombie026AllStar.CHARGE_SPEED
const FOOT=clips.blackGeneral.charge._on_charge_footfall
function help(g,key,row,level=0,x=COLS-.06){
  // 随队旗手不走玩家支付入口，不会另外叫出九人。
  const v=summoned(g,key,x,row,0,level)
  if(v)v.reinforced=true
  return v
}
export function livingStandard(g){
  return g.standardId&&byId(g,g.standardId)
}
export function retireGeneral(g,u){
  const flag=livingStandard(g)
  if(flag?.master===u.uid){vanish(g,flag);delete g.standardId}
  if(g.flagWave?.owner===u.uid)delete g.flagWave
}
export function ignite(g,u){
  const flag=livingStandard(g)
  if(flag?.master===u.uid)flag.block=10
}
export function generalAction(g,u,mode){
  const b=u.commander
  switch(mode){
    case 'opening':
      for(const y of [1,3])help(g,'allstar',y)
      break
    case 'phase':
      b.batch=0;b.batchTime=0
      advanceRecruits(g,b,0)
      break
    case 'flag':{
      if(livingStandard(g))return
      const v=help(g,'blackStandard',u.y,0,u.x-1)
      if(!v)return
      v.master=u.uid;v.block=b.stage===1?5:10
      g.standardId=v.uid
      b.flagAt=g.tick+20*HZ
      break
    }
    case 'command':
      if(g.flagWave)return
      // spawn_support_flag_wave 等待原关卡 4 秒预警及 2 秒过渡。警报期间阵亡会取消出怪。
      g.flagWave={owner:u.uid,at:g.tick+6*HZ,level:b.stage-1,
        ranks:Array.from({length:ROWS*2},()=>TYPES[roll(g,TYPES.length)])}
      emit(g,'wave',COLS-1,u.y,{key:u.key,uid:u.uid,order:'LINE',side:'z',size:11})
      break
    case 'lead':
      help(g,'football',u.y,2,u.x-1)
  }
}
export function standardWave(g){
  const a=g.flagWave
  if(!a||a.at>g.tick)return
  delete g.flagWave
  if(!byId(g,a.owner))return
  help(g,'flag',roll(g,ROWS),a.level)
  for(const k of a.ranks)help(g,k,roll(g,ROWS),a.level)
}
export function advanceRecruits(g,b,dt){
  if(b.batch==null)return
  b.batchTime+=dt
  while(b.batch<PHASE_ROWS.length&&b.batchTime+1e-8>=b.batch*STEP){
    for(const row of PHASE_ROWS[b.batch++])help(g,'allstar',row)
  }
  if(b.batch>=PHASE_ROWS.length){delete b.batch;delete b.batchTime}
}
export function startSweep(g,u){
  const b=u.commander
  b.sweep={hits:[],kills:0,foot:0}
  if(b.stage===2)b.sweep.marks=[.22,.5,.78].map(r=>HOME+(STOP_LINE-HOME)*r)
  if(b.changing){
    b.shades=[]
    // 原转阶段本体优先中路，若被其他 Boss 占用，原定该行的影子改走中路。
    for(const lane of [1,3,0,4]){
      const delay=(Math.abs(lane-2))/RUN_SPEED
      b.shades.push({x:HOME,y:lane===u.y?2:lane,delay,hits:[],age:0})
    }
  }
  emit(g,'bossStep',u.x,u.y,{uid:u.uid,beat:'start'})
}
// 按右到左的真实扫过区间处理，前两列根本不进入碰撞循环。只计入实际死亡，
// 包括被保护者转给其他植物的致死伤害。残影只写入 10% 劣化，不结算本体伤害。
function sweep(g,u,actor,s,dt,shadow){
  const from=actor.x,to=Math.max(STOP_LINE,from-RUN_SPEED*dt)
  for(let x=Math.min(COLS-1,Math.ceil(from+.5)-1);x>=2&&x+.5>to;x--){
    for(const v of g.units){
      if(v.type!=='p'||v.side!=='p'||v.x!==x||v.y!==actor.y||!attackable(g,v,'all')||v.travel>g.tick||s.hits.includes(v.uid))continue
      s.hits.push(v.uid)
      if(shadow){
        v.degrade=Math.max(.10,v.degrade||0)
        v.shaded=g.hasShades=true
        g.hasPromotions=true
        continue
      }
      const receipt={target:v.uid}
      wound(g,v,1800,'z','bossCharge',u,false,receipt)
      if(u.hp<=0||u.commander.sweep!==s)return true
      if(receipt.casualty&&++s.kills===2&&u.commander.stage===1){
        actor.x=Math.min(from,x+.5)
        return true
      }
    }
  }
  actor.x=to
  return to<=STOP_LINE
}
export function advanceShades(g,u,dt){
  const b=u.commander
  if(!b.shades)return
  for(let i=b.shades.length-1;i>=0;i--){
    const shade=b.shades[i]
    const travel=dt-shade.delay
    shade.delay=Math.max(0,-travel)
    if(travel<=0)continue
    shade.age+=travel
    if(sweep(g,u,shade,shade,travel,true))b.shades.splice(i,1)
  }
  if(!b.shades.length)delete b.shades
}
export function advanceSweep(g,u,dt){
  const b=u.commander,s=b.sweep
  const done=sweep(g,u,u,s,dt,false)
  if(b.sweep!==s||u.hp<=0)return false
  if(s.marks)while(s.marks.length&&u.x<=s.marks[0]){
    const v=help(g,'blackEffigy',u.y,0,s.marks.shift())
    if(v)v.imprint=b.elapsed*.5
  }
  // CHARGE_ANIMATION_SPEED = 0.5。跟随原动画的两次落脚，非固定帧率计数。
  const anim=clips.blackGeneral.charge
  if(b.elapsed*.5>=Math.floor(s.foot/FOOT.length)*anim.length+FOOT[s.foot%FOOT.length]){
    s.foot++
    emit(g,'bossStep',u.x,u.y,{uid:u.uid,beat:'foot'})
  }
  if(done){
    delete b.sweep
    emit(g,'bossStep',u.x,u.y,{uid:u.uid,beat:'stop'})
  }
  return done
}
