import {TICK_RATE as HZ} from './cards.js'
import {emit,wound} from './field.js'
import {origin} from './promotion-damage.js'
import {thornContact} from './touch-plants.js'
import {focusFor} from './aim.js'

// 受击、出场、阵亡共用相同的授甲范围。仅本体损血计入受击进度。
export function guardNeighbors(g,u,loss=0,death=false){
  if(u.echo)return
  const level=u.level||0,cap=level>=3?800:300
  if(!loss&&(!level||death&&level<4))return
  let grant=cap
  if(loss){
    const total=(u.guardLoss||0)+loss
    u.guardLoss=total%100
    grant=Math.floor(total/100)*(level>=2?100:20)
    if(!grant)return
  }
  for(const v of g.units){
    if(v===u||v.type!=='p'||v.side!==u.side||v.hp<=0||v.born>g.tick||v.travel>g.tick||
      Math.abs(v.y-u.y)>(level>=3?1:0)||Math.abs(v.x-u.x)>2||v.echo)continue
    if((v.guardHp||0)<cap){
      v.guardHp=Math.min(cap,(v.guardHp||0)+grant)
      v.guardAt=g.tick
    }
    if(death)v.inv=Math.max(v.inv||0,g.tick+3*HZ)
  }
}

// 只由啃咬结算路径调用。致命一口也有反击，已离手的硬刺独立存在。
export function endurianRetort(g,u,eater){
  if(!u.level||u.echo||u.ladder||u.ladderMute||u.disarmUntil>g.tick||u.stun>g.tick||u.iceShell>0)return
  if(u.level===1)wound(g,eater,15,'p','direct',u)
  else for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(v===eater||thornContact(g,u,v)>=0)wound(g,v,15,'p','direct',u)
  }
  if(u.level===4){
    const focus=focusFor(g,{key:'pokra',uid:u.uid,x:u.x,y:u.y,level:2,jab:true})
    g.shots.push({key:'pokra',thorn:true,side:'p',x:u.x+.2,y:u.y,stop:u.x+3,
      dx:650/(80*HZ),dy:0,damage:15,through:[],source:u.uid,owner:origin(u),t:g.tick,fresh:true,focus})
  }
  emit(g,'thorn',u.x,u.y,{uid:u.uid,key:u.key,counter:true})
}
