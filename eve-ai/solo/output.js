// Aggregate the measured single-file, flank, cross-file, column and packed
// damage instead of adding up mutually exclusive targets. Values derive from
// shared/match.js on the release rules, never from the opponent's cards in hand.
import {CARDS as C,TICK_RATE as HZ,START_FUNDS,FRONT,ROWS} from '../shared/cards.js'
import {pressure} from './pressure.js'
import {RULE_VERSION} from '../shared/version.js'
import {clamp} from './random.js'

const current=pressure.rules===RULE_VERSION
const nominal=d=>d.period?(d.damage||0)*HZ/d.period:0
const data=Object.create(null),enhanced=Object.create(null)
function decode(d,raw){
 const base=nominal(d)
 // A newly defined weapon still has a usable rule-based expectation while
 // the next atlas of controlled probes is being built.
 const [single,flank,files,column,pack,contact,far,uncovered,covered,delay,burst,control]=raw||
    [base*10,0,base*10,base*10,base*10,base*10,d.line?base*10:0,d.line?base*10:0,d.line?base*10:0,0,d.damage||0,0]
 const focus=(single||contact)/10
 return {focus,flank:flank/10,files:files/10,column:column/10,pack:pack/10,contact:contact/10,far:far/10,uncovered:uncovered/10,covered:covered/10,
    delay:delay/10,burst,control:control/100,independent:flank>0&&files>single*1.67,
    overlap:Math.max(0,column-single)/10,cross:Math.max(0,files-single)/10}
}
for(const id of Object.keys(C)){
 const d=C[id]
 if(d.side!=='p')continue
 data[id]=decode(d,current?pressure.entries[id]:null)
 if(current&&pressure.levels?.[id]?.length)
   enhanced[id]=[data[id],...pressure.levels[id].map(row=>decode(d,row))]
}
export const profile=(id,level=0)=>level&&enhanced[id]?.[level]||data[id]
export const output=data
const baseDps=data.pea.focus
const sat=v=>clamp(v,0,1)
const fixed=C.grave.hp
// Store the distribution of enemy bodies, not a single universal best loadout.
export function density(foe,scout){
 let n=0,deploy=0,spread=0,armour=0,mass=0,tempo=0
 for(const k of foe){
  const d=C[k],v=scout[k]
  if(!v||d.economy||d.enemy)continue
  n++
  deploy+=v.repeat*sat(START_FUNDS/Math.max(1,v.setup))
  spread+=v.wave/ROWS
  armour+=v.hp>=fixed?1:0
  mass+=Math.min(fixed*2,v.hp)
  tempo+=v.mobile?FRONT/v.crossing:0
 }
 // One prior body at the starting cost keeps estimates finite before pick 1.
 const turn=(deploy+1)/(n+1),width=sat((spread+turn)/(1+turn)),weight=(armour+.5)/(n+1)
 const crowd=sat(.15+.41*turn+.32*width)
 return {crowd,width,weight,hp:(mass+fixed*.5)/(n+1),speed:(tempo+C.basic.speed)/(n+1)}
}
export function expected(d,shape){
 const a=data[d.id]
 if(!a?.focus)return 0
 const {crowd,width,weight,hp,speed}=shape
 const lanes=a.focus+(a.files-a.focus)*width
 const dense=a.column+(a.pack-a.column)*width
 const area=lanes+(dense-lanes)*crowd
 // Single, high-payload projectiles lose value against cheap fragile waves.
 const retained=a.burst?Math.min(1,hp/a.burst):1
 const lock=1/(1+a.delay*speed/FRONT)
 const time=d.line?lock:lock*Math.min(1,(a.far+Math.min(a.contact,baseDps*2)*.42)/a.focus)
 const disable=(1+a.control*(.24+.46*weight))
 return Math.max(0,area)*retained*time*disable/baseDps
}
// One long-lived purchase gives diminishing returns when another card
// already buys the same high-pressure coverage. A different angle keeps value.
export function portfolio(v,shape){
 const a=data[v.id]
 if(!a?.focus)return 0
 const spread=Math.max(0,a.cross)/baseDps
 const d=C[v.id],host=C[d.requires]
 const impact=(weapon,f)=>{
   const clear=(f.uncovered+f.covered)/(2*baseDps)
   return .59*expected(weapon,shape)+.41*clear
 }
 const added=impact(d,a)-(host&&data[host.id]?.focus?impact(host,data[host.id]):0)
 // Account for the first CD and replacement time of a second copy.
 const uptime=1/(1+(v.first+Math.max(0,v.period-C.pea.cd*2))/(C.pea.cd*9))
 return uptime*(Math.log1p(Math.max(0,added))+.1*Math.log1p(spread)+.07*Math.log1p(a.overlap/baseDps))
}

// Only credit damage deliverable before a lane collapses. An adjacent shot
// that shares an impact is worth less than its own projectile on an open file.
export function impactAt(o,id,y,horizon=15){
 const a=data[id],d=C[id]
 if(!a?.focus||!d.line)return 0
 const centre=o.rows[y]
 if(!centre)return 0
 const independent=a.independent&&a.uncovered>a.focus*1.4
 let gain=0
 for(let i=Math.max(0,y-1);i<=Math.min(ROWS-1,y+1);i++){
  const r=o.rows[i],adjacent=i!==y
  if(adjacent&&!(a.cross||a.flank))continue
  if(!r.flag&&!r.load)continue
  const facing=r.mobs.length,covered=!!r.solid
  const time=Math.min(horizon,r.lead&&r.open?r.eta:horizon)
  const live=Math.max(0,time-a.delay)
  if(!live)continue
  const rest=Math.max(0,r.load+r.flag-r.fire*time)
  if(rest<=0)continue
  const multi=facing>1?.6:0
  const hit=adjacent?independent?facing?a.flank:a.uncovered/3:facing?.25*a.cross:0:
    facing?a.focus+multi*a.overlap:covered?a.covered:independent?a.uncovered/3:a.uncovered
  const damage=Math.min(rest,live*hit)
  const exposure=r.open&&r.lead?1.28:1
  const control=facing?.4*a.control:0
  gain+=exposure*(1+control)*damage/(baseDps*horizon)
 }
 return gain
}

// Multi-lane projectiles differ from shared splash. Only an independent
// shot confirmed against a bare objective can clear an adjacent target.
export const filesFor=(id,level=0)=>{
 const q=profile(id,level)
 return q?.independent&&q.uncovered>q.focus*1.4?3:1
}
export function timeToBreak(id,hp,covered=false,level=0){
 const q=profile(id,level)
 if(hp<=0)return 0
 const rate=covered?q?.covered:q?.uncovered/filesFor(id,level)
 if(!rate)return Infinity
 const packet=q.burst||rate*(C[id].period||HZ)/HZ
 if(!(packet>0))return Infinity
 const cadence=C[id].period/HZ||packet/rate
 return q.delay+Math.max(0,Math.ceil(hp/packet-1e-9)-1)*Math.min(packet/rate,cadence*1.1)
}
// Compare what the weapon can deliver on this file by contact with a
// sustained shot. Control is valuable only while something can move.
export function firingValue(id,r,level=0){
 const q=profile(id,level)
 if(!q?.focus)return 0
 const count=r.mobs.length,active=!!count,covered=r.solid>0
 const focus=active?q.focus:covered?q.covered:q.uncovered/filesFor(id,level)
 const spill=active?q.overlap*(1-1/count):0
 const rate=focus+spill||q.focus
 const due=active&&r.open?Math.min(r.eta,C.pea.cd*2):C.pea.cd*2
 const stack=r.load+r.flag
 const alive=Math.max(0,due-q.delay)
 const first=q.burst>0?Math.min(q.burst,stack||q.burst):0
 const delivery=alive?(first+Math.max(0,alive-q.burst/rate)*rate)/Math.max(.1,due):0
 const control=active?Math.min(q.control,1)*baseDps:0
 const finish=r.flag&&stack&&timeToBreak(id,stack,covered,level)<=due
 const value=delivery+control
 return clamp(value+(finish?.5*baseDps:0),0,baseDps*(finish?3.5:2.3))
}
