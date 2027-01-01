import { CARDS,TICK_RATE as Hz } from './cards.js'
import { alive,around,bodyMax,heal } from './promotions.js'
import { tierZombieTick,grantGuard } from './promotion-zombie.js'
import { origin,immune } from './promotion-damage.js'
import { controlLedger } from './promotion-control.js'
import { emit,plantAt,wound,vanish } from './field.js'
import { tickStatus,burn } from './promotion-status.js'

// Rewind stores only plant state transitions, for the five seconds that can
// actually be restored. The running time of a timer is reconstructed on cast.
const timelineKeys=['x','y','hp','guardHp','shell','shellLevel','iceShell','ladder','ladderMute',
 'asleep','waking','grown','stun','dazzle','slow','inv','degrade','shaded','armed','disarmUntil','coffeeEnd','chew','travel']
function sample(g){
  const past=g.plantPast??={}
  const cutoff=g.tick-5*Hz
  for(const v of g.units){
    if(v.type!=='p'||v.hp<=0||v.echo||CARDS[v.key].quick&&!v.asleep)continue
    const history=past[v.uid]??={initial:{...v},rows:[]}
    const list=history.rows,last=list[list.length-1]
    history.last=g.tick
    if(!last||timelineKeys.some(k=>v[k]!==last.s[k])){
      const s={}
      for(const k of timelineKeys)if(v[k]!==undefined)s[k]=v[k]
      list.push({t:g.tick,cd:v.cd,s})
    }
    while(list.length>1&&list[1].t<=cutoff)list.shift()
  }
  if(g.tick%Hz===0)for(const id in past)if(past[id].last<cutoff)delete past[id]
}
export function restorePlants(g,source){
  if(!g.plantPast)return
  const t=Math.max(g.start,g.tick-5*Hz),elapsed=g.tick-t
  const pending=new Set()
  for(const u of g.units){
    if(u.type!=='p'||u===source||u.echo||u.hp<=0)continue
    if(u.born>t){vanish(g,u);continue}
    if(g.plantPast[u.uid])pending.add(u.uid)
  }
  for(const history of Object.values(g.plantPast)){
    const u=history.initial,row=history.rows[0]
    if(!row||row.t>t||u.born>t||history.last<t)continue
    let v
    if(pending.has(u.uid))v=g.units.find(q=>q.uid===u.uid&&q.hp>0)
    if(!v){
      if(g.units.length>=130||!u.spread&&plantAt(g,row.s.x,row.s.y))continue
      v={...u};g.units.push(v)
      v.cd=Math.max(g.tick,row.cd+elapsed)
      if(v.key==='sunshroom'&&!row.s.grown){
        v.growAt=Math.max(g.tick+1,u.growAt+elapsed)
        g.jobs.push({kind:'mature',t:v.growAt,plant:true,uid:v.uid})
      }
      emit(g,'grow',row.s.x,row.s.y,{key:v.key,uid:v.uid})
    }
    for(const key of timelineKeys){
      if(key in row.s)v[key]=row.s[key]
      else delete v[key]
    }
    for(const k of ['stun','slow','inv','dazzle','waking','disarmUntil','coffeeEnd','chew','travel'])
      if(v[k]>t)v[k]+=elapsed
    if(v.waking>g.tick)g.jobs.push({kind:'coffee',t:v.waking,uid:v.uid})
  }
}
function plants(g,u){
  const age=g.tick-u.born
  if(u.key==='magnet'&&u.metalGift&&u.digestEnd<=g.tick){
    const recipient=plantAt(g,u.x+1,u.y)
    if(recipient)grantGuard(g,recipient,u.metalGift)
    delete u.metalGift
  }
  if(age<=0||u.echo||u.ladderMute||u.asleep)return
  if(u.key==='nut'&&u.level>=3&&(g.tick-(u.lastHit??u.born))%Hz===0&&!(u.guardHp>=1000))
    grantGuard(g,u,Math.min(100,1000-(u.guardHp||0)))
  if(age%Hz)return
  if(u.shellLevel>=3&&u.shell>0){
    heal(u,Math.max(1,Math.round(bodyMax(u)*.01)))
    u.shell=Math.min(u.shellMax,u.shell+Math.max(1,Math.round(.01*u.shellMax)))
  }
  if(!u.level)return
  if(u.key==='pumpkin'&&u.level>=3)heal(u,Math.max(1,Math.round(.01*bodyMax(u))))
  if(u.key==='plantern')around(g,u,q=>{
    if(q.type==='p'&&q.key!=='plantern')heal(q,Math.max(1,Math.round(.01*bodyMax(q))))
  })
  if(u.key==='garlic'&&u.level>=2&&!(u.disarmUntil>g.tick)&&age%(3*Hz)===0)around(g,u,q=>{
    if(q.side!=='z'||q.key==='grave'||CARDS[q.key].fixed)return
    q.garlicPoison=(q.garlicPoison||0)+1
    q.garlicNext??=g.tick+Hz
    q.garlicSource=origin(u)
  })
}
export function tickPromotions(g){
  if(g.p.levels?.thyme>=2||g.p.training?.key==='thyme')sample(g)
  if(!g.hasPromotions)return
  for(let i=0,n=g.units.length;i<n;i++){
    const u=g.units[i]
    if(!alive(g,u)||u.prism)continue
    if(u.type==='p'){
      if(u.level||u.shellLevel)plants(g,u)
      if((u.dazzle>g.tick||u.stun>g.tick||u.clockSlow>g.tick)&&immune(g,u)){
        u.dazzle=0;u.stun=0;u.clockSlow=0
      }
    }else{
      // A knock-up and a stun may land on the same hit. Resolve the airborne
      // trajectory while actions are suspended instead of teleporting on thaw.
      if(u.shift?.arc&&u.stun>g.tick){
        const s=u.shift,f=Math.min(1,(g.tick-s.start)/(s.end-s.start))
        u.x=s.ax+(s.tx-s.ax)*f
        if(f>=1)delete u.shift
      }
      if(u.level){controlLedger(g,u);tierZombieTick(g,u)}
      if(u.hp>0&&u.side==='z')tickStatus(g,u)
    }
  }
  for(const a of g.zones){
    if(a.kind!=='fireLine'||a.next>g.tick||a.end<=g.tick)continue
    a.next+=Hz/2
    for(const v of g.units)if(v.side==='z'&&v.y===a.y&&v.key!=='grave'&&alive(g,v)){
      v.flameTrail=a.owner
      burn(g,v,a.owner,2)
      wound(g,v,40,'p','fire',a.owner)
    }
  }
}
