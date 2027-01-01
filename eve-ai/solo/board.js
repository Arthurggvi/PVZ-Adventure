import {guardedMine} from '../shared/spring.js'
import {CARDS as C,TICK_RATE as HZ,ROWS,COLS} from '../shared/cards.js'
import {bodyMax} from '../shared/promotions.js'
import {coversLane} from '../shared/lanes.js'
import {nearHeat} from '../shared/aim.js'
import {strengthened} from '../shared/tarot.js'
import {priceError} from '../shared/battle.js'
import {actionRate} from '../shared/zombie-clock.js'
import {tierSpeed} from '../shared/promotion-zombie.js'
import {STRIDE} from '../shared/zombie-cards.js'
import {doorway} from '../shared/mowers.js'
import {frontThrow} from '../shared/imp-flight.js'
import {giant} from '../shared/zombie-skills.js'
import {clamp,sum} from './random.js'

import {profile,filesFor} from './output.js'
export function fire(g,u) {
  const k=u.key
  if(u.asleep&&!u.waking||u.ladderMute||u.scared)return 0
  const weapon=profile(k,u.level)
  if(!weapon||!C[k].line&&!weapon.uncovered&&!(k==='fume'&&COLS-1-u.x<=3))return 0
  // Use the measured single-target and exposed-target rates. Multiple
  // independent files are counted once per file by inspect().
  let value=weapon.focus
  if(weapon.uncovered){
    const siege=weapon.uncovered>value*1.4&&weapon.independent?weapon.uncovered/3:weapon.uncovered
    value=Math.sqrt(value*siege)
  }
  if(u.chariotUntil>g.tick)value*=2
  if(strengthened(g,'p',k)&&!u.echo)value*=2
  return value
}
export const life=(g,u)=>Math.max(0,u.hp+(u.iceShell||0)+(u.shell||0)+(u.guardHp||0)+(u.shieldEnd>g.tick?u.shield||0:0))
export function pace(g,u) {
  const k=u.key,d=C[k]
  if(!d.speed||u.retreat||u.reverse||u.dropping||u.burrow||u.rising||u.aboard||u.stone)return 0
  let n=d.speed
  if(u.lost&&k==='paper')n*=2
  if(u.lost&&k==='neonpaper')n*=5.2
  if((k==='pole'||k==='neonpole')&&u.spent)n=STRIDE.poleSpent
  if(u.spent&&(k==='pogo'||k==='coaster')||k==='ladder'&&u.lost)n=STRIDE.basic
  if(d.air&&!u.air)n=STRIDE.grounded
  if(k==='allstar'&&!u.charge)n=.16
  if(k==='mushroom')n=.25*(.5+Math.min(1,u.hp/bodyMax(u))*1.5)
  if(k==='icecar')n*=.4+.6*clamp((u.x-(COLS-1)/2)/(COLS/2),0,1)
  if(k==='digger'&&!u.burrow)n=STRIDE.miner
  if(k==='mainspring'&&u.sprint>0)n=STRIDE.ladder
  if(k==='fusion')n=u.crushes>=3?0:n/2**(u.crushes||0)
  return n*actionRate(g,u)*tierSpeed(g,u)
}
export const walker=u=>C[u.key].speed&&!u.burrow&&!u.reverse&&!u.retreat&&!u.rising&&!u.dropping&&!u.stone&&!u.aboard
export const leaps=u=>C[u.key].leap&&!u.spent
export const crush=u=>C[u.key].heavy||['icecar','explorer','hazePack','ladder','hazeFlame','loom','fusion'].includes(u.key)
export const bypass=(u,p)=>u.air&&p.key!=='tall'||leaps(u)&&p.key!=='tall'||p.ladder||C[p.key].trap
// Count a trap for the prospective first entrant as well as for the
// current leader. A mine may arm during the approach or be bypassed.
export function contactTrap(g,u,v,eta){
  const t=g.tick+Math.max(0,eta)*HZ
  if(u.asleep||u.ladderMute||v.air||u.ladder||u.disarmUntil>t||u.travel>t||u.echo&&u.expires<=t)return false
  switch(u.key){
    case 'squash':return !u.bomb
    case 'bite':return u.cd<=t&&!C[v.key].heavy
    case 'hypno':return !crush(v)
    case 'mine':return (u.armed||u.cd<=t)&&!u.iceShell&&!C[v.key].hover&&!C[v.key].fixed&&!guardedMine(v)
    default:return false
  }
}
const entry=(g,u)=>Math.max(0,Math.max(u.hold||0,u.stun||0,u.travel||0,u.born)-g.tick)/HZ
// Never try to block the previous square of an ongoing vault or glide.
// A unit may fall behind another walker on the same lane in one logic step.
export function intercept(g,v){
  let x=v.x,wait=entry(g,v)
  const j=v.jump
  if(j&&Number.isFinite(j.tx)){
    const dt=Math.max(0,j.end-j.start-(j.elapsed??(g.tick-j.start)))
    x=j.tx
    wait+=dt/(HZ*(j.launch||j.glide||j.imp?1:Math.max(.25,actionRate(g,v))))
    if(j.launch||j.ski)wait+=(j.ski?6:18)/HZ
  }
  return {x,wait}
}
function lane(g,y){
  return {y,cart:g.carts[y],flag:g.targets[y],p:[],z:[],graves:[],mobs:[],cells:[],guns:[],flames:[],remaining:0,
    fire:0,cover:0,solid:0,mass:0,shield:0,walls:0,bites:0,guard:0,air:0,farms:0,trap:0,first:10,reach:-1,lead:null,contact:10,wallAhead:false,toss:null,
    eta:100,load:0,need:0,danger:0,pressure:0,finish:100,open:!g.carts[y],torch:-1}
}
function project(g,r){
  const {p,mobs,cart,flag}=r
  for(const v of r.guns){
    const n=fire(g,v)*(r.torch>v.x&&['pea','repeat','gatling','three'].includes(v.key)?1.92:1)
    r.fire+=n
    if(C[v.key].antiAir)r.air+=n
  }
  r.reach=p.reduce((x,v)=>Math.max(x,v.x),-1)
  const head=mobs.sort((a,b)=>a.x-b.x)[0]
  if(head){
    r.first=head.x
    for(const v of mobs){
      const {x,wait}=intercept(g,v),speed=Math.max(.1,pace(g,v)),k=v.key
      r.first=Math.min(r.first,x)
      let cover=0,trap=0,slow=0,wallAhead=false
      // A public wind-up can threaten a different square from the giant.
      // Probe the near landing limit, never the throw's private random roll.
      if(!cart&&giant(k)&&v.action==='throw'&&!v.echo&&v.at+21>g.tick){
        const l=frontThrow(v.x,()=>0)
        if(l){
          const arrive=(v.at+21-g.tick+l.delay)/HZ
          const eta=arrive+(l.tx+(15-doorway('imp'))/80)/C.imp.speed
          if(!r.toss||eta<r.toss.eta)r.toss={x:l.tx,arrive,eta}
        }
      }
      for(const u of p){
        if(u.x>x+.42||u.echo&&u.expires<g.tick+30)continue
        const d=C[u.key]
        if(contactTrap(g,u,v,wait+(x-u.x)/speed))trap++
        if(bypass(v,u))continue
        if(!crush(v)&&(d.wall||u.shell>0))wallAhead=true
        if(!crush(v))cover+=life(g,u)/(k==='football'||v.lost&&k==='paper'?170:100)
        else if(k!=='icecar'&&k!=='explorer'&&k!=='loom')cover+=d.wall?1.7:.9
        if(u.key==='garlic'&&!crush(v))slow+=25
      }
      const edge=cart?.28:(15-doorway(v.key))/80
      const eta=Math.max(0,x+edge)/speed+wait+Math.min(55,cover/Math.max(1,mobs.length))+slow
      if(eta<r.eta){r.eta=eta;r.lead=v;r.trap=trap;r.contact=x;r.wallAhead=wallAhead}
    }
    if(!r.lead){r.lead=head;r.contact=r.first;r.wallAhead=r.walls>0}
    if(r.toss){
      const x=r.toss.x
      const across=p.some(u=>u.x<=x+.29&&(C[u.key].wall||u.shell>0)&&!u.ladder)
      if(across||r.toss.eta>=r.eta)r.toss=null
      else {r.eta=r.toss.eta;r.contact=x;r.wallAhead=false;r.trap=0}
    }
    const f=r.lead
    for(const v of r.guns)if(v.x<r.first+.3&&(!f.air||C[v.key].antiAir||f.altitude<20))r.guard+=fire(g,v)
    // Nearby fire is a short burst across three files, not sustained pressure
    // on a distant target. Count only time spent in the actual attack zone.
    for(const u of r.flames)if(nearHeat(u,f)){
      const seconds=Math.min(r.eta,Math.max(0,f.x-u.x+.25)/Math.max(.08,pace(g,f))+(u.y===r.y?1.5:0))
      r.guard+=profile(u.key,u.level).contact*Math.min(1,seconds/Math.max(1,r.eta-3))*(strengthened(g,'p','snap')&&!u.echo?2:1)
    }
    for(const u of p)if(u.x<=r.first+.3&&!u.asleep){
      if(u.key==='pokra')r.guard+=9
      if(u.key==='spike'||u.key==='rock')r.guard+=f.hover||f.air?0:7
    }
    const mass=Math.max(0,r.mass-r.trap*1800)
    const residual=mass-r.guard*Math.min(38,Math.max(.1,r.eta-3))*.77
    r.need=clamp(residual/280,0,5)
    r.danger=cart<0?0:(r.need>.05||r.eta<=3&&!r.trap?clamp(1.55-r.eta/24,.1,1.6):.02)
       * (cart?1:3.3) * (.7+Math.min(1,r.need))
  }
  if(r.toss)r.danger=Math.max(r.danger,3.3)
  r.load=r.cover+r.solid
  if(flag&&r.fire>0){
    // An advancing shield stops blocking after crossing the last firing column.
    r.finish=Math.min(100,(flag+r.load)/r.fire)
    r.pressure=clamp(1.45-r.finish/27,0,1.5)+clamp((r.fire-10)/50,0,.9)
    if(g.p.stat.broken>=2)r.pressure*=2.2
  }
}
export function inspect(g){
  const rows=Array.from({length:ROWS},(_,i)=>lane(g,i))
  let farms=0,graves=0
  const plants=[],horde=[]
  for(const u of g.units){
    if(u.hp<=0)continue
    const r=rows[u.y],k=u.key,d=C[k]
    if(!r)continue
    if(u.side==='p'){
      if(u.type!=='p')continue
      r.p.push(u);plants.push(u);r.cells[u.x]=u
      if(k==='snap'&&!u.ladderMute&&!(u.stun>g.tick+30))for(const a of rows)if(Math.abs(a.y-u.y)<=1)a.flames.push(u)
      if(d.producer&&k!=='sunbean'&&k!=='bloom'&&!u.echo&&(!u.asleep||u.waking)){r.farms++;farms+=k==='twin'?2:1}
      if(d.wall||u.shell){r.walls++;r.shield+=life(g,u)}
      if(k==='torch')r.torch=Math.max(r.torch,u.x)
      if(fire(g,u))for(const a of rows){
        const dy=Math.abs(a.y-u.y)
        if(!dy||dy===1&&filesFor(k,u.level)>1)a.guns.push(u)
      }
    }else{
      horde.push(u)
      for(const a of rows)if(coversLane(u,a.y)){
        a.z.push(u)
        if(k==='grave'){if(!u.dukeGrave&&!u.echo)graves++;a.graves.push(u);a.solid+=life(g,u)}
        else if(!u.dropping&&!u.burrow&&u.x>=(doorway(k)-15)/80){
          const hp=life(g,u)
          if(walker(u)){
            a.mobs.push(u);a.mass+=hp
            if(!u.air||u.altitude<25)a.cover+=hp
          }else if(!u.retreat&&!u.reverse)a.solid+=hp
        }
      }
    }
  }
  for(const r of rows)project(g,r)
  return {rows,plants,horde,farms,graves,age:(g.tick-g.start)/HZ,
    danger:Math.max(...rows.map(r=>r.danger)),pressure:Math.max(...rows.map(r=>r.pressure)),
    threat:Math.min(...rows.filter(r=>r.open&&r.danger>.25).map(r=>r.eta),100),
    finish:Math.min(...rows.map(r=>r.finish)),holes:rows.filter(r=>r.open).length}
}
export function playable(g,s){
  const hand=[]
  for(const k of g[s].deck)if(!priceError(g,s,k))hand.push(k)
  return hand
}
