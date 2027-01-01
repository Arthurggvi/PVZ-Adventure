import {CARDS as C,others,COLS,ROWS,TICK_RATE as HZ} from '../shared/cards.js'
import {attackable,byId} from '../shared/field.js'
import {coversLane} from '../shared/lanes.js'
import {veteran} from './veteran.js'
import {promotionContext,promotionValue,recurring} from './promotion-value.js'
import {hardTime} from '../shared/promotion-control.js'
import {bishopRay,knightRing,canBind,TALENTS,starsFor,skillArea,power,available,mobile,movesFor,canSwap,ROOK,KNIGHT,QUEEN,BISHOP,KING,PAWN} from '../shared/chess.js'
import {life,pace,fire} from './board.js'
import {clamp,sum} from './random.js'
import {leapSet} from './timing.js'
import {impactCell,incomingHold} from './interpose.js'
import {immune} from '../shared/promotion-damage.js'

function worth(g,s,o,u){
  const d=C[u.key],r=o.rows[u.y]
  let v=30+Math.min(105,d.cost*.41)+(d.requires?36:0)
  if(u.echo)v*=.45
  if(s==='z'){
    if(d.line)v+=30+r.pressure*24
    if(r.open&&r.lead&&u.x<=r.lead.x+.36)v+=54
    if(u.asleep)v*=.6
  }else {
    if(r.open&&r.lead&&r.eta<14)v+=68
    if(r.flag&&r.fire>0)v+=22
    if(u.key==='grave')v+=r.fire?28:-8
    if(u.retreat||u.reverse)v*=.25
  }
  return v
}
// Score each projected victim once, then look up only the destinations
// returned by the referee. The bishop reflects at landing. A knight's
// eight neighbours are independent of its L-shaped follow-up targets.
function controlGrid(g,s,o,enemies,star,sign,advanced){
  const knight=sign===KNIGHT,wind=TALENTS[sign].wind,impact=g.tick+wind
  const duration=knight?HZ:power(sign,star.tier)*HZ
  const effect=new Float64Array(COLS*ROWS),future={tick:impact}
  const forks=knight&&advanced?new Uint16Array(effect.length):null
  const cut=forks&&new Float64Array(effect.length)
  for(const u of enemies){
    const {x,y}=impactCell(g,u,advanced?impact:g.tick)
    // Disarm and follow-up use their own rules, even against a unit
    // with no stun budget. A producer may initiate the fork as well.
    if(forks&&!C[u.key].economy&&!immune(g,u)){
      const strike=worth(g,s,o,u)*Math.min(1,(300+150*star.tier)/life(g,u))
      for(let dx=-2;dx<=2;dx++){
        const i=x+dx
        if(!dx||i<0||i>=COLS)continue
        const dy=3-Math.abs(dx)
        for(let j=y-dy;j<=y+dy;j+=2*dy){
          if(j<0||j>=ROWS)continue
          const cell=j*COLS+i
          forks[cell]++
          cut[cell]=Math.max(cut[cell],strike)
        }
      }
    }
    if(!canBind(g,u,impact)||u.asleep&&!u.waking)continue
    const ticks=hardTime(future,{...u},duration)
    const extra=ticks-Math.max(0,(u.stun||0)-impact)
    if(extra<=0)continue
    const r=o.rows[y],d=C[u.key]
    let weight=worth(g,s,o,u)
    if(s==='p'){
      if(r.open&&r.eta<ticks/HZ+6)weight+=62
      if(!r.open&&!r.fire&&!r.p.length)weight*=.46
    }else{
      if(d.wall&&!d.line&&!d.producer)weight*=.09
      else if(d.line&&r.fire&&r.flag&&r.finish<ticks/HZ+3)weight+=64
      else if(d.producer&&!d.line)weight*=.68
    }
    const threat=g[u.side].cast
    if(threat?.uid===u.uid&&threat.end>impact&&threat.sign!==KING)weight+=103
    if(knight){
      // A short stun is most valuable immediately before contact or a cast.
      const score=weight*(extra/HZ)*(u.uid===threat?.uid&&threat.end>impact ? .84 : .24)
      for(let j=Math.max(0,y-1);j<=Math.min(ROWS-1,y+1);j++)
        for(let i=Math.max(0,x-1);i<=Math.min(COLS-1,x+1);i++)
          if(knightRing(i,j,x,y))effect[j*COLS+i]+=score
    }else effect[y*COLS+x]+=weight*Math.min(1,extra/(10*HZ))
  }
  if(forks)for(let cell=0;cell<forks.length;cell++){
    const n=forks[cell]
    if(n)effect[cell]+=n*9+(n>=2?cut[cell]:0)
  }
  return (u,x,y)=>{
    if(knight)return effect[y*COLS+x]
    let hit=0
    for(const q of bishopRay(Math.round(u.x),u.y,x,y))hit+=effect[q.y*COLS+q.x]
    return hit>0?hit*.93+21:0
  }
}
function choices(g,s,o,b,submit){
  const team=g[s],star=starsFor(g,s),plant=s==='p',advanced=b.level>1
  const mine=g.units.filter(u=>u.hp>0&&u.side===s)
  const enemies=g.units.filter(u=>u.side!==s&&attackable(g,u,'air'))
  const multiple=team.tarot==='star'
  const expiry=star.next-g.tick
  const save=multiple?24:expiry<=42?28:expiry<140?48:78
  const add=(v,cmd)=>{
    if(v<save||v<1)return
    submit(v+(multiple?41:10)+(expiry<48?45:0),{kind:'skill',wave:star.wave,...cmd})
  }
  if(team.strike&&!team.cast&&byId(g,team.strike.uid)?.side===s){
    for(const v of enemies)if(team.strike.targets.includes(v.uid))add(230+worth(g,s,o,v),{follow:'strike',uid:v.uid,at:team.strike.at})
  }
  if(team.return&&!team.cast&&advanced){
    const {uid,echo,at}=team.return,a=byId(g,uid),v=byId(g,echo)
    if(a&&v&&v.side===s&&v.echo&&v.expires>g.tick&&mobile(g,a,s,QUEEN)&&
      [a,v].every(q=>!(q.travel>g.tick||q.warpUntil>g.tick||q.air||q.burrow||q.jump||q.stone||q.slide||q.laneShift?.until>g.tick||
        q.x<0||q.x>COLS-.5))){
      const here=o.rows[a.y],there=o.rows[v.y]
      if(plant&&there.flag&&!here.flag&&fire(g,a)||!plant&&there.open&&!here.open&&v.x<4)
        submit(122,{kind:'skill',follow:'return',at})
    }
  }
  for(const sign of star.face){
    if(!available(g,s,sign))continue
    const control=(sign===BISHOP||sign===KNIGHT)&&enemies.length?
      controlGrid(g,s,o,enemies,star,sign,advanced):null
    if(sign===PAWN){
      const promotion=promotionContext(g,s,o)
      for(const key of team.deck){
        // Only an exclusive choice trades away the other powers in this wave.
        const dividend=!multiple&&b.level===3&&!b.plan?.train?
          (s==='p'?recurring(g,s,o,promotion,key):veteran(g,o,promotion,key)):0
        const expected=promotionValue(g,s,o,promotion,key)+dividend
        if(expected>0)add(expected,{sign,key})
      }
      continue
    }
    for(const u of mine){
      if(!mobile(g,u,s,sign)||u.travel>g.tick)continue
      const r=o.rows[u.y],uid=u.uid,d=C[u.key]
      if(sign===ROOK){
        const dir=plant?1:-1
        const targets=enemies.filter(v=>coversLane(v,u.y)&&(v.x-u.x)*dir>=-.34)
        targets.sort((a,b)=>(a.x-b.x)*dir||a.uid-b.uid)
        let hit=0,left=power(ROOK,star.tier)
        for(const v of targets){
          const hp=life(g,v)
          hit+=Math.min(1,left/hp)*worth(g,s,o,v)
          left-=hp
          if(left<=0)break
        }
        if(hit>0){
          // Removing the last cover opens a firing window on the third target.
          const hp=power(ROOK,star.tier),dt=r.flag/Math.max(1,r.fire)
          if(b.level===3&&plant&&r.flag&&r.fire&&r.load<=hp&&r.guns.length){
            hit+=(g.p.stat.broken>=2?143:37)*clamp((16-dt)/12,.2,1)
          }
          if(b.level===3&&!plant&&r.open&&r.eta<13&&u.x<r.first+2.4&&r.shield<=hp)hit+=47
          add(hit+(r.open?19:0)+(plant&&r.flag&&r.fire?22:0),{sign,uid})
        }
      }else if(sign===KING){
        let net=0
        for(const a of mine)if(skillArea(KING,u.x,u.y,a.x,a.y)){
          const row=o.rows[a.y]
          if(a.stun>g.tick||a.disarmUntil>g.tick)net+=40+clamp(((a.stun||0)-g.tick)/HZ*8,0,96)
          if(a.slow>g.tick)net+=11
          if(plant?row.first<a.x+1.8:row.fire>0)net+=row.open?35:21
          const q=g[others(s)].cast
          if(q?.sign===ROOK&&q.y===a.y)net+=49
          if(q&&incomingHold(g,q,a))
            net+=q.end<g.tick+TALENTS[KING].wind?93:-41
        }
        // Before the enemy plays the first area attack, preserve the option
        // of a guard centred on a quiet but economically important cross.
        if(plant&&b.level===3&&g.z.tarot==='star'&&
          (available(g,'z',BISHOP)||available(g,'z',ROOK))&&mine.length>=3)
          net=Math.max(net,26)
        if(net)add(net,{sign,uid})
        if(!advanced)continue
        for(const v of mine){
          if(v.uid===uid||v.y!==u.y||!canSwap(g,s,u,v))continue
          if(plant&&C[u.key].wall&&u.x<v.x&&C[v.key].line&&r.first<v.x+2||
             !plant&&r.open&&pace(g,u)>.36&&u.x>v.x+1.5)add(net+72,{sign,uid,partner:v.uid})
        }
      }else{
        if(d.economy||d.producer){
          // Moving a producer never grants another income stream. Preserve
          // a critical farm unless its destination actually covers something.
          for(const {x,y} of movesFor(g,s,u,sign)){
            const hit=control?.(u,x,y)||0
            let rescue=0
            if(b.level>=3&&y!==u.y){
              const row=o.rows[y]
              if(plant){
                if(row.open&&row.lead&&!(r.open&&r.lead)&&row.eta>=1&&row.eta<=11&&
                    !row.lead.air&&row.first>=x+.54+pace(g,row.lead)*.9&&!row.lead.charge&&!row.trap)
                  rescue=162+Math.min(34,life(g,u)/15)-row.eta*5
              }else if(row.flag&&row.fire>0&&row.finish<10&&row.finish>1&&
                (!r.flag||r.finish>row.finish+8)&&!u.dukeGrave){
                const delay=life(g,u)/row.fire
                rescue=(g.p.stat.broken>=2?204:83)+Math.min(57,delay*3)-row.finish*4
              }
            }
            if(hit||rescue)add(hit+rescue,{sign,uid,x,y})
          }
          continue
        }
        if(u.key==='barrier'||d.wall&&!r.danger&&!plant)continue
        for(const {x,y} of movesFor(g,s,u,sign)){
          // A public aerial landing mark is already visible before the
          // flyer itself appears. Do not put the queen through that square.
          if(plant&&g.events.some(e=>{
            if(e.kind!=='mark'||e.key!=='flyer'||e.t+26<=g.tick)return false
            if(e.x===x&&e.y===y)return true
            if(sign===KNIGHT)return false
            const dx=x-u.x,dy=y-u.y,tx=e.x-u.x,ty=e.y-u.y
            return dx*ty===dy*tx&&dx*tx+dy*ty>0&&tx*tx+ty*ty<dx*dx+dy*dy
          }))continue
          const row=o.rows[y],echo=sign===QUEEN
          const hit=control?.(u,x,y)||0
          let merit=0
          if(plant){
            const pass=b.level===3&&d.line&&row.flag&&x>=row.first+1.5&&
              !row.graves.length&&!row.mobs.some(v=>v.x>=x-.65)&&u.key!=='magic'&&
              (row.cart===1||g.p.stat.broken>=2&&row.eta>row.flag/Math.max(1,fire(g,u))+2)
            if(x>=row.first-.35&&!pass&&!hit)continue
            if(d.line){
              merit=(row.flag?37:0)+clamp((r.load-row.load)/16,-27,35)+
                (row.flag&&!r.flag?36:0)+Math.min(57,row.danger*13)-(r.open&&r.danger>1?68:0)
              if(echo)merit+=row.flag?21:5
              if(b.level===3&&row.flag){
                const extra=fire(g,u),after=pass?row.flag/extra:(row.flag+row.load)/Math.max(1,row.fire+extra)
                if(pass)merit+=71
                // Leave live fire on the home lane if it is about to score.
                if(!echo&&r.flag&&r.finish<7&&r.finish<after)merit-=85
                if(after<13&&after<row.finish-1&&row.y!==u.y)merit+=(g.p.stat.broken>=2?135:60)*(1-after/21)
                if(u.key==='scaredy'&&row.lead&&Math.abs(row.first-x)<1.38)merit-=80
              }
              if(!r.lead&&row.flag&&r.flag&&y===r.y&&!echo)merit-=40
              if(u.key==='three'||u.key==='apple')merit+=y>0&&y<4?10:-10
            }else if(d.wall)merit=(row.open&&row.eta<12?107:6)-(r.open&&r.eta<10?75:0)
          }else if(row.cart>=0){
            const gain=u.x-x
            merit=gain*18+(row.open?78:0)-(r.open&&!row.open?87:0)+clamp((r.fire-row.fire)*1.2,-22,30)
              +(x<=2.4?20:0)+(echo?21:0)-(row.p.some(v=>v.x<x&&C[v.key].wall)?35:0)
              +(row.open&&x<row.reach?12:0)
            if(vulnerable(u)&&r.cart===1&&row.cart===1&&gain<1.5)merit-=15
            if(b.level===3)merit+=leapSet(g,u,x,y)
          }else continue
          add(merit+hit,{sign,uid,x,y})
        }
      }
    }
  }
}
const vulnerable=u=>C[u.key].hp<800
export function stars(g,s,o,b,submit){
  const m=g[s],plant=s==='p'
  if(m.tarot==='justice'&&m.repair>g.tick){
    for(const r of o.rows){
      if(plant?!r.open:r.flag>0)continue
      const v=plant?r.danger*23:clamp((r.load+150)/(1+r.fire),0,70)
      submit(264+v,{kind:'repair',y:r.y})
    }
  }
  if(m.tarot==='emperor'&&g.tick>=m.capitalAt){
    let val=-Infinity,y=m.capital
    for(const r of o.rows){
      const v=plant?r.danger*10+(r.fire>0&&r.flag?12:0):r.open*65-r.p.length*5-r.fire-r.walls*12+(r.cart===1?18:0)
      if(v>val){y=r.y;val=v}
    }
    if(y!==m.capital&&(plant?val>20:val>0))submit(109,{kind:'capital',y})
  }
  if(m.ability<=g.tick&&!m.cast||m.strike||m.return)choices(g,s,o,b,submit)
}
