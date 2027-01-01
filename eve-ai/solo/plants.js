import {approach,mineLimit} from './intercept.js'
import {iceEligible} from '../shared/touch-plants.js'
import {beanCapacity} from '../shared/sun-bean.js'
import {crossfire} from './crossfire.js'
import {CARDS as C,COLS,TICK_RATE as HZ,SUDDEN,TARGET_HP} from '../shared/cards.js'
import {pushAllowance} from '../shared/promotion-control.js'
import {front,price,SUN_DISCOUNT} from '../shared/tarot.js'
import {promotedAwake} from '../shared/promotions.js'
import {crush,leaps,fire,life,pace} from './board.js'
import {clamp,sum,oneOf} from './random.js'

import {filesFor,timeToBreak,firingValue} from './output.js'
import {scout} from './scouting.js'
import {COFFEE_TICKS} from '../shared/plant-placement.js'
const back=[0,1,2,3,4,5],second=[1,2,0,3,4,5]
const mobile=u=>u.key!=='grave'&&u.key!=='barrier'&&!u.dropping&&!u.retreat&&!u.reverse
const sweep=['doom','freeze','cherry','pepper','thyme','seeker','blover']
function priority(g,r){
  if(!r.flag)return -15
  return clamp(34-r.load/19-r.fire*.9+(200*(1-r.flag/TARGET_HP))*.065,-10,38)+(g.p.stat.broken>=2?10:0)
}
// Wind starts on logic frame 9. Hovering rocket imps can also be ejected.
// pushAllowance spends the promoted zombie's resistance, so query a copy.
function gustValue(g,o,put){
  const lv=g.p.levels.blover||0
  let wind=0,evade=0,support=0
  for(const u of o.horde){
    if(!mobile(u)||u.jump||u.stone||u.aboard||u.embedded||u.travel>g.tick+9||u.born>g.tick+9||
       u.climbing>g.tick+9||u.key==='loom'||u.key==='fusion'||C[u.key].fixed||u.x>=COLS)continue
    const r=o.rows[u.y],air=u.air||C[u.key].hover
    const x=u.x-(u.biting||u.stun>g.tick+9?0:pace(g,u)*.45)
    const power=pushAllowance({...u},(air?4:2)+(lv?1:0)+(lv===4?3:0))
    if(power<=0)continue
    if(air&&x+power>=COLS){
      wind+=u.air?131:r.open?117:69
      if(x+power<COLS+.75)wind+=31
    }else if(r.cart>=0)support+=Math.min(19,power*(r.fire>0?7:4))
    if(r.open&&r.lead===u&&r.eta<=8)evade=Math.max(evade,170-r.eta*8)
  }
  const score=Math.min(249,wind+evade+Math.min(73,support))
  if(!wind&&!evade&&support<65)return
  for(const r of o.rows)put(score-(r.first<3?8:0),'blover',back,r.y)
}
function explosive(g,o,id,put){
  const mobs=o.horde.filter(mobile)
  if(!mobs.length)return
  const global=id==='freeze'||id==='blover'||id==='thyme'||id==='seeker'
  for(const r of o.rows){
    if(!global&&id==='pepper'&&!r.z.length)continue
    const xs=global||id==='pepper'?[0]:[5,4,3,2,1,0]
    for(const x of xs){
      let score=0,count=0,panic=0
      for(const v of mobs){
        const lane=o.rows[v.y],dx=Math.abs(v.x-x),dy=Math.abs(v.y-r.y)
        if(!global&&(id==='pepper'?dy!==0:id==='doom'?dx*dx+dy*dy>8.1:dy>1||dx>1.41))continue
        if(id==='blover'&&!v.air)continue
        const threat=lane.danger*(lane.open?20:15)
        score+=Math.min(48,life(g,v)/32+C[v.key].cost/8)+15+(id==='blover'?55:0)
        if(lane.open&&lane.eta<=7)panic=Math.max(panic,106)
        else panic=Math.max(panic,threat)
        count++
      }
      if(count){
        if(id==='freeze'||id==='thyme')score*=.58
        put(Math.min(170,score)+panic+7,id,global||id==='pepper'?back:[x],r.y)
      }
    }
  }
}
export function plants(g,o,b,put){
  const {age,farms,rows}=o,{deck,money,tarot}=g.p
  const econ=tarot==='sun'||tarot==='death',world=tarot==='world'
  const high=b.level===3,advanced=b.level>1
  const sight=o.threat<10
  const attack=rows.reduce((n,r)=>n+Number(r.flag&&r.fire>0),0)
  const focus=rows.map(r=>priority(g,r))
  const danger=rows.some(r=>r.cart>=0&&r.danger>.5&&r.first<4.3)
  const grow=high?(b.plan?.grow??(tarot==='sun'?8:age<90?7:6)):Math.min(10,Math.max(4,(world?8:7)-Math.floor(age/150)))
  const coffee=deck.includes('coffee'),nowBean=coffee&&g.p.cd.coffee<=g.tick+10
  const waiting=high&&coffee&&o.plants.some(u=>u.asleep&&!u.waking&&u.key==='scaredy')
  const bean=coffee?Math.max(0,price(g,'p','coffee')-(tarot==='sun'?SUN_DISCOUNT:0)):0
  const advance=econ||o.horde.length>9||farms>=5
  for(const id of deck){
    const a=C[id],cost=price(g,'p',id)
    if(g.p.cd[id]>g.tick+(advanced?120:0)||g.sudden&&a.producer)continue
    const sleep=a.mushroom&&!a.requires&&!promotedAwake(id,g.p.levels[id])
    if(sleep&&!['sunshroom','puff'].includes(id)&&(!coffee||!nowBean||cost+price(g,'p','coffee')>money+15))continue
    // Don't start a second sleeping attacker with the only bean already
    // committed. Sun's post-play discount applies before the second payment.
    if(high&&sleep&&id==='scaredy'&&(waiting||cost+bean>money))continue
    if(id==='coffee'){
      for(const u of o.plants)if(u.asleep&&!u.waking){
        const r=rows[u.y]
        const score=high&&u.key==='sunshroom'?r.first>u.x+2&&farms<grow?153:tarot==='sun'?79:24:
          high&&u.key==='puff'&&tarot!=='sun'&&money<125?12:['freeze','doom','hypno'].includes(u.key)?245:u.key==='sunshroom'?
          r.first>u.x+2&&farms<grow?97:tarot==='sun'?72:31:u.key==='puff'?r.first<u.x+4?73:25:154
        put(score,id,[u.x],u.y)
      }
      continue
    }
    if(id==='snap'&&high){crossfire(g,o,put);continue}
    if(id==='blover'&&high){gustValue(g,o,put);continue}
    if(sweep.includes(id)){explosive(g,o,id,put);continue}
    if(a.requires){
      for(const v of o.plants)if(v.key===a.requires){
        const r=rows[v.y]
        if(a.mushroom&&v.asleep&&(!coffee||!nowBean||cost+bean>money))continue
        let score=79+(r.flag?16:0)+Math.min(40,r.danger*22)
        if(id==='twin')score=age<SUDDEN/HZ-100&&farms<=7&&r.first>3?84:22
        if(id==='rock')score=51+r.mobs.length*28
        if(id==='gloom'&&v.x<2)score-=15
        if(id==='gatling'&&r.torch>v.x)score+=29
        if(id==='electric')score+=r.mobs.length>1?17:0
        put(score,id,[v.x],v.y)
      }
      continue
    }
    for(const r of rows){
      const {y,first,lead,flag,cart,danger:alert,eta,open}=r
      const max=front(g,'p',y,id)-1
      const safe=first>3.6||r.shield>0,spots=back.filter(x=>x<first-.24)
      const at=Math.min(max,Math.floor(Math.min(first,r.contact)+.14)),body=[at,at-1,at-2,at-3,at-4,at-5].filter(v=>v>=0)
      const crisis=cart<0?0:Math.min(108,alert*23)+(open&&eta<=9?54:0)
      const group=rows.filter(a=>Math.abs(a.y-y)<=1)
      const highValue=lead&&(C[lead.key].cost>=100||lead.hp>=750||lead.key==='paper'&&lead.lost)
      if(id==='sun'||id==='bloom'){
        if(!safe||age>SUDDEN/HZ-27||id==='sun'&&farms>=grow+1&&tarot!=='sun')continue
        const firstFarm=farms<4
        let sc=id==='bloom'?115:farms<3?124:firstFarm?100:farms<grow?75:tarot==='sun'?62:31
        if(attack===0&&age>4&&!firstFarm)sc-=22
        if(advanced&&tarot==='sun')sc+=8
        if(danger&&!firstFarm)sc-=18
        sc-=r.farms*5+(lead?13:0)
        if(!flag)sc+=4
        if(high){
          if(id==='bloom')sc=age<SUDDEN/HZ-70?194:125
          else if(farms<grow){
            const q=b.plan?.farm??1
            sc=(farms<5?142:farms<7?114:84)+q*7-r.farms*9-(lead?32:0)-Math.max(0,r.p.length-2)*14
            if(deck.includes('sunshroom')&&(coffee||g.p.levels.sunshroom))sc-=farms>=4?17:0
            if(age>155)sc-=24
            if(advanced&&tarot==='sun')sc+=14
          }
          if(sight&&money<150)sc-=47
          if(id==='sun'&&farms>=grow)sc-=45
          if(id==='sun'&&tarot!=='sun'&&farms>=(b.plan?.start??6)&&age<85)sc-=24
        }
        put(sc,id,high?[1,2,0,3,4,5]:back,y)
      }else if(id==='sunshroom'||id==='puff'){
        if(lead&&(r.toss||!(lead.air||lead.burrow))&&!r.trap&&first<6.8&&cart>=0&&!r.wallAhead){
          let v=55+crisis+Math.max(0,4-first)*6
          if(econ)v+=23
          if(highValue&&first<3)v+=12
          const frontBody=Math.min(at,Math.floor(r.contact+.14))
          if(open&&r.contact<1&&eta<6)v+=96
          put(v,id,body.filter(x=>x<=frontBody),y)
        }
        if(id==='sunshroom'&&safe&&farms<grow&&(!sleep||nowBean)&&!sight)put((high?(sleep&&deck.includes('scaredy')&&!g.p.levels.scaredy?81:164):80)-r.farms*5,id,second,y)
        if(tarot==='sun'||tarot==='tower'||tarot==='death'){
          put((tarot==='sun'?93:70)-(r.p.length>4?50:0),id,[4,5,3,2],y)
        }
      }else if(id==='gravebuster'){
        for(const v of r.graves)if(!v.dukeGrave){
          const busy=r.mobs.some(u=>Math.abs(u.x-v.x)<1.8)
          put(63+(flag?16:0)+(r.fire?26:0)+(o.graves<4?17:0)-(busy?26:0),id,[v.x],y)
        }
      }else if(id==='iceberg'){
        if(!lead||!iceEligible(g,lead)||lead.stun>g.tick||lead.laneShift?.until>g.tick||lead.retreat||lead.reverse)continue
        if(first>max+1.3||first<-.39||cart<0&&!open)continue
        const freeze=Math.min(max,Math.max(0,Math.round(first)))
        if(r.p.some(q=>q.key===id&&Math.abs(q.x-first)<1.25))continue
        const leverage=lead.key==='explorer'&&lead.charge?82:highValue?31:8
        const payoff=Math.min(life(g,lead),r.fire*10)
        put(56+leverage+Math.min(54,payoff/5)+crisis+(first<2?36:0),id,[freeze,freeze-1].filter(x=>x>=0),y)
      }else if(id==='sunbean'){
        if(!lead||!mobile(lead)||lead.air||leaps(lead)||crush(lead)||lead.charge||lead.bomb||lead.stun>g.tick||
          first<.5||first>max+1.65||!r.fire||C[lead.key].vehicle||lead.biting)continue
        // Do not feed a cheap or dying walker and count 200 immediately.
        const cell=Math.min(max,Math.floor(first+.14))
        const incoming=Math.max(0,(first-cell-.46)/Math.max(.06,pace(g,lead)))*r.fire
        const value=Math.min(200,Math.floor(Math.max(0,beanCapacity(lead)-incoming)/20)*5-(lead.beanLeft||0))
        if(value>cost+15&&alert<4)put(31+(value-cost)*.52+Math.min(27,r.fire*.9),id,[cell],y)
      }else if(id==='nut'||id==='endurian'||id==='guardnut'||id==='tall'||id==='garlic'||id==='pumpkin'){
        if(!lead||cart<0||lead.air&&id!=='tall'||high&&first<-.18||crush(lead)&&id!=='pumpkin'&&first>1.7||leaps(lead)&&id!=='tall'&&!open)continue
        const shield=r.walls&&eta>8?43:0
        let sc=41+crisis+(first<3?22:0)+(r.guns.length?16:0)+(highValue?13:0)-shield
        if(id==='endurian')sc+=lead.key==='ladder'&&!lead.lost?-62:Math.min(45,12+r.mobs.length*8)
        if(lead.air||leaps(lead)&&id==='tall')sc+=21
        if(id==='garlic'&&(y===0||y===4)&&!rows[y?3:1].open)sc+=20
        if(id==='pumpkin'){
          for(const v of r.p)if(!v.shell&&v.x<first+.38&&v.x>first-3)put(sc+(C[v.key].line?18:0),id,[v.x],y)
        }
        if(!r.trap)put(sc,id,body,y)
      }else if(id==='mine'||id==='hypno'||id==='squash'||id==='bite'||id==='spike'){
        if(!lead||cart<0||lead.air||r.trap&&r.mobs.length===1)continue
        if(id==='spike'){
          put(C[lead.key].vehicle?157:40+crisis*.45,id,body,y)
        }else if(id==='mine'){
          if(leaps(lead)||lead.hover)continue
          const m=high&&approach(g,r)
          const x=m?mineLimit(g,r,m):Math.floor(first-(C[lead.key].speed||.2)*15.6-.3)
          if(x>=0)put(45+crisis*.48+(highValue?18:0),id,[x,x-1,x-2].filter(k=>k>=0),y)
        }else {
          if(id==='bite'&&C[lead.key].heavy||id==='hypno'&&(crush(lead)||first<1))continue
          let sc=44+crisis+(first<4?14:0)+(highValue?26:0)+(r.mobs.length>1&&id==='squash'?18:0)
          if(first>max+1.1)sc-=32
          put(sc,id,id==='hypno'?body.filter(x=>x<first-1.3):body,y)
        }
      }else if(id==='torch'){
        const guns=r.guns.filter(v=>['pea','repeat','three','gatling'].includes(v.key))
        if(guns.length&&r.torch<0)put(62+guns.length*18+crisis*.5,id,spots.filter(x=>x>Math.max(...guns.map(v=>v.x))),y)
      }else if(id==='umbrella'||id==='plantern'||id==='magnet'){
        const core=group.flatMap(v=>v.p.filter(u=>C[u.key].cost>=100||C[u.key].line))
        if(id==='magnet'){
          const count=group.reduce((n,v)=>n+v.mobs.filter(u=>C[u.key].metal&&!u.lost).length,0)
          if(count)put(58+count*25+crisis*.5,id,[3,4,2,1],y)
        }else if(core.length&&!group.some(r=>r.p.some(v=>v.key===id))){
          const risk=oneOf(g.z.deck,['flyer','bungee','hazeFlag','catapult'])
          for(const x of spots)put(26+sum(core,u=>Math.abs(u.x-x)<=1?21:0)+(risk&&id==='umbrella'?38:0),id,[x],y)
        }
      }else if(a.line||id==='fume'){
        const multi=filesFor(id,g.p.levels[id])>1
        if(!flag&&!lead&&!multi||!spots.length&&!(high&&flag&&first<3.7))continue
        const value=firingValue(id,r,g.p.levels[id])
        let sc=50+value+focus[y]+Math.min(crisis,49)
        if(!flag&&!lead)sc-=40
        if(lead&&first<=1.4&&id!=='magic')sc-=48
        if(lead&&(C[lead.key].screen||lead.air)&&a.antiAir)sc+=18
        if(scout[id].upgrades.some(k=>deck.includes(k)))sc+=5
        if(sleep)sc-=6
        if(multi){
          sc=38+value+sum(group,v=>(v.flag?17:0)+Math.max(0,priority(g,v))*.4+
            Math.min(14,v.danger*8)+(v.mobs.length?7:0)-Math.min(7,v.fire/4))
          if(group.length<3)sc-=15
        }
        if(!advance&&age<23&&cost>100&&attack===0)sc-=4
        if(high){
          if(g.p.levels[id])sc+=38
          if(r.cart&&r.lead&&r.eta<10&&r.guard<10)sc-=29
          if(!r.cart&&r.lead&&lead.x<3&&crisis>20)sc-=24
          if(multi){
            if(y===2)sc+=12
            if(y===0||y===4)sc-=40
            if(group.length===3)sc+=Math.min(19,value)
          }
          if(id==='scaredy')sc+=34
          if(id==='melon'&&g.p.levels.melon)sc+=62
          if(lead?.air&&a.antiAir&&r.open)sc+=68
          if(r.flag&&!r.fire&&r.load<230)sc+=19
          if(r.flag&&r.finish<7&&r.fire&&r.load===0)sc-=36
          if(!flag&&r.cart&&!r.danger)sc-=34
          sc+=b.plan?.bonus?.[id]||0
        }
        const xList=id==='fume'?[5]:r.p.some(u=>C[u.key].line)?spots:back.filter(x=>x<first-.24)
        put(sc,id,xList,y)
        // A spent row can still take a target. Shoot from behind a passing
        // attacker when there is a mower left or the final target is exposed.
        if(high&&flag&&(!r.graves.length||g.p.stat.broken>=2)&&first<3.7&&(cart||g.p.stat.broken>=2)&&a.line&&
           id!=='magic'&&(!sleep||id==='scaredy')&&!r.mobs.some(v=>v.x>=max-(id==='scaredy'?1.6:.4))){
          const soon=timeToBreak(id,flag+r.solid,!!r.solid,g.p.levels[id])+(sleep?COFFEE_TICKS/HZ:0)
          if(cart||soon+1<r.eta)put(89+(g.p.stat.broken>=2?82:21)+Math.max(0,18-soon)*2,id,[max],y)
        }
      }else if(lead||group.some(a=>a.mobs.length)){
        put(31+crisis*.8+sum(group,v=>v.mobs.length*9),id,body.filter(x=>x<first-.36&&x<=4),y)
      }
    }
  }
}
