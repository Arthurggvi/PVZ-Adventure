// Present value of planting, harvesting and denying the same square. A farm
// is a stream of payouts, not a counter. The public drop clock gives ranges.
// Never look at an actual producer's hidden cd, cropOffset or at the next roll.
import {BASE,CARDS as C,TICK_RATE as HZ,SUDDEN,others} from '../shared/cards.js'
import {price,SUN_DISCOUNT} from '../shared/tarot.js'
import {scout} from './scouting.js'
import {farm,portfolio,streamValue} from './harvest.js'
export {streamValue} from './harvest.js'
import {COFFEE_TICKS} from '../shared/plant-placement.js'
import {promotedAwake} from '../shared/promotions.js'
import {coverCost} from './intent.js'
import {filesFor} from './output.js'
import {funds} from './finance.js'
import {fire,life,leaps,crush} from './board.js'
import {clamp,sum} from './random.js'

// One set of projections for reserving a counter, saving for the next push
// and planting. Keep the money in flight even when its source is lost.
export function balanceSheet(g,s,o){
  const style=g.spar?.bot===s?g.spar.style:'auto'
  const horizon=clamp(SUDDEN/HZ-o.age+24,27,style==='guard'?110:style==='rush'?75:94)
  const own=portfolio(g,s,o,horizon),their=portfolio(g,others(s),o,horizon)
  const snapshots=new Map()
  const at=dt=>{
    if(!snapshots.has(dt))snapshots.set(dt,funds(g,s,dt,own.value))
    return snapshots.get(dt)
  }
  return {own,their,horizon,style,at}
}
export function timedAnswer(g,s,foe,o){
  return coverCost(g,s,o,foe)?.amount??C[s==='p'?'sun':'grave'].cost
}
function yieldOf(g,s,o,cmd,cap,own){
  const row=o.rows[cmd.y],u=row.cells[cmd.x]
  const coffee=cmd.id==='coffee'&&u?.asleep&&u.key==='sunshroom'
  if(!coffee&&!farm(cmd.id))return null
  const key=coffee?'sunshroom':cmd.id,team=g[s]
  let wait=0,paid=price(g,s,cmd.id)
  if(key==='sunshroom'&&!promotedAwake(key,team.levels[key])){
    if(!coffee&&!team.deck.includes('coffee'))return null
    if(!coffee){
      if(team.cd.coffee>g.tick+5*HZ)return null
      paid+=Math.max(0,price(g,s,'coffee')-(team.tarot==='sun'?SUN_DISCOUNT:0))
    }
    wait=COFFEE_TICKS/HZ+(coffee?0:Math.max(.3,(team.cd.coffee-g.tick)/HZ))
  }
  const v=streamValue(g,s,o,{x:cmd.x,y:cmd.y,key,price:paid,wait,level:team.levels[key]||0,horizon:cap})
  // Twin replaces the underlying plant and restarts its first crop. A
  // nearly-ripe levelled sunflower can be worth more than its replacement.
  if(cmd.id==='twin'&&u){
    const previous=own.value.get(u.uid)
    if(previous){
      v.net-=previous.net
      v.immediate-=previous.immediate
      if(previous.due<=3.5)v.net-=36
    }
  }
  return v
}

// A protected income source is usually cheaper than rebuilding it. Value
// pressure in terms of lost crops, forced protection and newly exposed lanes.
function opportunity(g,s,o,r,cmd,own,their,foe){
  const k=cmd.id,d=C[k]
  if(s==='p'){
    const victim=r.lead&&sum(r.p,u=>{
      const v=own.value.get(u.uid)
      if(!v||v.alive>=31||u.x>r.first+.34)return 0
      return Math.max(0,(u.key==='twin'||u.level>=2?115:64)-v.gross)
    })
    let bonus=0
    if(victim&&r.first>.25&&r.guard*r.eta<r.mass){
      const shield=d.wall&&cmd.x>0&&(!r.lead.air||k==='tall')
      const stops=shield||k==='iceberg'||d.line&&(!r.lead.air||d.antiAir)&&cmd.x<r.first&&r.eta>6
      if(stops)bonus+=clamp(victim*.94,0,98)
    }
    if(!d.line||d.mushroom&&!promotedAwake(k,g.p.levels[k])&&!g.p.deck.includes('coffee'))return bonus
    const dt=d.mushroom&&!promotedAwake(k,g.p.levels[k])?COFFEE_TICKS/HZ:0
    const dps=fire(g,{key:k,x:cmd.x,level:g.p.levels[k]||0})
    if(!dps)return bonus
    const due=Math.min(20,Math.max(.7,(g.z.cd.grave-g.tick)/HZ))
    for(const q of filesFor(k,g.p.levels[k])>1?o.rows.filter(v=>Math.abs(v.y-r.y)<=1):[r]){
      if(!q.flag||q.finish<5)continue
      const clear=(q.flag+q.load)/(q.fire+dps)+dt
      const force=clear<Math.max(17,due+4)&&!q.fire&&q.load<300
      if(force)bonus+=foe.single('grave')<.4?53:31
      else if(q.finish-clear>8&&clear<20)bonus+=22
      const first=q.graves.reduce((v,u)=>!v||u.x<v.x?u:v,null)
      const income=their.value.get(first?.uid)
      if(income&&q.cover<100){
        const kill=(life(g,first)+q.cover)/(q.fire+dps)+dt
        if(kill<income.due+.2)bonus+=Math.min(32,income.gross*.46)
      }
    }
    return Math.min(121,bonus)
  }
  if(!d.speed||d.air||d.enemy||r.cart<0)return 0
  let bonus=0
  if(r.flag&&r.fire&&r.finish<23&&r.graves.length){
    const cash=sum(r.graves,u=>own.value.get(u.uid)?.gross||0)
    if(cash<40&&d.hp>=r.fire*8&&cmd.x<=7)bonus+=29
  }
  if(r.farms&&r.fire<22&&!r.walls){
    const reach=Math.max(0,cmd.x-r.reach-.4)/Math.max(.1,d.speed)
    if(reach*r.fire<d.hp*.9){
      const income=sum(r.p,u=>their.value.get(u.uid)?.gross||0)
      // A distant farm may pay out before a slow marcher gets there.
      // A defender can replace it if the walk lasts an entire crop cycle.
      const lost=reach/(reach+scout.basic.crossing)*clamp(2-o.age/C[BASE.z].cd,0,1)
      bonus+=clamp(income*.23,0,49)*(1-lost)
    }
  }
  return bonus
}
export function manage(g,s,o,b,actions,foe,sheet,plan){
  if(!actions.length||g.sudden||b.plan?.train||b.level!==3||b.side!==s)return
  const plant=s==='p',team=g[s],rival=g[others(s)]
  const {own,their,horizon,style,at}=sheet||balanceSheet(g,s,o)
  const guard=style==='guard',rush=style==='rush'
  const race=plant?o.threat:o.finish
  const brave=plant?o.finish<6&&team.stat.broken>=2:o.threat<7
  const soon=plant?race<=11||o.danger>3:rival.stat.broken>=2&&race<15||race<6
  const critical=plant?o.threat<=7||o.danger>5:rival.stat.broken>=2&&o.finish<9
  const need=timedAnswer(g,s,foe,o)
  const by=clamp(race-2,2,9),future=at(by)
  const ready=team.deck.filter(k=>!C[k].economy&&!C[k].producer&&!C[k].requires&&team.cd[k]<=g.tick+22*HZ)
  const outlay=sum(ready,k=>Math.min(200,price(g,s,k))*Math.min(1,13/C[k].cd))
  const threat=plant?foe.surge:foe.double
  const delta=their.gross-own.gross
  const pressure=plant?o.danger>1.5||threat>1.6:race<12&&o.pressure>.75
  // Expensive hands want more reliable recurring revenue. If the enemy's
  // economy is already ahead, expand on safe lanes or deny their next payout.
  const files=plant?o.rows.filter(r=>r.flag&&r.fire>=8).length:o.rows.filter(r=>r.mobs.length&&r.cart>=0).length
  const defending=plant?o.rows.some(r=>r.lead&&r.farms&&r.eta<18&&r.mass>r.guard*r.eta):o.pressure>1
  const thin=files<Math.max(1,2-(plant?team.stat.broken:0))&&(o.age>=13||own.units>=4)
  const convert=own.flow>=(guard?5:rush?2.6:3.8)&&(thin||defending||own.gross>=their.gross+60)
  const want=clamp(3.65+outlay/245+clamp(delta/105,-1,1.4)+(guard?1:rush?-.84:0)+
    (team.tarot==='sun'?.4:0)-(o.age>155?.6:0),3,8.75)
  const short=want-own.flow,solventShort=short>.5&&team.money<225
  const recover=delta>55||own.flow<2.4
  const build=!critical&&!brave&&!convert&&(solventShort||recover)
  let best=null,bank=0
  for(const a of actions){
    const cmd=a.cmd,k=cmd.id
    if(cmd.kind!=='play')continue
    const v=yieldOf(g,s,o,cmd,horizon,own),r=o.rows[cmd.y],x=cmd.x
    const paid=price(g,s,k),live=r.open&&r.lead&&r.eta<11
    if(k==='bloom'){
      if(!critical&&r.first>x+1.5)a.score+=125
      else if(critical&&team.money-paid<need)a.score-=162
      continue
    }
    if(!v){
      if(a.score>0&&!critical&&!brave){
        a.score+=opportunity(g,s,o,r,cmd,own,their,foe)
        if(convert&&thin){
          if(plant&&C[k].line&&r.flag&&r.fire<9&&!C[k].mushroom)a.score+=54
          if(!plant&&C[k].speed&&!C[k].enemy&&r.fire<14&&!r.walls&&r.cart>=0)a.score+=44
        }
      }
      // Deny revenue about to be collected. Never aim this bonus at a decoy
      // tombstone, a sleeping mushroom or an already collected projectile.
      if(k==='gravebuster'||C[k].enemy){
        const target=plant?r.graves.find(u=>u.x===x):r.cells[x]
        const cash=their.value.get(target?.uid)
        if(cash&&cash.gross>=paid&&(!C[k].enemy||k!=='flyer'))
          a.score+=clamp(cash.gross*.43+(cash.due<6?17:0)+Math.max(0,delta)*.1,0,81)
      }
      if(plant&&C[k].line&&r.flag&&!r.fire&&r.graves.length&&delta>30)a.score+=29
      if(!plant&&C[k].speed&&r.farms>=2&&r.fire<18&&!r.walls)a.score+=Math.min(36,16+delta*.09)
      continue
    }
    const defence=!plant&&r.flag&&r.fire>0&&(r.finish<13||r.pressure>.92)
    if(k==='sunshroom'&&cmd.x>=3&&r.lead)continue
    if(critical&&!defence||live&&plant){
      if(paid&&team.money-paid<need+25)a.score=0
      continue
    }
    if(!defence&&v.net< -6&&paid>=25){
      a.score*=v.gross<paid*.5?.12:.32
      continue
    }
    // A farm costing a critical timing is worth less than the same purchase
    // after a crop. Conversely, do not park cash behind a long card cooldown.
    if(!defence&&paid&&plan&&plan.dt>0&&plan.dt<16){
      const balance=at(plan.dt+.6).mean-paid+(plan.dt>=v.due?v.immediate:0)+(team.tarot==='sun'?SUN_DISCOUNT:0)
      if(balance<plan.cost&&own.flow>=3.6&&(!recover||plan.dt<5)){
        a.score*=.19
        continue
      }
    }
    const tax=r.p.length>3&&plant?28:0
    const reserve=Math.max(0,need+paid-future.mean)
    const risk=(pressure?1.35:.46)*reserve+(soon?48:0)
    const flow=clamp(v.net*1.42+v.immediate*.61,-60,76)
    const expand=clamp(short*17,-38,57)
    const value=71+flow+expand-tax-risk+(recover?15:0)+(guard?18:rush?-26:0)
    if(!defence)a.score=.42*a.score+.58*value
    else if(v.net>0)a.score+=Math.min(35,v.net)
    if(!defence&&!build&&v.net<23&&team.money<170)a.score-=41
    if(!defence&&convert&&paid>0&&team.money<175&&v.immediate<=25)a.score-=thin?72:36
    if(build&&!soon&&v.net>=0&&(!best||a.score>best.score))best=a
  }
  if(!build||soon||pressure&&own.flow>=3.7||rush&&o.age<32)return
  const key=plant?'sun':'grave'
  // Look past a cheap filler about to consume the money for the next farm.
  // Keep a short reserve only. No static farm quota can freeze the player.
  const next=(team.cd[key]-g.tick)/HZ
  if(best&&best.score>=103){
    best.score+=o.age<58&&own.flow<4.5?57:18
    bank=price(g,s,best.cmd.id)
  }else if(next>0&&next<3.8&&short>1&&own.flow<5.25&&
      (plant?o.rows.some(r=>r.p.length<3&&r.first>5):o.rows.some(r=>r.fire<8&&r.graves.length<2))){
    bank=price(g,s,key)
  }
  if(!bank)return
  const arrive=next>0?at(Math.min(next+.5,4)).mean:team.money
  for(const a of actions){
    const c=a.cmd
    if(a===best||c.id===plan?.k||c.kind!=='play'||a.score>290)continue
    const k=c.id,d=C[k],r=o.rows[c.y],cost=price(g,s,k)
    if(!cost||d.economy||d.producer||k==='coffee'||d.requires||cost+bank<=arrive)continue
    if(plant&&(r.lead||d.line&&!o.rows.some(q=>q.fire>0))||!plant&&(r.open||r.finish<12||cost<=25))continue
    if(own.flow<3.4&&team.tarot!=='sun')a.score*=.2
    else a.score-=44
  }
}

// Once a mower is gone, a nominal 20 s approach can already be too short
// to buy a second shooter. Work backwards from contact, wake-up and damage.
// A producer due to pay out later cannot fund an earlier interception.
export function coverGap(g,o,list,sheet){
  if(!o.holes||!list.length||g.p.repair>g.tick)return
  const team=g.p
  const r=o.rows.filter(r=>r.open&&r.lead&&r.need>.06&&r.eta<=26&&r.danger>.3&&(!r.trap||r.mobs.length>1))
    .sort((a,b)=>a.eta-b.eta)[0]
  if(!r||r.lead.air||team.stat.broken>=2&&o.finish+2<r.eta)return
  const target=r.lead
  const blocks=k=>k==='iceberg'||k==='bite'||!crush(target)&&(!leaps(target)||k==='tall')
  const missing=Math.min(r.mass,life(g,target)+Math.min(330,(r.mass-life(g,target))*.34))-
    r.guard*Math.max(0,r.eta-2)*.72
  if(missing<=5)return
  const risk=clamp(1.4-r.eta/35,.55,1.25)
  const steam=team.tarot==='sun'
  const promotion=team.levels
  const delay=team.deck.includes('coffee')?Math.max(COFFEE_TICKS/HZ,(team.cd.coffee-g.tick+COFFEE_TICKS)/HZ):Infinity
  const options=[]
  for(const k of team.deck){
    const d=C[k]
    if(d.producer||d.requires||k==='blover'||k==='gravebuster')continue
    const cd=Math.max(0,(team.cd[k]-g.tick)/HZ)
    const wake=d.mushroom&&!promotedAwake(k,promotion[k])&&k!=='puff'
    const pause=wake?delay:0
    const priceNow=price(g,'p',k)+(wake&&Number.isFinite(pause)?Math.max(0,price(g,'p','coffee')-(steam?SUN_DISCOUNT:0)):0)
    const deadline=r.eta-pause-(d.line?1.6:1.1)
    if(deadline<=cd)continue
    const ash=['pepper','cherry','doom','squash','freeze'].includes(k)
    const block=d.wall||k==='puff'||k==='bite'||k==='iceberg'
    if(!d.line&&!ash&&!block&&k!=='snap')continue
    if(block&&(r.first<-.2||!blocks(k))||k==='bite'&&C[target.key].heavy)continue
    const time=Math.min(deadline,9)
    const fundsBy=sheet.at(time)
    if(priceNow>fundsBy.ceiling||fundsBy.mean+6<priceNow)continue
    const dps=d.line?fire(g,{key:k,x:0,level:promotion[k]||0}):k==='snap'?20.8:0
    const impact=ash?1:block?(k==='iceberg'?.83:d.wall?.92:.54):
      clamp(dps*(deadline-cd)/Math.max(12,missing),0,1.3)
    if(!impact)continue
    // Keep a discounted copy of the response available after playing a
    // different card. Use a safety margin on crops that have not dropped.
    const keep=priceNow-.70*(fundsBy.mean-fundsBy.guaranteed)-(fundsBy.guaranteed-team.money)
    options.push({k,keep,score:impact*108-priceNow*.24-cd*2})
  }
  let best=-Infinity,save=null
  for(const a of list){
    const c=a.cmd,k=c.id
    if(c.kind!=='play')continue
    const d=C[k],q=o.rows[c.y]
    const line=c.y===r.y||Math.abs(c.y-r.y)===1&&(k==='three'||k==='apple'||k==='melon'&&promotion.melon)
    const hot=k==='snap'&&Math.abs(c.y-r.y)<=1&&r.first>=c.x-.06&&r.first<c.x+(promotion.snap?5:3.1)
    const local=c.y===r.y&&c.x<=r.first+.39
    if(!(hot||d.line&&line&&c.x<r.first+.15||local&&blocks(k)&&(d.wall||d.trap||k==='iceberg'||k==='puff'||k==='sunshroom')||
        c.y===r.y&&['pepper','squash','cherry','bite','coffee'].includes(k)))continue
    if(d.line&&r.first<.15&&k!=='magic')continue
    if(k==='coffee'&&!q.cells[c.x]?.asleep)continue
    if(!a.score&&d.line&&r.eta<3)continue
    const benefit=hot?148:local&&(d.wall||k==='iceberg')?134:d.line?128:100
    a.score=Math.max(48,a.score)+risk*benefit
    if(a.score>best){best=a.score;save=k}
  }
  const reserve=options.sort((a,b)=>b.score-a.score)[0]
  if(!reserve||reserve.keep<=0||r.eta>17&&save)return
  for(const a of list){
    const c=a.cmd,k=c.id
    if(c.kind!=='play'||k===save||k===reserve.k||!price(g,'p',k)||a.score>=260)continue
    if(k==='bloom'&&r.eta>=5||k==='coffee'||k==='blover'||k==='pepper'||k==='cherry'||k==='freeze')continue
    if(c.y===r.y&&c.x<=r.first+.35&&!C[k].producer)continue
    if(team.money-price(g,'p',k)+(steam?SUN_DISCOUNT:0)<reserve.keep)a.score*=.19
  }
}
