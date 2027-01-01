// 独立对策组。牌组可以按 JSON 传给联赛子进程，无须保留函数引用。
// 所有命令仍由 gambits 的合法候选生成器提交。估算只使用公开阵容、场上单位、
// 已发生的技能效果以及自己的脑力和卡牌冷却，不使用随机种子或敌方的钱包。
import {CARDS, ROWS, TICK_RATE as HZ} from '../../shared/cards.js'
import {ROOK,BISHOP,KNIGHT,QUEEN,KING,bishopHits} from '../../shared/chess.js'

export const zombieAnswers=[]
const profiles=new Map()
function register(name,style,keys,opening,commit,tempo='rush'){
  zombieAnswers.push({name,style,deck:keys.split(' ')})
  profiles.set(style,{opening:opening.split(' '),commit:commit.split(' '),tempo})
}
register('双鬼摘电','cutWire','basic imp bungee cone giant','basic imp','bungee giant')
register('铁盔断电','coldWire','imp bungee bucket football giant','imp','bungee bucket football giant')
register('散兵拔塔','splitWing','paper basic imp bungee pole','basic paper imp','bungee pole')
register('吊索冰道','iceWire','imp paper bungee icecar bobsled','paper imp','bungee icecar bobsled')
register('侧翼换马','flankPole','imp basic pole cone giant','basic imp pole','cone giant','mobile')
register('铁桶牵制','wallFork','imp basic bucket yeti giant','basic imp','bucket yeti giant')
register('越后拔营','flankMine','imp pole digger catapult giant','imp pole','digger catapult giant')
register('底线偷袭','wireMine','imp basic digger bungee giant','basic imp','bungee digger giant')
register('黄油免疫','icePress','imp basic icecar bobsled giant','basic imp','icecar bobsled giant')
register('分路逼灰','ashPressure','imp cone bucket dancer giant','imp cone','dancer bucket giant','counter')
register('燃后强攻','ashHelmet','imp basic football bucket giant','basic imp','bucket football giant','counter')
register('坚果越线','wallStep','imp pole ladder cone football','imp cone pole','ladder football','mobile')
register('双擒猎手','doubleHook','imp basic flyer bungee giant','imp basic','bungee flyer giant')
register('飞车摘电','wingRocket','imp rocketimp bungee bucket giant','imp rocketimp','bungee bucket giant')

export const responseFor=style=>profiles.get(style)
const live=(g,v)=>v.hp>0&&v.born<=g.tick&&!v.asleep&&!(v.iceShell>0)
const jumps=new Set(['imp','pole','pogo','rocketimp','basic'])
const heavy=new Set(['giant','football','bucket','icecar','yeti'])
const lobbers=new Set(['corn','cabbage','melon','winter','apple','pepperpult'])
const blasters=['pepper','squash','doom','cherry']
export function answerPolicy(g,c,view,profile){
  const rows=view.rows,t=g.tick,s=g.z,age=(t-g.start)/HZ
  const electricDeck=g.p.deck.includes('electric')
  const blastReady=blasters.some(k=>g.p.deck.includes(k)&&(c.ready[k]??g.start+CARDS[k].initial*HZ)<=t)
  const fronts=rows.map(r=>r.plants.filter(v=>live(g,v)))
  const guns=fronts.flat().filter(v=>v.key==='electric')
  // 电球每半秒可同时选两个邻行目标。一枚居中电球会覆盖三路。
  // 不把消失在即的镜像当成值得蹦极换取的本体。
  const threat=rows.map(r=>guns.reduce((n,v)=>n+(Math.abs(v.y-r.y)>1?0:v.y===r.y?1:.72),0))
  const permanent=v=>!v.echo&&!g.units.some(q=>q.dropping&&q.eat===v.uid&&q.hp>0)
  const exposed=guns.filter(v=>permanent(v)&&!fronts.some(row=>row.some(a=>
    a.key==='umbrella'&&Math.abs(a.x-v.x)<=1&&Math.abs(a.y-v.y)<=1)))
  const hook=s.deck.includes('bungee')&&(s.cd.bungee||0)<=t+10*HZ&&
    (exposed.length||!guns.length&&age<25&&electricDeck)
  const goal=hook?CARDS.bungee.cost:0
  const farms=rows.reduce((a,r)=>a+r.graves,0)
  const lob=fronts.map(f=>f.filter(v=>lobbers.has(v.key)).length)
  const armor=fronts.map(f=>f.some(v=>CARDS[v.key].wall&&!v.ladder))
  const flank=Math.min(...rows.filter(r=>!r.sweeping).map(r=>threat[r.y]))
  return (score,cmd)=>{
    const {id,y}=cmd,r=rows[y],exposure=threat[y]
    if(cmd.kind==='skill'){
      const u=g.units.find(v=>v.uid===cmd.uid)
      if(cmd.sign===ROOK){
        const aim=fronts[y].filter(v=>v.x<=u.x+.32).sort((v,w)=>w.x-v.x)[0]
        if(aim?.key==='electric'&&permanent(aim))score+=176
        if(lobbers.has(aim?.key))score+=33
      }else if(cmd.sign===BISHOP){
        for(const v of exposed)if(bishopHits(u.x,u.y,cmd.x,cmd.y,v.x,v.y))score+=52
      }else if(cmd.sign===KING){
        score+=28*exposure
      }else if(cmd.sign===KNIGHT||cmd.sign===QUEEN){
        score+=58*(threat[u.y]-exposure)
        if(r.invasion&&!armor[y])score+=30
      }
      return score
    }
    const d=CARDS[id],room=s.money-d.cost
    if(id==='bungee'||id==='flyer'){
      const aim=fronts[y].find(v=>v.x===cmd.x)
      if(!aim||!permanent(aim))return 0
      if(aim.key==='electric')return id==='bungee'?480:hook?0:270
      if(hook||age<30&&s.money<180||lobbers.has(aim.key)&&!r.invasion&&!r.lethal)return 0
      if(CARDS[aim.key].producer)return 0
      return score
    }
    if(hook&&room<goal&&!r.lethal&&!(id==='grave'&&farms<4&&age<12))return 0
    if(id==='grave'){
      // 没有正面炮线的墓碑先放两翼。开局先占互相隔开的生产格。
      if(farms<4&&age<12)score+=85
      if(y===0||y===ROWS-1)score+=electricDeck?45:9
      if(exposure>flank&&!r.lethal)score-=70*(exposure-flank)
      if(r.graves&&!r.danger)score-=20
      if(farms<5&&exposure===0)score+=18
      if(r.invasion&&r.open&&!r.lethal)score-=14
      return score
    }
    if(age<10&&farms<4&&s.money<100)return 0
    if(id==='icecar'&&r.obstacles.has('corn'))score+=42
    if(id==='digger'&&lob[y]&&!r.obstacles.has('split'))score+=46
    if(id==='pole'&&armor[y])score+=45
    if(id==='ladder'&&armor[y]&&r.friends.length)score+=35
    if(jumps.has(id)){
      if(exposure>flank)score-=82*(exposure-flank)
      if(!exposure&&!lob[y]&&!armor[y])score+=27
      if(armor[y]&&id!=='pole'&&id!=='pogo')score-=30
      if(id==='imp'&&r.invasion&&!exposure&&!armor[y])score+=90
    }
    if(id==='paper'||d.screen)score-=56*exposure+29*lob[y]
    if(heavy.has(id)){
      if(exposure>0&&exposure<=1.1)score+=20
      if(id!=='giant'&&id!=='icecar'&&armor[y])score-=33
      if(!d.edge&&r.guns&&!r.friends.length)score+=16
      if(blastReady&&r.friends.length&&!r.counter&&!r.invasion)score-=33
      if(!blastReady&&r.invasion)score+=36
    }
    if(r.invasion&&r.open&&exposure===0)score+=23
    if(r.friends.length>0&&exposure>=1.5)score-=47
    if(profile.tempo==='counter'&&r.counter)score+=32
    return score
  }
}
