import {CARDS as C,BASE,ROWS,TICK_RATE as H,GOAL,SUDDEN} from '../shared/cards.js'
import {price,SUN_DISCOUNT} from '../shared/tarot.js'
import {byId,attackable} from '../shared/field.js'
import {doorway} from '../shared/mowers.js'
import {available,starsFor,power,skillPrice,starGap,TALENTS,BISHOP,KNIGHT,QUEEN,KING,relocates,movesFor,canSwap} from '../shared/chess.js'
import {runner} from './open-pressure.js'
import {scout} from './scouting.js'
import {clamp} from './random.js'
import {funds} from './finance.js'
import {streamValue} from './harvest.js'
import {life,pace,contactTrap,fire,bypass,crush} from './board.js'

const sat=x=>clamp(x,0,1)
const cycle=C[BASE.z].cd
const stake=C[BASE.z].cost

// Avoid putting two walkers in the same mower's path while both are alive.
// A failing objective still takes priority over the second point of contact.
function splitMarch(g,o,b,list){
  if(o.holes||o.age>4*cycle||g.p.stat.broken>=GOAL-1||o.finish<5)return
  const marches=b.pace?.combat??Object.entries(g.z.stat.byCard).reduce((n,[k,q])=>n+(runner(k)?q:0),0)
  if(marches>1)return
  const live=o.rows.filter(r=>r.lead)
  const groups=new Map()
  for(const a of list){
    const c=a.cmd
    if(c.kind!=='play'||!runner(c.id)||C[c.id].boss||a.score<35)continue
    const r=o.rows[c.y],d=C[c.id],v=scout[c.id]
    const travel=Math.max(0,(d.edge?8.94:c.x)-Math.max(.4,r.reach+.38))/d.speed
    const killed=sat((d.air?r.air:r.fire)*travel/Math.max(1,v.hp+r.cover))
    const stagger=live.length?Math.min(...live.map(t=>Math.abs(t.y-c.y)))/(ROWS-1):0
    const blocked=r.lead&&r.eta<2.8*cycle&&r.need>.05
    const wall=r.shield&&!v.breach&&!v.flank
    const chance=1-killed
    const wing=Math.abs(c.y/(ROWS-1)-.5)*2
    const urgent=r.fire&&r.flag&&r.finish<1.3*cycle
    const cover=Number(!r.fire&&r.graves.length>0)
    const effort=live.length?1.4*stagger+.35*wing:.9*cover+.4*wing
    const change=stake*(effort*chance-.4*killed-Number(!!wall)-Number(!!blocked)*1.4)*(urgent?.25:1)
    if(!groups.has(c.id))groups.set(c.id,[])
    groups.get(c.id).push({a,change})
  }
  for(const group of groups.values()){
    if(group.length<2)continue
    const offset=Math.max(...group.map(q=>q.a.score))-Math.max(...group.map(q=>q.a.score+q.change))
    for(const {a,change} of group)a.score+=offset+change
  }
}

// Screen actual harvests and hedge against losing the foremost producer.
// Once an objective has enough cover, buy the next income source out of fire.
function coverIncome(g,o,list){
  if(g.sudden||o.threat<13||g.p.stat.broken>=GOAL-1&&o.finish<16||g.spar?.bot==='z'&&g.spar.style==='rush'||
     g.z.strike||g.z.return||o.age<cycle||!list.length)return
  const a=g.z,lv=a.levels.grave||0,bank=price(g,'z','grave')
  const horizon=Math.min(85,SUDDEN/H-o.age),mag=sat((ROWS+3-o.graves)/3)
  const next=Math.max(0,(a.cd.grave-g.tick)/H)
  const arrival=next>0&&next<4?funds(g,'z',next+1).mean:Infinity
  for(const q of list){
    const {id,x,y}=q.cmd,r=o.rows[y]
    if(q.cmd.kind!=='play')continue
    if(id==='grave'){
      const v=streamValue(g,'z',o,{x,y,key:id,price:bank,level:lv,horizon})
      const urgency=r.flag&&r.finish<cycle&&g.p.stat.broken>=1
      const advance=(!r.mobs.length||r.cover<r.fire*4)&&r.fire>0
      const score=stake*(1.5*mag+sat(v.net/stake)-1.3*sat((bank-v.gross)/stake))
      if(!urgency)q.score+=score
      if(r.flag&&advance&&r.fire>=C.pea.damage*H/C.pea.period&&!urgency&&v.net<0)q.score*=.55
      continue
    }
    const d=C[id],card=scout[id],cost=price(g,'z',id)
    if(!cost||r.flag&&r.finish<8||r.open&&r.eta<20||d.enemy&&r.fire>8)continue
    if(next>0&&cost+bank>arrival+(a.tarot==='sun'?SUN_DISCOUNT:0)&&mag>.6&&q.score<220)q.score*=.08
    if(!d.enemy&&!d.edge&&!d.air&&r.graves.length&&r.fire&&r.flag&&r.cover<r.fire*cycle&&card.hp>=r.fire*cycle)
      q.score+=stake*1.7
    if(d.speed&&r.cart===1&&r.lead&&r.eta<23&&r.need>0)q.score-=stake*1.4
  }
}

// Project the actual body on the far side of a move. In particular, a
// cannon behind its intruder may still be breaking a flag but cannot shoot it.
function advanceScore(g,o,cmd,star){
  const {uid,x,y,sign}=cmd,u=byId(g,uid),r=o.rows[y]
  if(!u||r.cart<0||!C[u.key].speed||u.reverse||u.retreat)return 0
  const home=o.rows[u.y],edge=r.open?(15-doorway(u.key))/80:.32
  const speed=pace(g,u)
  if(!speed)return 0
  const shield=sign===KNIGHT?power(KNIGHT,star.tier):0
  const hp=life(g,u)+Math.max(0,shield-(u.shieldEnd>g.tick?u.shield||0:0))
  const walk=(x+edge)/speed
  let pause=0,shot=0,exposure=0,blocked=0
  for(const a of r.p){
    if(a.x>x+.4||a.echo&&a.expires<g.tick+TALENTS[sign].wind)continue
    if(contactTrap(g,a,u,TALENTS[sign].wind/H+(x-a.x)/speed))blocked++
    if(!crush(u)&&!bypass(u,a))pause+=life(g,a)/(C[u.key].haze?145:98)
  }
  for(const a of r.guns){
    if(a.x>x+.35&&a.key!=='magic'&&a.key!=='split')continue
    const time=Math.max(0,(x-a.x)/speed)
    const strength=fire(g,a)
    shot+=strength
    exposure+=strength*(Math.min(walk,time)+Math.min(15,pause))
  }
  const dt=TALENTS[sign].wind/H+walk+Math.min(32,pause)
  const survival=sat((hp-exposure)/(hp*.65))
  const room=sat((cycle*2-dt)/cycle)
  const improves=sat((home.eta-dt)/cycle)
  if(home.open&&home.lead===u&&home.danger>.2&&home.eta<=dt+.4)return -2
  if(!r.open||blocked)return 0
  if((u.key==='jack'||u.key==='parcel')&&pause>0&&!u.lost)return 0
  const cut=cmd.sign===KNIGHT&&o.plants.filter(v=>!C[v.key].economy&&Math.abs((Math.round(v.x)-x)*(v.y-y))===2&&attackable(g,v,'air')).length>1
  const gap=sat((r.eta-dt)/cycle)
  const merit=survival*(room+.3*improves+.3*gap)+.45*Number(cut)+.24*sat(1-shot/25)-.45*Number(!survival)
  return 2.3*merit
}
function enterDoor(g,o,list){
  if(g.z.strike||!o.holes||g.z.cast||!list.length||g.p.stat.broken>=GOAL-1&&o.finish<7)return
  const star=starsFor(g,'z')
  if(!available(g,'z',KNIGHT)&&!available(g,'z',QUEEN)&&!available(g,'z',BISHOP))return
  for(const q of list){
    const {cmd}=q
    if(cmd.kind!=='skill'||cmd.follow||!relocates(cmd.sign))continue
    const route=advanceScore(g,o,cmd,star)
    q.score+=stake*route
    if(route>1)q.breakthrough=true
  }
}

// Project the walk between two separate casts. A lane is only viable
// if the second piece can land from a square the unit will actually reach.
function doubleLeap(g,o,b,list){
  b.vaults=null
  if(!o.holes||g.z.tarot!=='star'||!available(g,'z',KNIGHT)||!available(g,'z',QUEEN)||
      g.z.strike||o.threat<7||g.p.stat.broken>=GOAL-1&&o.finish<9)return
  const star=starsFor(g,'z'),gap=starGap(star),window=star.next-g.tick
  if(window<=gap)return
  const next=skillPrice({...g.z,usedSigns:(g.z.usedSigns||0)|(1<<KNIGHT)})
  if(funds(g,'z',gap/H).mean<skillPrice(g.z)+next)return
  const routes=[]
  for(const a of list){
    const {x,y,uid,sign}=a.cmd
    if(a.cmd.kind!=='skill'||(sign!==KNIGHT&&sign!==QUEEN)||x<3||x>5||o.rows[y].open)continue
    const u=byId(g,uid)
    if(!u||u.x<x+.65||u.reverse||u.retreat||u.echo||u.bomb)continue
    const speed=pace(g,u)
    if(speed<.13||o.rows[u.y].open&&o.rows[u.y].lead===u&&o.rows[u.y].eta<=14)continue
    const follow=sign===KNIGHT?QUEEN:KNIGHT,wind=TALENTS[sign].wind
    const from=x-(gap-wind)/H*speed
    let best=null
    for(let cell=Math.round(from);cell>=3;cell--){
      const wait=Math.max(gap,wind+Math.ceil((x-cell-.45)/speed*H))
      if(wait>=window||wait-gap>H*cycle)break
      const mid=o.rows[y]
      if(mid.p.some(v=>v.x<x&&v.x>cell-.6)||mid.fire*(wait-wind)/H>life(g,u))break
      const start={...u,x:cell,y}
      for(const target of movesFor(g,'z',start,follow)){
        const r=o.rows[target.y]
        if(!r.open||target.x>=cell||target.x>3)continue
        const dt=(target.x+(15-doorway(u.key))/80)/speed+(wait+TALENTS[follow].wind)/H
        const quality=advanceScore(g,o,{...target,uid},star)
        if(dt>3.3*cycle||quality<=1)continue
        const value=quality-.8*(target.x-2)+.32*sat((r.eta-dt)/cycle)-.75*sat((dt-cycle)/cycle)
        if(value>(best?.value??1.4))best={value,target,cell,wait}
      }
    }
    if(!best)continue
    a.score+=stake*Math.min(7,best.value*1.5)
    routes.push({cmd:a.cmd,uid,wave:star.wave,follow,fee:next,via:y,end:best.target,cell:best.cell,
      until:Math.min(star.next,g.tick+best.wait+2*H)})
  }
  b.vaults=routes
}

// A second move is a fresh referee action. Do not assume the projected
// landing survived a block, shove, enemy cast or new deal.
function continueLeap(g,o,b,list){
  const v=b.vault
  if(!v)return
  const s=g.z,t=g.tick,star=starsFor(g,'z'),u=byId(g,v.uid)
  if(!u||u.hp<=0||s.strike||star.wave!==v.wave||t>=v.until||!o.rows[v.end.y].open||
    !s.cast&&u.y!==v.via||s.usedSigns&(1<<v.follow)||g.p.stat.broken>=GOAL-1&&o.finish<8){
    b.vault=null
    return
  }
  if(!s.cast&&s.ability<=t&&Math.round(u.x)<=v.cell){
    const n=list.find(a=>a.cmd.kind==='skill'&&a.cmd.uid===u.uid&&a.cmd.sign===v.follow&&a.cmd.x===v.end.x&&a.cmd.y===v.end.y)
    if(n&&advanceScore(g,o,n.cmd,star)>1){
      n.score+=stake*6
      return
    }
    if(n||s.money>=v.fee)b.vault=null
    return
  }
  for(let i=list.length-1;i>=0;i--){
    const c=list[i].cmd
    if(c.kind==='skill'&&!c.follow||c.kind==='play'&&price(g,'z',c.id)>s.money-v.fee)list.splice(i,1)
  }
}

// A guard centres on the caster's original square, even after a swap.
// Cast from the front so the incoming striker, not the old leader, is warded.
function guardSwap(g,o,list){
  if(!o.holes||g.z.strike||!available(g,'z',KING)||g.p.stat.broken>=GOAL-1&&o.finish<6)return
  const star=starsFor(g,'z')
  for(const r of o.rows){
    if(!r.open||r.mobs.length<2||r.eta<6)continue
    const front=r.mobs.find(u=>u.x>=2&&!u.echo)
    if(!front||front.x>4.5)continue
    let best
    for(const back of r.mobs){
      if(back.x<front.x+.85||!canSwap(g,'z',front,back))continue
      const speed=pace(g,back)
      if(speed<.12)continue
      let dt=TALENTS[KING].wind/H+(front.x+(15-doorway(back.key))/80)/speed
      for(const a of r.p){
        if(a.x>front.x+.4)continue
        if(contactTrap(g,a,back,(front.x-a.x)/speed)){dt=Infinity;break}
        if(!crush(back)&&!bypass(back,a))dt+=life(g,a)/(back.key==='football'?170:100)
      }
      const shell=Math.max(0,power(KING,star.tier)-(back.shieldEnd>g.tick?back.shield||0:0))
      const damage=r.guard*dt
      if(dt>2*cycle||r.eta<dt+1.3||life(g,back)+shell<damage)continue
      if(g.p.stat.broken>=GOAL-1&&o.finish<dt+.5)continue
      const value=sat((r.eta-dt)/cycle)+sat((2*cycle-dt)/cycle)+sat((life(g,back)+shell-damage)/700)
      const score=stake*(2.8+value*2.35)
      if(!best||score>best.score)best={cmd:{kind:'skill',wave:star.wave,sign:KING,uid:front.uid,partner:back.uid},score}
    }
    if(best){
      const same=list.find(a=>a.cmd.sign===KING&&a.cmd.uid===best.cmd.uid&&a.cmd.partner===best.cmd.partner)
      if(same)same.score=Math.max(best.score,same.score)
      else list.push(best)
    }
  }
}

export function surge(g,o,b,list){
  splitMarch(g,o,b,list)
  coverIncome(g,o,list)
  enterDoor(g,o,list)
  doubleLeap(g,o,b,list)
  continueLeap(g,o,b,list)
  guardSwap(g,o,list)
}
