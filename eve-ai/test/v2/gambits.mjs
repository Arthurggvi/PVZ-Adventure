// Offline only. No seeded simulation draws and no mutation of either player's
// state. All recommendations pass through the ordinary match controls.
// Strategy references and scope are documented in notes/zombies2.md.
import { CARDS, COLS, FRONT, ROWS, SUDDEN, TICK_RATE as HZ } from '../../shared/cards.js'
import { relation } from '../../shared/draft.js'
import { cooldown, priceError, spotError } from '../../shared/battle.js'
import { answerPolicy, responseFor } from './zombie-answers.mjs'
import { ROOK, BISHOP, KNIGHT, QUEEN, KING, PAWN, available, mobile, movesFor, power, skillArea, bishopHits, starsFor } from '../../shared/chess.js'
import {units as book,seconds} from '../../shared/promotion-book.js'

const plan=(name,style,keys)=>({name,style,deck:keys.split(' ')})
export const zombiePlans=[
  plan('路障快攻','rush','basic cone door football flag'),
  plan('小鬼探路','probe','basic paper imp bobsled icecar'),
  plan('石像守城','turtle','paper door statue catapult clockdoor'),
  plan('墓碑接防','rebuild','basic bucket paparazzo punch restorer'),
  plan('跃马换路','mobile','imp pole pogo ladder coaster'),
  plan('灰烬反打','counter','frostimp jack parcel allstar neongiant'),
  plan('冰原列车','ice','frostimp hunter caveman ski icecar'),
  plan('掏空后排','drill','paper digger bungee flyer catapult'),
  plan('午夜舞会','disco','basic dancer neondancer flag restorer'),
  plan('钟楼逆流','clock','basic clockbucket mainspring pocketwatch regulator'),
  plan('气球空袭','air','imp balloon neonballoon rocketimp rocket'),
  plan('泰坦攻城','siege','basic giant atlas neongiant fusion'),
  plan('孢子战壕','spore','cone mushroom fusion yeti neonpaper'),
  plan('马戏团','circus','basic bull coaster punch paparazzo'),
  plan('扶梯破壁','vault','basic neonpole ladder explorer icecar'),
  plan('全明星冲锋','surge','imp allstar rocketimp football yeti'),
  plan('报纸铁门','screen','paper door cone football giant'),
  plan('报纸地道','miner','paper digger bucket bobsled icecar'),
  {...plan('巨梭双线','loomRush','paper basic bucket ladder loom'),finisher:'loom'},
  plan('哨响突击','infantry','hazeLine hazeRifle hazeOfficer hazePack hazeMG'),
  plan('燃烧阵线','flank','basic hazePack hazeFlame hazeRadio hazeLine'),
  {...plan('装甲矛头','assault','hazeLine paper hazeRifle imp hazeArmor'),finisher:'hazeArmor'},
  {...plan('集火射界','light','basic cone hazeOfficer paper hazeFlag'),finisher:'hazeFlag',directive:0},
  {...plan('伞降纵深','drop','basic cone hazeOfficer paper hazeFlag'),finisher:'hazeFlag',directive:1},
  {...plan('前线校射','battery','basic cone hazeOfficer paper hazeFlag'),finisher:'hazeFlag',directive:2},
  {...plan('黑将军破阵','blackHost','paper cone yeti football blackGeneral'),finisher:'blackGeneral'},
  {...plan('白爵士固守','whiteHost','basic door bobsled statue whiteDuke'),finisher:'whiteDuke'}
]
// Separate pool for counter-pick tests. The original crossover remains stable.
// First establish a cheap probe, then convert a functioning economy into a
// coordinated attack. Use actual public cooldown evidence to time the follow-up.
const competition={}
function contender(name,style,keys,opening,commit,tempo='rush'){
  competition[style]={opening:opening.split(' '),commit:commit.split(' '),tempo}
  return plan(name,style,keys)
}
export const competitiveGambits=[
  contender('前锋铁阵','ironImp','imp cone bucket football giant','imp cone','bucket football giant'),
  contender('双鬼试线','forkImp','imp basic paper icecar bobsled','paper basic imp','bobsled icecar'),
  contender('铁门接力','doorImp','imp door ladder football giant','imp door','ladder football giant'),
  contender('破墙联动','wallRaid','paper cone ladder icecar jack','paper cone','ladder icecar jack','vault'),
  contender('投手背袭','lobRaid','basic cone imp digger pole','basic cone imp','digger pole'),
  contender('地道雪橇','sledRaid','paper basic bobsled digger giant','paper basic','bobsled digger giant','probe'),
  contender('月步抢线','danceRaid','cone dancer bucket neondancer bungee','cone','dancer bucket bungee neondancer','disco'),
  contender('摇旗散兵','wideRaid','basic cone dancer flag bungee','basic cone','dancer flag bungee'),
  contender('投篮断粮','ballRaid','paper imp catapult flyer icecar','paper imp','catapult flyer icecar','probe'),
  contender('掠空越墙','airRaid','basic imp balloon ladder icecar','basic imp','balloon ladder icecar','mobile'),
  contender('撑杆夺道','laneRaid','paper pole imp pogo football','paper imp pole','pogo football','mobile'),
  contender('烬后再起','afterAsh','cone frostimp dancer bobsled allstar','frostimp cone','bobsled dancer allstar','counter'),
  contender('前场架盾','holdFront','paper door rocketimp statue clockdoor','paper rocketimp','door statue clockdoor','turtle'),
  contender('冰球遮挡','snowRaid','frostimp hunter ski caveman explorer','frostimp','hunter ski caveman explorer','probe'),
  contender('钟楼抢拍','bellRaid','basic rocketimp mainspring pocketwatch clockbucket','rocketimp basic','mainspring pocketwatch clockbucket'),
  contender('重锤护送','hammerRaid','basic imp cone giant neongiant','basic imp cone','giant neongiant','siege')
]
const blasts=new Set(['cherry','doom','pepper','squash','freeze','thyme'])
const piercing=new Set(['cabbage','corn','fume','gloom','melon','winter','electric','boom','apple','pepperpult'])
const area=new Set(['three','melon','winter','electric','boom','gloom','apple','snap','pepperpult','reed'])
const fast=new Set(['rush','probe','mobile','surge'])
const slow=new Set(['turtle','rebuild','clock','siege','spore'])
const sustain=new Set(['clockdoor','clockbucket','statue','door','bucket','cone','bull','neonpaper','football'])
const breaker=new Set(['icecar','allstar','giant','neongiant','atlas','fusion','caveman','jack','parcel'])
const swarm=new Set(['flag','hazeFlag','dancer','neondancer','bobsled','caveman','fusion'])
const movers=new Set(['imp','pole','pogo','coaster','neonpole','balloon','rocket','rocketimp','football','mainspring'])
const guarded=new Set(['hypno','garlic','bite','squash','mine'])
const conversion={
  turtle:['statue','clockdoor'],rebuild:['restorer','punch'],surge:['allstar','football'],
  ice:['caveman','icecar'],drill:['bungee','digger'],counter:['parcel','neongiant'],
  disco:['neondancer','dancer'],clock:['regulator','clockbucket'],air:['neonballoon','rocket'],
  siege:['neongiant','atlas','giant'],spore:['mushroom','fusion'],circus:['punch','bull']
}
const clamp=(x,lo,hi)=>Math.max(lo,Math.min(hi,x))
const price=u=>CARDS[u.key].cost
const awake=(g,u)=>u.hp>0&&u.born<=g.tick&&!u.asleep&&!(u.iceShell>0)&&!(u.travel>g.tick)

function remember(g,c){
  if(!c.ash){
    c.ash=Array(ROWS).fill(-9999)
    c.seen=0;c.nextThink=0;c.after=0;c.focus=-1;c.used={};c.ready={}
  }
  for(const e of g.events){
    if(e.n<=c.seen)continue
    c.seen=e.n
    if(e.kind==='play'&&e.side==='z'){
      if(e.key!=='grave'){
        c.focus=e.y;c.after=e.t+60
        c.used[e.key]=e.t
      }
      continue
    }
    if(e.kind==='play'&&e.side==='p'&&blasts.has(e.key)){
      c.ready[e.key]=e.t+cooldown(g,e.key)
    }
    const burst=e.kind==='freeze'?'freeze':e.kind==='warp'?'thyme':e.key
    if(e.kind!=='blast'&&e.kind!=='freeze'&&e.kind!=='warp')continue
    if(!blasts.has(burst))continue
    const width=burst==='doom'?3:burst==='cherry'?1:burst==='freeze'||burst==='thyme'?ROWS:0
    for(let y=0;y<ROWS;y++)if(Math.abs(e.y-y)<=width)c.ash[y]=e.t
  }
}

function output(k){
  const d=CARDS[k]
  if(!d.period)return d.line?14:0
  const mult=k==='gatling'?4:k==='repeat'?2:k==='star'?1.3:1
  return (d.damage||20)*mult*HZ/d.period
}
function survey(g,c){
  const rows=Array.from({length:ROWS},(_,y)=>({
    y,plants:[],friends:[],obstacles:new Set(),arms:[],front:-1,rear:COLS,worth:0,farms:0,
    guns:0,walls:0,area:0,pierce:0,air:0,dps:0,incoming:0,graves:0,shield:0,meat:0,
    foiled:0,metal:0,covered:0,ice:false,invasion:g.carts[y]===0,sweeping:g.carts[y]<0,
    target:g.targets[y],breach:g.targets[y]===0,counter:g.tick-c.ash[y]<14*HZ
  }))
  for(const v of g.units){
    if(v.hp<=0||v.warpUntil>g.tick)continue
    const r=rows[v.y],k=v.key,d=CARDS[k]
    if(!r)continue
    if(v.side==='z'){
      if(k==='grave'){r.graves++;r.shield+=v.hp;continue}
      if(v.dropping||v.retreat||v.reverse)continue
      if(v.burrow||v.air&&v.altitude>=25){r.friends.push(v);continue}
      if(v.x>=FRONT-1.5&&v.born<=g.tick)r.meat+=v.hp
      if(!d.fixed){
        r.friends.push(v)
        if(!d.summon)r.arms.push(v)
      }
      continue
    }
    if(v.type!=='p'){r.dps+=35;r.guns++;continue}
    r.plants.push(v)
    r.front=Math.max(r.front,v.x)
    r.rear=Math.min(r.rear,v.x)
    r.worth+=d.cost
    if(d.producer)r.farms+=k==='twin'?2:1
    if(!awake(g,v))continue
    r.obstacles.add(k)
    if(d.wall&&!v.ladder)r.walls++
    if(guarded.has(k))r.foiled++
    if(d.antiAir)r.air++
    if(area.has(k))r.area++
    if(piercing.has(k))r.pierce++
    if(d.line)r.guns++
    r.dps+=output(k)
    if(k==='umbrella'||k==='magnet'||k==='three'){
      for(const s of rows){
        const dy=Math.abs(s.y-v.y)
        if(k==='umbrella'&&dy<=1)s.covered++
        if(k==='magnet'&&dy<=2&&v.cd<=g.tick+10*HZ)s.metal++
        if(k==='three'&&dy===1){s.dps+=output(k);s.guns++}
      }
    }
  }
  for(const a of g.shots){
    if(a.side==='p'&&a.dx>0&&a.x>FRONT-1&&rows[a.y])rows[a.y].incoming+=a.damage||0
  }
  for(const z of g.zones)if(z.kind==='ice'&&z.end>g.tick)rows[z.y].ice=true
  let graves=0,active=0,urgent=0
  for(const r of rows){
    graves+=r.graves
    if(r.arms.length)active++
    const future=(r.guns?Math.max(10,r.dps):0)*9+r.incoming
    const buffer=r.shield+r.meat
    r.danger=!r.breach&&future>0?clamp((future*1.75-buffer-r.target*.28)/Math.max(50,r.target),0,2):0
    r.lethal=!r.breach&&future>buffer+r.target*.75
    if(r.lethal)urgent++
    r.open=r.dps<8&&!r.walls&&!r.foiled
    r.exposed=r.guns>0&&r.meat<r.dps*6
  }
  return {rows,graves,active,urgent}
}
function grab(g,r,id,answer){
  let best=null,value=0
  for(const v of r.plants){
    if(answer&&v.echo)continue
    if(spotError(g,'z',id,v.x,r.y))continue
    if(g.units.some(q=>q.key==='umbrella'&&awake(g,q)&&Math.abs(q.x-v.x)<=1&&Math.abs(q.y-v.y)<=1))continue
    const d=CARDS[v.key]
    let score=d.cost*.20+output(v.key)*.8
    if(v.key==='gravebuster')score+=94
    if(v.key==='magnet'||v.key==='cactus'||v.key==='tall'&&r.friends.length)score+=40
    if(v.key==='gatling'||v.key==='three'||v.key==='twin')score+=35
    if(d.producer&&g.tick-g.start<70*HZ)score+=28
    if(v.asleep)score*=.55
    if(id==='flyer')score*=.68
    if(answer&&v.key==='electric')score+=130
    if(score>value){value=score;best=v}
  }
  return best?{score:value,x:best.x}:null
}

function classBonus(g,id,r,c,style){
  const d=CARDS[id],p=r.obstacles
  let bonus=0
  for(const k of p)bonus+=relation(id,k)*16
  if(d.metal&&r.metal)bonus-=32
  if(d.air)bonus+=r.air||p.has('cactus')?-65:25+10*r.walls
  if(d.leap)bonus+=p.has('tall')?-72:r.walls?40:6
  if(d.screen&&r.pierce)bonus-=19
  if(d.vehicle&&(p.has('spike')||p.has('rock')))bonus-=75
  if(d.hover&&(p.has('spike')||p.has('rock')))bonus+=24
  if(r.foiled&&!(d.heavy||d.leap||d.air))bonus-=24
  if(r.danger>0&&sustain.has(id))bonus+=Math.min(70,18+33*r.danger)
  if(r.walls&&breaker.has(id))bonus+=25
  if(r.counter)bonus+=(style==='counter'?39:20)+(swarm.has(id)||breaker.has(id)?26:0)
  if(swarm.has(id)){
    if(r.area||r.friends.length>1)bonus-=32
    if(c.after>g.tick&&r.y!==c.focus)bonus+=10
  }
  const crowd=r.friends.length
  switch(id){
    case 'statue':bonus+=r.exposed&&r.target?58:-94;break
    case 'clockdoor':bonus+=r.guns&&crowd>0?42:0;break
    case 'clockbucket':bonus+=r.dps>0&&!r.metal?22:0;break
    case 'bobsled':bonus+=r.ice?46:crowd?-28:11;break
    case 'icecar':bonus+=r.ice?-18:Math.min(38,r.plants.length*8);break
    case 'catapult':case 'punch':bonus+=r.covered?-48:r.worth*.075+6*r.farms;break
    case 'digger':bonus+=p.has('split')||p.has('mine')?-65:r.rear<=1?47+r.farms*8:-50;break
    case 'ladder':bonus+=p.has('tall')||r.walls?50:-8;break
    case 'hunter':bonus+=r.guns?18:0;break
    case 'ski':bonus+=r.friends.some(v=>v.stone||v.key==='hunter')||r.plants.some(v=>v.iceShell>0)?46:0;break
    case 'mushroom':case 'pocketwatch':bonus+=crowd?23+crowd*7:-8;break
    case 'restorer':bonus+=Math.min(43,g.units.filter(q=>q.side==='z'&&q.key!=='grave').length*7);break
    case 'neondancer':bonus+=r.foiled?20:0;break
    case 'regulator':bonus+=g.units.some(q=>q.type==='p'&&q.x>=1&&q.x<=3&&CARDS[q.key].line)?32:-12;break
    case 'bull':case 'neonpaper':bonus+=r.dps>0&&!r.pierce?22:0;break
    case 'paparazzo':bonus+=r.guns&&r.front>=2?20:0;break
    case 'hazeFlag':case 'flag':bonus+=r.counter||g.sudden?34:12;break
    case 'explorer':bonus+=r.walls&&!p.has('snow')?49:0;break
  }
  return bonus
}

function stars(g,view,c,style,offer){
  const star=starsFor(g,'z')
  if(!star?.face.length||g.z.cast||g.tick<c.nextThink)return
  c.nextThink=g.tick+15
  const units=g.units.filter(u=>u.type==='z'&&u.side==='z'&&u.hp>0)
  for(const sign of star.face){
    if(!available(g,'z',sign))continue
    if(sign===PAWN){
      for(const key of g.z.deck){
        const level=g.z.levels?.[key]||0
        if(!book[key]?.steps[level]||!seconds[level])continue
        const d=CARDS[key]
        if(g.sudden&&d.economy)continue
        const used=g.z.stat.byCard[key]||0
        const rate=Math.max(0,SUDDEN-(g.tick-g.start)-HZ*seconds[level])/Math.max(1,HZ*d.cd)
        offer(24+Math.min(60,rate+4*used),{kind:'skill',key,wave:star.wave,sign})
      }
      continue
    }
    const value=power(sign,star.tier)
    const candidates=units.filter(u=>mobile(g,u,'z',sign)&&!(u.travel>g.tick))
    if(sign===KNIGHT||sign===QUEEN){
      candidates.sort((a,b)=>price(b)-price(a)||a.x-b.x)
      candidates.length=Math.min(4,candidates.length)
    }
    for(const u of candidates){
      const row=view.rows[u.y]
      const skill=(score,x=u.x,y=u.y)=>offer(score,{kind:'skill',uid:u.uid,wave:star.wave,sign,x,y})
      if(sign===ROOK){
        let aim=null
        for(const v of row.plants)if(v.x<=u.x+.32&&(!aim||v.x>aim.x))aim=v
        if(aim)skill(51+price(aim)*.29+Math.min(value,aim.hp)*.036+row.danger*58+(CARDS[aim.key].line?20:0))
      }else if(sign===BISHOP){
        for(const {x,y} of movesFor(g,'z',u,sign)){
          if(view.rows[y].sweeping)continue
          let score=0
          for(const r of view.rows)for(const v of r.plants){
            if(!bishopHits(u.x,u.y,x,y,v.x,v.y)||v.stun>g.tick+value*HZ)continue
            score+=13+price(v)*.16+(CARDS[v.key].line?12:0)
          }
          if(score)skill(score+22,x,y)
        }
      }else if(sign===KING){
        let score=0
        for(const v of units){
          if(!skillArea(sign,u.x,u.y,v.x,v.y)||v.born>g.tick)continue
          const r=view.rows[v.y]
          score+=(v.stun>g.tick?42:v.slow>g.tick?17:0)+(r.danger*28)+(r.dps?15:3)
          if(v.hp<r.incoming+1)score+=60
        }
        if(score>21)skill(score+28)
      }else{
        for(const m of movesFor(g,'z',u,sign)){
          const dest=view.rows[m.y]
          if(dest.sweeping||u.key==='grave'&&!dest.danger||u.reverse||u.retreat)continue
          const dx=u.x-m.x
          if(u.key!=='grave'&&dx<.45&&!dest.invasion)continue
          const leap=(row.walls||row.foiled)&&m.x<row.front
          const escape=dest.invasion&&dest.open
          let score=24+dx*24+(leap?32:0)+(escape?65:0)+(dest.open?20:0)
          score+=Math.min(36,row.dps-dest.dps)-(dest.foiled?32:0)
          if(u.key==='grave')score=dest.danger*67-row.danger*50
          if(sign===QUEEN&&u.key!=='grave')score+=20
          if(style==='mobile'||style==='vault')score+=38
          skill(score,m.x,m.y)
        }
      }
    }
  }
}

// Called at most once per decision. Every offer is legal before it competes.
// A plan labels preferences, while the actual deck always comes from the game.
export function zombieMove(g,plan,context={}){
  if(g.phase!=='battle')return null
  const c=context,response=responseFor(plan?.style),profile=response||competition[plan?.style],style=profile?.tempo||plan?.style||'rush'
  remember(g,c)
  const view=survey(g,c),s=g.z,sec=(g.tick-g.start)/HZ
  const rush=fast.has(style),defend=slow.has(style)
  const weigh=response&&answerPolicy(g,c,view,response)
  // 同槽试验的“留钱”策略只使用本方卡牌、冷却和当前可见的威胁。
  // 其余阵容不启用。出现最后一枚旗靶受威胁时仍然允许优先保靶。
  const goal=plan.finisher
  const bank=goal&&s.deck.includes(goal)&&!s.stat.byCard[goal]&&sec>=(plan.saveAt??12)&&g.tick+HZ*Math.max(8,CARDS[goal].cost/10)>=s.cd[goal]
  let best=0,move=null
  const offer=(value,cmd)=>{
    if(bank&&cmd.kind==='play'){
      if(cmd.id===goal)value+=185
      else if(s.money-CARDS[cmd.id].cost<CARDS[goal].cost&&!(view.rows[cmd.y].lethal&&g.p.stat.broken>=2))return
    }
    if(weigh)value=weigh(value,cmd)
    if(value>best){best=value;move=cmd}
  }
  const desired=Math.min(defend?11:rush?6:8,3+Math.floor(sec/(defend?10:rush?20:14)))
  const early=sec<36
  const cards=s.deck.filter(id=>id!=='grave'&&CARDS[id]?.side==='z')
  const priority=(profile?.commit||conversion[style])?.find(id=>cards.includes(id)&&c.used[id]===undefined&&
    (s.cd[id]||0)<=g.tick+6*HZ&&(!CARDS[id].enemy||view.rows.some(r=>r.worth>=100))&&
    (id!=='statue'||view.rows.some(r=>r.exposed&&r.target)))
  const reserve=priority||cards.filter(id=>CARDS[id].cost>=100&&(s.cd[id]||0)<=g.tick+6*HZ&&
    !(c.used[id]&&c.used[id]>g.tick-24*HZ)).sort((a,b)=>CARDS[b].cost-CARDS[a].cost)[0]
  const saving=reserve&&!g.sudden&&view.graves>=4&&!view.urgent&&sec>(priority?28:38)&&
    s.money<CARDS[reserve].cost&&s.money>=(rush&&!priority?100:25)
  if(!priceError(g,'z','grave')){
    for(const r of view.rows){
      if(r.sweeping||r.graves>=COLS-FRONT)continue
      if(view.graves>=desired&&!r.danger)continue
      if(g.tick-g.start>=SUDDEN-15*HZ&&!r.danger)continue
      let score=defend?89:rush?61:75
      score+=r.graves===0?18:-13*r.graves
      score+=r.danger*78+(r.lethal?75:0)
      score+=view.graves<3?46:0
      if(style==='rebuild'&&r.exposed)score+=36
      if(r.breach)score-=12
      if(saving&&view.graves>=desired-1&&!r.lethal)score-=120
      for(let x=COLS-1;x>=FRONT;x--){
        if(spotError(g,'z','grave',x,r.y))continue
        offer(score,{kind:'play',id:'grave',x,y:r.y})
        break
      }
    }
  }
  const dangerAsh=g.p.deck.some(id=>blasts.has(id)&&(c.ready[id]??g.start+CARDS[id].initial*HZ)<=g.tick)
  for(const id of cards){
    if(priceError(g,'z',id))continue
    const d=CARDS[id]
    for(const r of view.rows){
      if(d.enemy){
        const grabAt=grab(g,r,id,response)
        if(grabAt)offer(39+grabAt.score+r.danger*36+(id===priority?45:0),{kind:'play',id,x:grabAt.x,y:r.y})
        continue
      }
      if(r.sweeping)continue
      let x=id==='statue'&&r.graves===0?COLS-2:FRONT
      if(id==='hazeFlag')x=FRONT+(plan.directive??(r.area?2:r.dps>20?1:0))
      if(id==='pocketwatch'&&r.friends.some(v=>v.x>FRONT+1))x=FRONT+1
      if(spotError(g,'z',id,x,r.y))continue
      const isProbe=d.cost<=75
      const bodies=r.arms.length
      const direct=!d.edge&&!d.fixed&&!d.air
      let score=28+Math.min(42,d.cost*.16)
      if(isProbe&&early)score+=rush?35:13
      if(view.active<3&&!bodies)score+=13
      if(!bodies&&r.farms)score+=16+10*r.farms
      if(r.open)score+=movers.has(id)?42:22
      if(r.invasion&&!d.fixed&&id!=='digger')score+=r.open?68:26
      if(r.invasion&&movers.has(id))score+=24
      if(direct&&r.exposed)score+=30
      score+=r.danger*(direct?58:20)+(r.lethal&&direct?54:0)
      score+=classBonus(g,id,r,c,style)
      if(profile){
        if(profile.opening.includes(id)&&view.graves<5)score+=13
        if(profile.commit.includes(id)&&view.graves>=4)score+=12
        // Lobbers ignore screens. Height, armor or a side attack work better.
        if(r.pierce&&d.screen)score-=42
        if(r.pierce&&(id==='cone'||id==='bucket'||id==='digger'))score+=27
        if(r.invasion&&r.open&&isProbe)score+=44
        if(id==='ladder'&&r.walls&&r.friends.length)score+=47
        if(id==='imp'&&r.foiled&&!r.friends.length)score-=22
        if(id==='dancer'||id==='neondancer'){
          if(r.y===0||r.y===ROWS-1)score-=30
          if(r.area||r.obstacles.has('snow'))score-=37
          if(view.rows.some(q=>Math.abs(q.y-r.y)===1&&q.open&&q.invasion))score+=38
        }
        if(profile.tempo==='counter'&&r.counter)score+=30
        if(r.dps>12&&id==='imp'&&r.front<=1&&!r.friends.length)score-=26
        if(r.friends.some(v=>v.key==='ladder'||v.armor>300)&&movers.has(id))score+=15
      }
      if(bodies){
        score-=bodies*(dangerAsh&&!r.counter?35:16)
        if(r.area)score-=bodies*22
        if(!r.invasion&&c.focus===r.y&&c.after>g.tick)score-=17
        if(r.invasion&&bodies===1&&!dangerAsh)score+=22
      }
      if(r.dps>0&&d.speed>0&&!d.fixed&&!d.leap&&id!=='digger'&&!d.air){
        const approach=Math.max(0,(d.edge?COLS-.06:x)-r.front-.46)/d.speed
        if(r.dps*approach>d.hp+r.meat)score-=r.danger?9:42
      }
      if(rush&&movers.has(id))score+=18
      if(defend&&sustain.has(id))score+=20
      if(c.used[id]===undefined&&sec>35)score+=14
      if(id===reserve)score+=17
      if(id===priority)score+=45
      if(saving&&!r.lethal&&!r.counter&&!r.invasion)score-=116
      if(style==='counter'&&dangerAsh&&!r.counter&&d.cost>125)score-=30
      if(r.friends.length>=4&&!r.lethal)score-=65
      if(g.sudden)score+=16
      offer(score,{kind:'play',id,x,y:r.y})
    }
  }
  stars(g,view,c,style,offer)
  return move
}
