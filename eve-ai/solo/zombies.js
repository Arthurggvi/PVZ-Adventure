import {CARDS as C,FRONT,TICK_RATE,SUDDEN} from '../shared/cards.js'
import {front as batteryTarget} from '../shared/haze-stance.js'
import {funded} from './siege.js'
import {front,price} from '../shared/tarot.js'
import {tossSpot} from '../shared/zombie-placement.js'
import {clamp,sum} from './random.js'
import {fire,life} from './board.js'

import {scout,matchEdge} from './scouting.js'
const mass=id=>!!scout[id]?.wave||id==='dancer'||id==='neondancer'||id==='caveman'
function grab(g,o,b,id,put){
  const flyer=id==='flyer'
  const field=o.rows
  for(const u of o.plants){
    const r=field[u.y],d=C[u.key],valuable=d.line||d.wall||u.shell||d.producer
    if(!valuable&&!r.open)continue
    const protectedCell=o.plants.some(v=>v.key==='umbrella'&&Math.abs(v.y-u.y)<=1&&Math.abs(v.x-u.x)<=1)
    if(protectedCell&&b.level>1)continue
    const blocks=r.open&&r.lead&&u.x<r.lead.x+.45
    let score=35+Math.min(60,d.cost*.34)+(r.flag&&d.line?Math.min(55,r.pressure*38):0)+(blocks?81:0)+(d.requires?21:0)
    if(d.economy&&!blocks)score-=33
    if(flyer){
      let best=0,extra=null
      for(const lane of field)if(lane!==r)for(const x of [5,4,3,2,1,0]){
        if(!tossSpot(g,x,lane.y))continue
        const ideal=(lane.flag?-12:20)+(lane.open?-30:4)+(d.line?x*3:-x)
          -(lane.mobs.length&&lane.open?36:0)+(lane.graves.length>1?20:0)-(lane.flag?lane.pressure*11:0)
        if(ideal>best){best=ideal;extra={tx:x,ty:lane.y}}
      }
      if(extra)score+=Math.min(25,best)
      put(score,id,[u.x],u.y,extra)
    }else put(score,id,[u.x],u.y)
  }
}
// A battery stays at the rear while it has a target in the bombardment
// area. Its body still intercepts projectiles. It will not trigger a mower
// together with the infantry it supports.
export function frontCount(g,r){
  let rear=0,target
  for(const u of r.mobs)if(u.haze?.battery){
    if(u.haze.mode==='call'||(target??=!!batteryTarget(g,r.y,FRONT-1,2)))rear++
  }
  return r.mobs.length-rear
}
function order(g,o,r){
  // Concentrate the next push on a lane that has already spent its mower.
  const expensive=r.p.filter(v=>C[v.key].cost>=100&&C[v.key].line).length
  return (r.open?76:0)-(r.cart<0?260:0)-Math.min(46,r.fire*.94)-Math.min(37,r.shield/90)-r.p.length*4
    -(r.trap?32:0)+Math.min(38,r.pressure*17)+expensive*3
}
export function zombies(g,o,b,put){
  const {rows,graves,age}=o,{tarot,deck,money}=g.z
  const early=age<33,high=b.level===3,advanced=b.level>1
  const crisis=g.p.stat.broken>=2,broken=o.holes,blitz=deck.some(k=>scout[k].mobile&&scout[k].tempo>.4)
  const moving=high&&!b.plan?.train&&funded(g)&&o.horde.some(u=>u.haze?.battery)?rows.map(r=>frontCount(g,r)):null
  const grow=Math.max(4,Math.min(10,age>SUDDEN/TICK_RATE-120?5:early?5:8))
  const weapon=deck.some(k=>scout[k].mobile&&scout[k].setup<=C.grave.cost)
  const ownWave=tarot==='death'&&deck.some(mass)
  const danger=rows.some(r=>r.finish<9)
  for(const id of deck){
    const d=C[id],cost=price(g,'z',id)
    if(g.z.cd[id]>g.tick+(advanced?100:0)||g.sudden&&d.economy)continue
    if(d.enemy){grab(g,o,b,id,put);continue}
    for(const r of rows){
      const {y,flag,fire:power,open,reach,pressure,finish,lead,cart}=r
      const edge=front(g,'z',y,id)
      const xs=[edge,edge+1,edge+2].filter(x=>x<9)
      const rescue=finish<8&&flag>0,critical=crisis&&finish<13
      if(id==='grave'){
        if(r.graves.length>=3||r.p.some(u=>u.key==='gravebuster')&&r.graves.length>=2)continue
        if(!flag&&graves>=5&&tarot!=='sun')continue
        const invest=graves<3?115:graves<4?96:graves<grow?77:graves<grow+2?50:32
        let sc=invest+(flag?8:-10)-r.graves.length*6-(age>SUDDEN/TICK_RATE-42?76:0)
        if(flag&&power){
          sc+=Math.min(65,pressure*31)+(rescue?52:0)+(critical?82:0)
          if(r.load>760&&r.graves.length>=1)sc-=20
          if(r.guns.some(u=>u.key==='citron'))sc-=10
        }
        if(tarot==='sun')sc+=14
        if(broken&&blitz&&!rescue&&!crisis)sc-=14
        put(sc,id,[8,7,6],y)
        continue
      }
      if(cart<0&&id!=='hazeRadio'&&!d.boss&&!mass(id))continue
      const card=scout[id],fast=card.crossing<21||card.tempo>.45
      const hits=r.p.some(v=>v.key==='spike'||v.key==='rock')
      const tall=r.p.some(u=>u.key==='tall')
      const free=d.air&&!tall||d.leap&&!tall||!r.p.length
      const tough=card.capacity>.6||d.screen||d.carriedBody
      const airborne=d.air&&r.air<6&&!tall
      const breaker=card.breach
      const barrier=r.walls||r.p.some(v=>v.key==='garlic')
      const screen=d.screen&&r.guns.some(u=>matchEdge(u.key,id)>.5)
      const march=Math.max(0,(d.edge?8.94:edge)-Math.max(0,reach)-.3)/Math.max(.14,d.speed||.2)
      const dps=airborne?r.air:power
      const body=card.hp-(screen?d.armor||0:0)
      const expected=body+Math.min(r.cover,630)
      const loss=dps*march
      const dead=loss>expected
      const normal=order(g,o,r)
      let sc=47+16*card.tempo+10*card.impact+10*card.siege+normal
      if(open)sc+=fast?37:2
      if(!lead&&cart===1)sc+=10
      const marchers=moving&&!d.edge&&card.mobile?moving[y]:r.mobs.length
      if(cart===1&&marchers)sc-=marchers*29
      else if(open&&marchers)sc+=marchers===1?6:-24
      if(early&&fast&&free)sc+=11
      if(!flag&&!open)sc-=7
      if(lead&&lead.x<2&&cart===1)sc-=52
      if(barrier||r.trap){
        if(free||breaker)sc+=46
        else sc-=barrier?16:11
      }
      if(breaker&&r.p.length>=3)sc+=27
      if(airborne)sc+=Math.min(63,18+r.p.length*9+power*.85)
      else if(d.air&&r.air>8)sc-=32
      if(d.leap&&tall)sc-=41
      if(d.vehicle&&hits)sc-=60
      if(id==='digger')sc+=r.guns.length*21-(open?95:19)
      if(id==='hazeRadio'||id==='catapult')sc+=sum(r.p,u=>C[u.key].line?18:4)-(open?60:3)
      if(id==='bobsled'&&!g.zones.some(a=>a.kind==='ice'&&a.y===y))sc-=35
      if(id==='explorer'&&r.guns.some(v=>v.key==='snow'))sc-=38
      if(id==='paper'&&power>0&&!screen)sc+=15
      if(id==='yeti'&&!open)sc-=13
      if(!open&&early&&d.hover&&free)sc+=10
      if(loss>body&&power>0&&r.cover<body*.65&&!card.breach&&!d.boss)sc-=Math.min(32,(loss-body)*.13)
      if(card.wave){
        sc+=37+(tarot==='death'?71:0)+(danger?18:0)
        if(!r.mobs.length)sc+=11
      }else if(mass(id)&&tarot==='death')sc+=35
      if(id==='whiteDuke')sc+=graves<6||crisis?95:30
      if(id==='blackGeneral'||id==='loom')sc+=r.p.length*24+(open?61:15)
      if(id==='hazeOfficer')sc+=sum(o.horde,u=>C[u.key].haze?13:0)
      if(id==='jack'||id==='parcel')sc+=r.p.length?12:-23
      if(dead&&!d.boss&&!mass(id)&&id!=='hazeRadio')sc-=advanced?46:18
      if(advanced&&power&&flag&&(!d.edge||!rescue)){
        const defend=65+Math.min(84,pressure*34)+(rescue?38:0)+(critical?63:0)+
          (tough&&!screen?24:0)+(id==='door'&&!screen?8:0)-(d.air||id==='digger'?42:0)+(dead?-14:0)
        if(defend>sc&&r.load<Math.max(800,power*15)){
          sc=defend-(r.graves.length===0&&graves<4&&!critical?26:0)
        }
      }
      if(tarot==='sun'&&cost<=25)sc+=25
      if(tarot==='death'&&d.cost<=25)sc+=12
      if(high&&broken&&!open&&!rescue&&weapon&&money<80&&fast)sc-=24
      if(ownWave&&money<Math.min(...deck.filter(mass).map(k=>price(g,'z',k)))&&age>13&&!open&&!mass(id)&&!rescue&&!r.pressure)sc-=42
      if(marchers>3&&!rescue)sc-=56
      if(id==='parcel'&&r.p.length){
        const aim=r.p.map(u=>[u.x,sum(r.p,q=>Math.abs(q.x-u.x)<1.5?C[q.key].cost+20:0)]).sort((a,b)=>b[1]-a[1])[0][0]
        put(sc+11,id,[aim],y)
      }
      // A promoted statue can intercept in the attacking half. Include the
      // first square beyond each gun, even if a wall is farther down that row.
      if(id==='statue'&&g.z.levels?.statue&&advanced){
        const files=new Set(r.guns.map(u=>Math.max(1,Math.floor(u.x)+1)))
        for(const x of files)if(x<edge)put(sc,id,[x],y)
      }
      const places=id==='hazeFlag'?(r.fire>30?[8,7,6]:[7,6,8]):xs
      put(sc,id,places,y)
    }
  }
}
