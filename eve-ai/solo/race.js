// Asymmetric action abstraction (Moraes et al.). Expand the threatened lanes
// and the chess pieces that can reach them. The simulator keeps the entire
// board, so splash, support, income, simultaneous goals and illegal cells
// still have their regular effect.
import {CARDS as C,GOAL,others,TICK_RATE as HZ} from '../shared/cards.js'
import {ROOK,BISHOP,KING,QUEEN,KNIGHT,PAWN,TALENTS} from '../shared/chess.js'
import {byId} from '../shared/field.js'
import {price} from '../shared/tarot.js'
import {promotedAwake} from '../shared/promotions.js'
import {fire,life,pace,crush,leaps,intercept} from './board.js'
import {forecast} from './finance.js'
import {clamp} from './random.js'
import {incomingHold} from './interpose.js'

const sweep=new Set(['freeze','thyme','seeker','blover'])
const clear=new Set(['pepper','cherry','bite','squash','doom','hypno'])
function canStop(g,u,k,x){
  if(!u)return false
  if(k==='blover')return u.air||C[u.key].hover||u.x>=-.2
  if(k==='tall'&&u.air)return u.key==='balloon'
  if(C[k]?.antiAir&&(C[k].quick||C[k].line))return true
  if(sweep.has(k))return true
  if(u.air)return false
  if(C[k]?.line)return k==='magic'||x<=intercept(g,u).x+.12
  if(k==='iceberg')return !u.jump&&!u.hover&&!u.stone
  if(k==='mine'||k==='spike'||k==='rock')return false
  if(clear.has(k))return k!=='bite'||!C[u.key].heavy
  if(!C[k]?.wall&&!['puff','sunshroom','sun'].includes(k))return false
  return !crush(u)&&(!leaps(u)||k==='tall')&&x<=intercept(g,u).x+.29
}
export function deadlines(g,o){
  const goal=g.p.stat.broken>=GOAL-1
  const rows=o.rows.filter(r=>r.open&&r.lead&&r.danger>.12&&r.eta<=12&&(!r.trap||r.mobs.length>1))
  const flags=goal?o.rows.filter(r=>r.flag&&r.fire>0&&r.finish<13):[]
  if(!rows.length&&!flags.length)return
  const z=Math.min(100,...rows.map(v=>v.eta)),p=Math.min(100,...flags.map(v=>v.finish))
  return {p,z,rows,flags,first:Math.min(z,p)}
}
function skillImpact(g,s,c,r,deadline){
  const k=c.sign
  if(c.follow==='strike')return byId(g,c.uid)?.y===r.y
  if(c.follow||k===PAWN||TALENTS[k].wind>Math.max(2,HZ*deadline))return false
  if(k===BISHOP||k===KNIGHT){
    const a=byId(g,c.uid)
    if(!a)return false
    if(s==='z'&&c.y===r.y&&r.open||s==='p'&&c.y===r.y&&r.flag&&C[a.key].line)return true
    const cast={...c,ax:a.x,ay:a.y,end:g.tick+TALENTS[k].wind}
    return (s==='p'?r.mobs:r.guns).some(v=>incomingHold(g,cast,v))
  }
  if(k===ROOK||k===KING)return byId(g,c.uid)?.y===r.y
  return k===QUEEN&&c.y===r.y
}
// Rank direct answers before material. At high pressure, the width limit
// applies after this pass, not before. A cheap block can outrank a big clear.
export function focus(g,s,o,b,list,d){
  if(!d)return
  const plant=s==='p',their=plant?d.z:d.p,ours=plant?d.p:d.z
  const foe=forecast(g,others(s),Math.min(5,d.first),b)
  const rush=clamp(1.4-d.first/13,.5,1.3)
  for(const a of list){
    const c=a.cmd,k=c.id
    let attack=0,defend=0
    for(const r of d.rows){
      const y=r.y,active=r.eta<=d.z+2,main=active?1:.22
      if(c.kind==='skill'&&skillImpact(g,s,c,r,r.eta)){
        if(plant)defend=Math.max(defend,main*(c.sign===BISHOP||c.sign===ROOK?62:31))
        else {
          const u=byId(g,c.uid)
          const dt=u&&c.x!=null&&pace(g,u)>0?.9+(c.x+.82)/pace(g,u):99
          const gain=dt<r.eta&&c.x<=r.first?49:10
          attack=Math.max(attack,main*(gain+(r.shield>0&&c.sign===ROOK?51:0)))
        }
      }
      if(plant&&c.kind==='repair'&&c.y===y)defend=Math.max(defend,main*166)
      if(c.kind!=='play')continue
      if(plant&&(c.y===y||sweep.has(k)||k==='cherry'&&Math.abs(c.y-y)<=1)){
        const catchToss=r.toss&&c.x<=r.toss.x+.29&&(C[k].wall||['sunshroom','puff','sun'].includes(k))
        if(!catchToss&&!canStop(g,r.lead,k,c.x))continue
        const line=C[k].line,wait=C[k].mushroom&&!promotedAwake(k,g.p.levels[k])&&!['puff','sunshroom'].includes(k)?3.75:0
        if(wait>=r.eta)continue
        if(line&&(r.eta<1.5||r.first<c.x||r.lead.air&&!C[k].antiAir))continue
        const instant=sweep.has(k)||clear.has(k)
        const body=C[k].wall||['sunshroom','puff','sun'].includes(k)
        const crushRisk=foe.breach*(body&&r.eta>5?18:0)
        const v=instant?82:k==='iceberg'?89:body?(r.eta<4?76:50):line?24:0
        defend=Math.max(defend,main*(v-crushRisk-Math.min(14,price(g,s,k)*.09)))
      }else if(!plant&&c.y===y){
        if(C[k].enemy&&c.x<=r.first+.25)attack=Math.max(attack,main*59)
        if(r.mobs.length===1&&C[k].speed&&foe.guard>.45&&foe.ash<.65&&r.eta>6)
          attack=Math.max(attack,main*33)
      }
    }
    for(const r of d.flags){
      const main=r.finish<=d.p+2?1:.3
      if(c.kind==='skill'&&skillImpact(g,s,c,r,r.finish)){
        if(plant)attack=Math.max(attack,main*(c.sign===ROOK&&r.load?77:37))
        else defend=Math.max(defend,main*(c.sign===BISHOP||c.sign===ROOK?81:33))
      }
      if(c.kind!=='play'||c.y!==r.y)continue
      if(plant){
        if(k==='gravebuster'&&r.graves.length||C[k].line&&r.finish>2)attack=Math.max(attack,main*40)
      }else{
        const v=k==='grave'?87:C[k].enemy?65:C[k].speed&&!C[k].edge&&!C[k].air&&r.finish>1.5?62:0
        defend=Math.max(defend,main*v)
      }
    }
    a.score+=rush*(attack*(ours<=their?1:.4)+defend*(their<ours+2?1:.32))
    a.race=attack>0||defend>0
  }
  list.sort((a,b)=>b.score-a.score)
}
// Pick different actions, not several cosmetic variations of one placement.
export function finalists(list,n){
  const moves=[],seen=new Set()
  for(const a of list){
    const c=a.cmd,k=c.id||c.kind+':'+(c.follow||c.sign)
    if((!a.race&&moves.length)||seen.has(k))continue
    moves.push(a)
    seen.add(k)
    if(moves.length>=n)break
  }
  return moves
}
// Two destroyed targets turn the position into a race. Compare time to
// break the remaining cover, including in-flight damage, wake-up, travel
// and a possible new grave. Only the simulator may assert a terminal win.
function cover(g,r,x,id){
  let n=r.solid
  for(const v of r.mobs)if(v.x>=x-.25||id==='magic'){
    if(v.air&&!C[id].antiAir&&v.altitude>=20)continue
    const bypass=C[v.key].screen&&['cabbage','corn','melon','pepperpult'].includes(id)
    n+=Math.max(0,life(g,v)-(bypass?v.armor||0:0))
  }
  for(const a of g.shots)if(a.side==='p'&&a.y===r.y&&!a.missed&&a.damage>0){
    if(a.arc&&a.tx>=6&&!a.aim||a.dx>0&&a.x>=r.first&&a.x>6)n-=a.damage
  }
  return n
}
function arrival(g,r,c){
  const k=c.id,x=c.x,d=C[k],lv=g.p.levels[k]||0
  const needs=d.mushroom&&!promotedAwake(k,lv)
  const enter=needs?3+Math.max(0,(g.p.cd.coffee-g.tick)/HZ):0
  const fly=k==='citron'?8+(9-x)/2.75:['corn','cabbage','melon','pepperpult'].includes(k)?2.1:.5+(8.8-x)/3.75
  const first=enter+fly
  const hp=r.flag+cover(g,r,x,k)
  const base=r.fire
  const gun=fire(g,{key:k,level:lv,x,y:r.y})
  if(!gun||hp<=0||k==='scaredy'&&r.mobs.some(v=>Math.abs(v.x-x)<1.38))return 200
  const dmg=gun*(k==='citron'?8.7:(d.period||30)/HZ)
  const wait=Math.max(0,hp-first*base-dmg)
  return first+wait/(base+gun)
}
export function closing(g,o,foe,list){
  if(g.p.stat.broken!==GOAL-1||o.threat<2.3)return
  const after=new Map()
  const graveCD=Math.max(0,g.z.cd.grave-g.tick)/HZ,graveOdds=foe.single('grave')
  const block=foe.max(['imp','paper','basic','frostimp','rocketimp','door','flyer'])
  let best=200
  for(const a of list){
    const c=a.cmd,r=o.rows[c.y]
    if(!r?.flag||c.kind!=='play')continue
    let eta=200
    if(c.id==='gravebuster'&&r.fire>0&&r.graves.length){
      const hp=life(g,r.graves.find(v=>v.x===c.x)||r.graves[0])
      eta=Math.max(g.p.levels.gravebuster?3:4.5,(r.flag+r.load-hp)/r.fire)
    }else if(C[c.id]?.line){
      eta=arrival(g,r,c)
    }
    if(eta>=48||r.fire>0&&eta>=r.finish+3)continue
    if(eta>=graveCD&&r.graves.length<3)eta+=graveOdds*Math.min(11,350/(r.fire+17))
    if(eta>1.5)eta+=block*clamp(10-r.fire*.2,2,10)
    // Concentrate when a third target can fall inside the opponent's
    // actual redeployment window. Otherwise preserve the defensive budget.
    const discount=eta<graveCD&&block<.3?5:0
    const clock=eta-discount
    best=Math.min(best,clock)
    after.set(a,clock)
  }
  for(const a of list){
    if(after.has(a)){
      const t=after.get(a)
      const urgent=Math.max(0,28-t)*2.4
      const reach=clamp(1-(t-best)/12,0,1)
      const safe=o.threat>10||t+1<o.threat||!o.rows.some(r=>r.open&&r.danger>1)
      if(safe)a.score+=reach*(43+urgent)
      if(t>best+12&&o.threat>13)a.score-=30
    }else if(best<19&&a.cmd.kind==='play'&&a.cmd.id==='sun'&&g.p.tarot!=='sun'&&o.threat>10){
      a.score-=64
    }
  }
}
