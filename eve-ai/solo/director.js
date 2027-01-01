import {CARDS as C,others,START_FUNDS,TICK_RATE,SUDDEN} from '../shared/cards.js'
import {price} from '../shared/tarot.js'
import {ROOK,BISHOP,KING,PAWN,QUEEN,KNIGHT} from '../shared/chess.js'
import {tendency} from './adapt.js'
import {forecast} from './finance.js'
import {closing} from './race.js'
import {airCover} from './air-cover.js'
import {preserve,cleanseWindow} from './interpose.js'
import {balanceSheet,manage,coverGap} from './economy.js'
import {investment,harvestWindow,firstPurchase} from './investment.js'
import {guidance,lesson} from './guidance.js'
import {clamp,sum} from './random.js'

import {scout} from './scouting.js'
import {filesFor} from './output.js'
import {readPosition,priority,reserve} from './intent.js'

const cash=price
export function arrange(g,s,o,b,list,isReply=false){
  const team=g[s],plant=s==='p'
  const sheet=!isReply&&(b.roll||b.preview)&&!b.plan?.train&&!g.sudden?balanceSheet(g,s,o):null
  const foe=forecast(g,others(s),6,b,sheet?.their.value)
  const intent=readPosition(g,s,o,foe,sheet,b)
  const hold=reserve(g,s,o,b,foe,sheet,intent)
  if(!isReply&&!b.preview)b.intent=intent
  const death=team.tarot==='death',sun=team.tarot==='sun'
  const cutting=g.p.stat.broken>=2
  const weights=b.plan?.policy||lesson(g,s)
  for(const a of list){
    const cmd=a.cmd,k=cmd.id,r=o.rows[cmd.y],d=C[k]
    a.score+=guidance(g,b,cmd,r,k?cash(g,s,k):0,foe,o,weights)+priority(g,s,o,b,foe,intent,cmd)
    if(isReply)a.score+=tendency(g,s,cmd,b)
    if(cmd.kind==='skill'){
      if(cmd.sign===PAWN&&o.threat<8&&plant)a.score-=78
      if(cmd.sign===KING&&(g[others(s)].cast||o.threat<8))a.score+=70
      if(!plant&&r&&r.open&&[KNIGHT,QUEEN].includes(cmd.sign)&&cmd.x<=3)a.score+=109
      if(!plant&&cmd.sign===KING&&foe.ash>.58&&!g.p.cast&&!o.rows.some(r=>r.open&&r.eta<6))
        a.score-=90
      continue
    }
    if(!k||cmd.kind!=='play')continue
    const cost=cash(g,s,k)
    const open=r.open,v=scout[k]
    const answer=v.wall||v.trap||v.burst
    const live=r.mobs.length>0&&r.cart>=0
    const kill=plant?cutting&&r.flag&&(d.line||k==='gravebuster'):open&&v.mobile&&(v.tempo>.38||v.flank||v.crossing<18)
    if(plant){
      const urgent=open&&live&&r.eta<13&&r.danger>.1
      if(k==='tall'&&foe.single('balloon')>.54&&!r.lead?.air&&!urgent)a.score-=89
      if(k==='blover'){
        const sky=o.horde.filter(u=>u.air||C[u.key].hover)
        if(sky.some(u=>u.air&&u.x>=5.2))a.score+=45
        if(sky.some(u=>o.rows[u.y].open))a.score+=67
      }
      if(answer||k==='puff'||k==='sunshroom'&&cmd.x>2){
        if(urgent)a.score+=Math.min(125,40+foe.surge*21)
        if(r.cart===1&&cost>0&&r.fire<10&&r.p.length<3&&r.eta>0&&r.fire===0)a.score-=47
        if(foe.breach&&d.wall&&!urgent)a.score-=16*foe.breach
      }
      if(k==='coffee'&&C[r.cells[cmd.x]?.key]?.line)a.score+=34
      // Buy a three-row coverage point before putting another sleeping
      // decoy on the same edge. Maintain at least one real ranged attacker.
      if(k==='snap'){
        const reaches=o.rows.filter(q=>Math.abs(q.y-r.y)<=1)
        const exposed=reaches.some(q=>q.open&&q.mobs.some(u=>u.x>cmd.x-.18))
        const built=o.plants.filter(u=>u.key==='snap')
        if(o.farms<=3&&o.age<22&&!exposed)a.score-=44
        if(!o.rows.some(q=>q.fire)&&!exposed)a.score-=53
        if(exposed)a.score+=53
        if(built.length>=3&&!exposed&&!r.mobs.length)a.score-=45
      }
      if(k==='bloom'&&o.age<SUDDEN/TICK_RATE-100&&!urgent)a.score+=72
      if(v.burst&&k!=='blover'&&!d.mushroom&&d.cd>=45&&!urgent&&!open&&r.mobs.length<=1&&r.eta>5&&!r.lead?.air){
        // A 60 second answer should not be spent on an isolated mover that
        // the mower or the existing battery will stop before it earns value.
        const protectedValue=sum(r.p,u=>scout[u.key]?.setup??C[u.key].cost)
        if(protectedValue<125&&o.holes||r.guard*r.eta>r.mass*1.4||!r.mobs.length)a.score-=127
      }
      if(k==='iceberg'&&r.first>4&&r.cart&&!r.fire&&r.mobs.length===1)a.score-=43
      if(d.mushroom&&!cost&&cmd.x>=3){
        if(r.cart&&r.first>5&&cmd.x>=3&&!sun&&!r.mobs.length&&r.p.length>=3)a.score-=66
      }
      if(d.mushroom&&d.cost===0){
        if(sun)a.score+=50
        if(death&&live)a.score+=84
      }
      if(k==='puff'&&team.levels.puff)a.score+=24
      // An empty lane can absorb exactly one attacker. Do not pay twice
      // (wall plus clear) for a mover the lawnmower is already taking.
      if(answer&&r.cart===1&&!r.guns.length&&r.p.length<=1&&r.mobs.length<=1&&k!=='blover')a.score-=42
      if(d.wall&&r.open&&r.eta>16&&r.guard<1&&r.p.length===0&&o.threat<10)a.score-=66
      if(k==='freeze'&&o.horde.length>=o.graves+3&&foe.ash<1)a.score+=41
      if(d.line&&r.flag){
        if(r.load<=200)a.score+=12
        if(kill)a.score+=28
        if(!r.p.some(v=>v.key==='umbrella')){
          const grab=foe.max(['flyer','bungee'])
          if(grab>0&&cost>=100)a.score-=grab*(18+foe.push*22+Math.min(40,(cost-100)*.36))
          if(grab>0&&cost<=75&&!r.guns.length)a.score+=grab*12
        }
        if(filesFor(k,g.p.levels[k])>1)a.score+=10
        if(k==='citron'&&team.levels.citron)a.score+=45
      }
      if(open&&!urgent&&r.first>7&&foe.surge>1.65){
        if(k==='sun')a.score-=34
        if(d.line&&r.fire<12)a.score+=16
      }
    }else{
      const threatened=r.flag&&r.finish<12
      if(kill){
        a.score+=47+clamp(48-r.fire,0,30)-foe.stand*6
        if(foe.guard===0&&foe.ash===0)a.score+=65
        if(d.air&&foe.single('blover')>0)a.score-=72
      }
      if(d.air)a.score-=foe.single('blover')*54
      if(foe.stand>1.8&&r.mobs.length&&cost>80&&!kill&&!threatened)a.score-=46
      if(k==='grave'&&r.flag&&r.fire>0)a.score+=foe.double*24+(threatened?32:0)
      if(v.wave&&death)a.score+=Math.min(85,v.wave*10)
      if(cost<=25&&foe.ash>0&&open)a.score+=32
      if(d.enemy){
        if(threatened||cutting&&r.fire>3)a.score+=57
        if(k==='flyer'&&C[r.cells[cmd.x]?.key]?.cost>=125)a.score+=55
      }
      if(sun&&cost<=25)a.score+=34
      if(r.cart===1&&!live&&r.p.length===0&&v.mobile&&(v.tempo>.38||v.flank||v.crossing<18))a.score+=27
      if(foe.beam&&r.mobs.length&&!threatened)a.score-=23
    }
    if(!hold||!cost)continue
    if(k===hold.id)a.score+=hold.power>126?22:14
    else if(!kill&&team.money-cost<hold.price&&a.score<hold.power+13&&team.money<hold.price+80){
      const mustHold=hold.critical&&b.plan?.reserve!==false&&intent.alert>.55
      if(mustHold&&!answer&&!d.enemy&&!v.blocker&&k!=='coffee'&&intent.lanes[r.y].risk<.25&&!urgentDefence(g,r))a.score=0
      else a.score-=Math.max(15,(hold.power+35-a.score)*.9)
    }
  }
  const plan=!isReply&&investment(g,s,o,b,list,foe,sheet,intent)
  if(plant&&!sun&&!isReply)reserveGrowth(g,o,list,cutting,intent)
  if(plant&&cutting&&!isReply)closing(g,o,foe,list)
  if(sheet)manage(g,s,o,b,list,foe,sheet,plan)
  if(plant&&sheet)harvestWindow(g,o,list,sheet,foe)
  if(sheet&&!plan)firstPurchase(g,s,o,list,sheet,foe)
  if(plant&&sheet&&o.holes)coverGap(g,o,list,sheet)
  if(plant&&!isReply&&o.holes)airCover(g,o,list)
  if(plant&&sheet)preserve(g,o,list,sheet)
  if(!isReply&&b.level===3&&!b.plan?.train)cleanseWindow(g,s,o,list)
  list.sort((a,b)=>b.score-a.score)
  while(list.length&&list[list.length-1].score<35)list.pop()
  return {hold,foe,intent}
}
const urgentDefence=(g,r)=>r.open&&r.danger>=1.5&&r.eta<10

// Against an economy tarot, keep enough for the second half of a pair.
// A ready mower buys time to grow. Exposed doors and finishing shots take precedence.
function reserveGrowth(g,o,list,closing,intent){
  const p=g.p,fast=g.z.tarot==='sun'||g.z.tarot==='death'
  const safe=o.threat>13&&o.danger<4&&!closing&&!g.sudden
  const bean=p.deck.includes('coffee')
  const wake=bean&&o.plants.some(u=>u.asleep&&!u.waking&&C[u.key].line&&o.rows[u.y].first>u.x+.6)
  const files=o.rows.filter(r=>r.flag&&r.fire>=8).length
  const ramp=(fast||intent.develop>.56)&&safe&&intent.alert<.45&&o.farms<Math.min(7,3+files*2)
  const payload=files&&p.deck.some(k=>C[k].line&&C[k].cost>START_FUNDS)
  const bloom=(ramp||safe&&payload)&&p.deck.includes('bloom')&&p.cd.bloom-g.tick<=C.sun.cd*TICK_RATE/2
  const bank=bloom?'bloom':ramp&&p.cd.sun-g.tick<=41?'sun':null
  if(!wake&&!bank)return
  for(const q of list){
    const {id,x,y,kind}=q.cmd
    if(kind!=='play')continue
    const r=o.rows[y],cost=cash(g,'p',id)
    if(id==='bloom'&&o.age<SUDDEN/TICK_RATE-100&&safe){q.score+=130;continue}
    if(wake&&id==='coffee'&&C[r.cells[x]?.key]?.line){q.score+=121;continue}
    if(!safe||!cost)continue
    if(wake&&p.money-cost<cash(g,'p','coffee')&&p.cd.coffee<=g.tick+20){q.score=0;continue}
    if(!bank)continue
    if(id===bank){q.score+=bloom?192:137;continue}
    if(r.cart===0&&r.eta<23||r.flag&&r.load<150&&r.fire&&r.finish<10)continue
    if(p.money-cost<cash(g,'p',bank)&&!(r.fire===0&&r.mobs.length&&r.first<3.4))
      q.score=0
  }
}
