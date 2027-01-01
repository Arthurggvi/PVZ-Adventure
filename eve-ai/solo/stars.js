import {CARDS as C,others,COLS,ROWS,TICK_RATE as HZ} from '../shared/cards.js'
import {attackable,byId} from '../shared/field.js'
import {coversLane} from '../shared/lanes.js'
import {promotionContext,promotionValue} from './promotion-value.js'
import {hardTime} from '../shared/promotion-control.js'
import {inVerdict,canBind,TALENTS,starsFor,skillArea,power,available,mobile,movesFor,canSwap,sealed,ROOK,KNIGHT,QUEEN,BISHOP,KING,PAWN} from '../shared/chess.js'
import {life,pace,fire} from './board.js'
import {clamp,sum} from './random.js'
import {leapSet} from './timing.js'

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
function bishop(g,s,o,candidates,enemies,star,advanced){
  const duration=power(BISHOP,star.tier)*HZ,wind=TALENTS[BISHOP].wind,impact=g.tick+wind
  const victims=[],future={tick:impact}
  for(const u of enemies){
    if(!canBind(g,u,impact)||u.asleep&&!u.waking)continue
    // Predict the extra time gained after existing control expires. Query
    // the promotion ledger on a copy, never on the real combatant.
    const ticks=hardTime(future,{...u},duration)
    const extra=ticks-Math.max(0,(u.stun||0)-impact)
    if(extra<=0)continue
    const moving=u.side==='z'&&!(u.travel>g.tick||u.chew||u.hold>g.tick)
    const dt=Math.min(wind,Math.max(0,impact-(u.stun||g.tick)))/HZ
    const dx=moving?pace(g,u)*dt:0
    const r=o.rows[u.y],d=C[u.key]
    let weight=worth(g,s,o,u)
    if(s==='p'){
      if(r.open&&r.eta<ticks/HZ+6)weight+=62
      if(!r.open&&!r.fire&&!r.p.length)weight*=.46
    }else{
      // A held wall is still a wall. A held gun or producer loses cycles.
      if(d.wall&&!d.line&&!d.producer)weight*=.09
      else if(d.line&&r.fire&&r.flag&&r.finish<ticks/HZ+3)weight+=64
      else if(d.producer&&!d.line)weight*=.68
    }
    const score=weight*Math.min(1,extra/(10*HZ))
    if(score>3)victims.push({u,x:clamp(Math.round(u.x-dx),0,COLS-1),score})
  }
  if(!victims.length)return
  const colors=[[],[]]
  for(let y=0;y<ROWS;y++)for(let x=0;x<COLS;x++){
    const hits=[]
    let solo=0
    for(let j=0;j<victims.length;j++){
      const {u,x:xx,score}=victims[j]
      if(advanced?!inVerdict(x,y,xx,u.y):xx!==x||u.y!==y)continue
      hits.push([j,score]);solo+=score
    }
    colors[(x+y)&1].push({x,y,hits,solo})
  }
  const marks=Array(victims.length).fill(0)
  let best=-1,cores=null
  for(const a of colors[0]){
    for(const [i,v] of a.hits)marks[i]=v
    for(const b of colors[1]){
      let net=a.solo
      for(const [i,v] of b.hits)net+=Math.max(0,v-marks[i])
      if(net>best){best=net;cores=[{x:a.x,y:a.y},{x:b.x,y:b.y}]}
    }
    for(const [i] of a.hits)marks[i]=0
  }
  if(best>0)candidates(best*.93+21,{sign:BISHOP,cores})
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
        q.x<0||q.x>COLS-.5||sealed(g,s,Math.round(q.x),q.y)))){
      const here=o.rows[a.y],there=o.rows[v.y]
      if(plant&&there.flag&&!here.flag&&fire(g,a)||!plant&&there.open&&!here.open&&v.x<4)
        submit(122,{kind:'skill',follow:'return',at})
    }
  }
  for(const sign of star.face){
    if(!available(g,s,sign))continue
    if(sign===BISHOP){
      if(enemies.length)bishop(g,s,o,add,enemies,star,advanced)
      continue
    }
    if(sign===PAWN){
      const promotion=promotionContext(g,s,o)
      for(const key of team.deck){
        const expected=promotionValue(g,s,o,promotion,key)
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
          if(q?.sign===BISHOP&&q.cores.some(c=>inVerdict(c.x,c.y,Math.round(a.x),a.y)))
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
        if(b.level===3&&d.economy){
          // Existing farm pieces can still block. Do not assume a queen
          // leaves an income-producing echo (the common rule expressly skips it).
          for(const {x,y} of movesFor(g,s,u,sign)){
            if(y===u.y)continue
            const row=o.rows[y]
            if(plant){
              if(!row.open||!row.lead||r.open&&r.lead||row.eta<1||row.eta>11||
                  row.lead.air||row.first<x+.54+pace(g,row.lead)*.9||row.lead.charge||row.trap)continue
              add(162+Math.min(34,life(g,u)/15)-row.eta*5,{sign,uid,x,y})
            }else if(row.flag&&row.fire>0&&row.finish<10&&row.finish>1&&
              (!r.flag||r.finish>row.finish+8)&&!u.dukeGrave){
              const delay=life(g,u)/row.fire
              add((g.p.stat.broken>=2?204:83)+Math.min(57,delay*3)-row.finish*4,{sign,uid,x,y})
            }
          }
          continue
        }
        if(d.economy||u.key==='barrier'||d.producer||d.wall&&!r.danger&&!plant)continue
        for(const {x,y} of movesFor(g,s,u,sign)){
          // A public aerial landing mark is already visible before the
          // flyer itself appears. Do not put the queen through that square.
          if(plant&&g.events.some(e=>{
            if(e.kind!=='mark'||e.key!=='flyer'||e.t+26<=g.tick)return false
            if(e.x===x&&e.y===y)return true
            if(sign!==QUEEN)return false
            const dx=x-u.x,dy=y-u.y,tx=e.x-u.x,ty=e.y-u.y
            return dx*ty===dy*tx&&dx*tx+dy*ty>0&&tx*tx+ty*ty<dx*dx+dy*dy
          }))continue
          const row=o.rows[y],echo=sign===QUEEN
          let merit=0
          if(plant){
            const pass=b.level===3&&d.line&&row.flag&&x>=row.first+1.5&&
              !row.graves.length&&!row.mobs.some(v=>v.x>=x-.65)&&u.key!=='magic'&&
              (row.cart===1||g.p.stat.broken>=2&&row.eta>row.flag/Math.max(1,fire(g,u))+2)
            if(x>=row.first-.35&&!pass)continue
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
          if(!echo&&advanced){
            let n=0,cut=0
            for(const v of enemies)if(!C[v.key].economy&&Math.abs((Math.round(v.x)-x)*(v.y-y))===2){
              n++;cut=Math.max(cut,worth(g,s,o,v)*Math.min(1,(300+150*star.tier)/life(g,v)))
            }
            merit+=n*9+(n>=2?cut:0)
          }
          add(merit,{sign,uid,x,y})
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
