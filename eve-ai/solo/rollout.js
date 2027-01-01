import {guards} from '../shared/pace.js'
import {resolveFile} from './file-choice.js'
import {screenFiles} from './open-pressure.js'
import {guideRollout} from './mentor.js'
import {samplePosition} from './perception.js'
import {deadlines,focus,finalists} from './race.js'
import {advance,act} from '../shared/match.js'
import {others,CARDS as C,GOAL,TARGET_HP,TICK_RATE as H} from '../shared/cards.js'
import {attackable} from '../shared/field.js'
import {price} from '../shared/tarot.js'
import {ROOK,BISHOP,KNIGHT,QUEEN,PAWN} from '../shared/chess.js'
import {playable,inspect,life,fire} from './board.js'
import {options,select} from './options.js'
import {arrange} from './director.js'
import {boardValue,deckValue,policy} from './value.js'
import {stock,revenue} from './features.js'
import {tendency} from './adapt.js'
import {clamp,sum} from './random.js'

const resultScale=50000
const key=cmd=>cmd?cmd.kind==='skill'?['s',cmd.sign,cmd.uid,cmd.key,cmd.x,cmd.y,cmd.follow].join(':'):[cmd.kind,cmd.id,cmd.x,cmd.y].join(':'):'wait'
const stocks=(g,list)=>sum(list,u=>stock(g,u))
export function evaluate(g,side,deck,from){
  const m=side==='p'?1:-1
  if(g.phase==='over')return (g.winner===side?1:-1)*(resultScale-(g.tick-from))
  const o=inspect(g)
  const {p,z}=g
  // Drawing a reserve still makes progress even when the back line resets.
  // Once overtime has started the surviving reserves have left the field.
  let v=p.stat.broken*265-o.holes*121+200*(guards(g,'p')-guards(g,'z'))
  v+=(Math.min(330,p.money)-Math.min(330,z.money))*.39
  v+=(stocks(g,o.plants)-stocks(g,o.horde))*.46
  // The policy search has to see beyond the immediate spending dip. Count
  // expected collections over a first and a repeat cycle. Do not award a
  // doomed grave, a sleeping mushroom, or a Duke decoy a flat income bonus.
  const payouts=revenue(g,o)
  const crops=a=>a.gross*.31+a.incoming*.14
  v+=crops(payouts.p)-crops(payouts.z)
  v+=sum(o.rows,r=>{
    const goal=r.flag?(.29*(200*(1-r.flag/TARGET_HP))+Math.min(51,r.fire*1.17)+
      38*r.pressure+clamp(17-r.finish,0,14)*(p.stat.broken>=2?12:5)):0
    let threat=r.cart<0?0:Math.min(r.danger,8)*17
    if(r.open&&r.lead){
      const hurry=Math.max(0,17-r.eta)
      threat+=r.trap&&r.mobs.length===1?0:hurry*15+Math.max(0,4.5-r.first)*21
    }
    return goal-threat
  })
  v+=clamp(boardValue(g),-6,6)*policy.gain
  if(p.training)v+=30
  if(z.training)v-=30
  if(p.repair>g.tick)v+=64
  if(z.repair>g.tick)v-=93
  return m*v
}
const killZ=r=>r.open&&r.lead&&r.eta<17&&(!r.trap||r.mobs.length>1)
export function critical(g,o){
  const flags=o.rows.filter(r=>r.flag&&r.fire>0&&r.finish<14)
  const shots=g.shots.some(q=>q.side==='p'&&g.targets[q.y]&&q.damage>=g.targets[q.y])
  return {p:g.p.stat.broken>=2&&!!(shots||o.finish<23||o.rows.some(r=>r.flag&&r.fire&&r.load<850))||
    flags.length+g.p.stat.broken>=GOAL,z:o.rows.some(killZ)}
}
function meaningful(g,side){
  const a=g[side]
  return !!(a.ability<=g.tick&&!a.cast||a.strike||a.repair>g.tick||playable(g,side).length)
}
function shortlist(list,n,stressed){
  const out=[],seen=new Set(),types=new Set()
  for(let pass=0;pass<2;pass++)for(const a of list){
    const c=a.cmd,k=key(c),type=c.id||c.kind+c.sign
    if(seen.has(k)||!pass&&types.has(type))continue
    if(!stressed&&a.score<list[0].score-50)continue
    types.add(type);seen.add(k);out.push(a)
    if(out.length>=n)return out
  }
  return out
}
function urgentWeight(o,s,c,g){
  const row=o.rows[c.y],p=s==='p'
  if(c.kind==='skill'){
    if(!p&&row?.open&&c.x<=3)return 130
    if(c.sign===ROOK||c.sign===BISHOP||c.follow==='strike')return 48
    if(c.sign===PAWN)return -118
  }
  if(c.kind==='repair')return 250
  if(c.kind!=='play'||!row)return 0
  const d=C[c.id]
  if(!p&&row.open&&d.speed>=.39)return 88
  if(!p&&row.flag&&row.fire>0&&row.finish<14&&(d.speed||d.enemy||d.economy))return 97
  if(p&&row.open&&row.lead&&row.eta<13&&(d.quick||d.wall||['bite','puff','sunshroom','garlic'].includes(c.id)))return 110
  if(p&&['freeze','thyme','blover','cherry','pepper'].includes(c.id))return 61
  if(p&&row.flag&&row.fire>0&&c.id==='gravebuster')return 83
  return 0
}
function proposals(g,s,b,opposing,urgent,n){
  if(g.phase!=='battle'||!meaningful(g,s))return []
  const o=inspect(g),agent={level:3,side:s,plan:null,habit:opposing?b.habit:null}
  const list=options(g,s,o,agent,true)
  if(!list.length)return []
  if(urgent||opposing){
    for(const a of list){
      if(urgent)a.score+=urgentWeight(o,s,a.cmd,g)
      if(opposing)a.score+=tendency(g,s,a.cmd,b)
    }
    list.sort((a,b)=>b.score-a.score)
  }
  guideRollout(g,s,list,urgent,opposing)
  return shortlist(list,n,urgent)
}
// Both the short tactical tree and longer savings comparisons need the
// same public responses (including instant skills on an empty wallet).
export function continuation(g,side,b,opp,urgent){
  const next=proposals(g,side,b,opp,urgent,1)[0]
  if(next&&next.score>(urgent?41:65))return next.cmd
}
function follow(g,side,b,opp,urgent){
  const cmd=continuation(g,side,b,opp,urgent)
  if(cmd)act(g,side,cmd)
}
function run(g,side,reply,b,urgent,horizon,from,deck){
  const enemy=others(side)
  if(reply)act(g,enemy,reply.cmd)
  const until=from+horizon
  if(g.phase==='battle'&&horizon<=34){
    advance(g,until-g.tick)
  }else if(g.phase==='battle'){
    advance(g,5)
    // Allow paired cards and delayed skills: plant + coffee, second threat, knight strike.
    if(urgent||g[side].strike||g[side].tarot==='sun')follow(g,side,b,false,urgent)
    advance(g,5)
    if(urgent||g[enemy].strike||g[enemy].tarot==='sun')follow(g,enemy,b,true,urgent)
    if(urgent&&horizon>61){
      advance(g,28)
      follow(g,enemy,b,true,true)
      follow(g,side,b,false,true)
    }
    advance(g,until-g.tick)
  }
  return evaluate(g,side,deck,from)
}
function read(edge,urgent){
  const {n,sum:total,min,max,won,lost,score}=edge
  const mean=total/n
  // Lexicographic win search: prefer forcing lines, then speed. Losing
  // replies carry more weight than idle responses, even when rarely chosen.
  if(won===n&&n===edge.replies.length)return 1000000+min*.72+mean*.28
  if(lost===n)return -150000+max
  const gain=(won*1450-lost*1900)/n
  return gain+clamp(mean,-1500,1500)*.51+clamp(min,-1200,1200)*.27+clamp(max,-1200,1200)*.22+
    score*(urgent?.64:1.9)
}
// A promising two-action defence can fail if the second square is sealed,
// the companion is cooling down or the first volley misses. Test survival
// without that follow-up, using the already sampled root. Keep forced wins.
function safetyCheck(edges,b,race,work){
  const s=b.side,deadline=s==='p'?race.z:race.p
  if(deadline>9||work>24||!edges.length||edges[0].rank>500000)return
  const budget=work>15?2:3
  const ordered=edges.filter(a=>a.n&&a.base).sort((a,b)=>b.rank-a.rank)
  let tested=0
  for(const e of ordered){
    if(tested++>=budget||e.lost===e.n)break
    const view=JSON.parse(e.base)
    if(view.phase==='battle')advance(view,Math.ceil(Math.min(13,deadline+7.5)*20))
    b.visits++
    if(view.winner!==others(s)){
      if(tested>1){
        // This branch survived after a more highly ranked one failed.
        e.survives=true
        return e
      }
      return
    }
  }
}
// Compare two purchases without the speculative follow-up credited in a
// playout. On a file without a cart, an equal or cheaper line that proves
// a kill takes precedence over a line that still needs another card.
function verifyStop(edges,selected,b,work){
  const risk=selected.stop
  if(!risk||risk.clear||selected.won||selected.survives||work>16)return selected
  const best=edges.filter(a=>a.stop?.clear&&a.stop.uid===risk.uid&&a.stop.cost<=risk.cost&&a.base&&a.n>a.lost)
    .sort((a,b)=>b.rank-a.rank)[0]
  if(!best)return selected
  const horizon=Math.ceil(Math.min(24,risk.seconds+2)*H)
  function held(edge){
    const g=JSON.parse(edge.base)
    b.visits++
    for(let t=0;t<horizon&&g.phase==='battle';t+=H){
      const enemy=g.units.find(u=>u.uid===risk.uid)
      if(!enemy||enemy.hp<=0||enemy.side==='p')return true
      advance(g,Math.min(H,horizon-t))
    }
    return g.winner==='p'||!g.winner&&!g.units.some(u=>u.uid===risk.uid&&u.hp>0&&u.side==='z')
  }
  return held(best)&&!held(selected)?best:selected
}
export function solve(g,b,o,actions){
  const side=b.side,enemy=others(side)
  const crit=critical(g,o)
  const urgent=!!(crit.p||crit.z)
  const work=g.units.length+.45*g.shots.length+Math.min(5,.35*g.jobs.length)
  // The crowded-board evaluator uses lane damage and arrival clocks for
  // its long horizon. Reserve the costly 20 Hz tree for contested decisions.
  if(work>=17&&urgent){
    for(const a of actions)a.score+=urgentWeight(o,side,a.cmd,g)*.68
    actions.sort((a,b)=>b.score-a.score)
  }
  const race=urgent?deadlines(g,o):null
  if(race)focus(g,side,o,b,actions,race)
  const potential=actions[0]
  if(!potential)return null
  if(work>=55&&race&&race.first>1.4&&!(side==='p'&&race.rows.some(r=>r.lead?.jump?.glide)))
    return potential.cmd
  if(work>=31&&!race||!urgent&&(actions.length===1||work>=21||!potential.file&&potential.score>actions[1].score+64))return potential.cmd
  // A bounded number of nodes, not a clock timeout. Slow phones and independent
  // server verification will make exactly the same choices.
  const mark=[g.uid,g.p.money,g.z.money,g.p.stat.plays,g.z.stat.plays,g.p.stat.steps,g.z.stat.steps,
    g.carts.join(','),g.targets.join(','),g.shots.length,g.units.length].join('/')
  if(b.pass&&g.tick<(b.searchAt||0)&&b.position===mark&&b.action===key(potential.cmd))return null
  b.position=mark;b.action=key(potential.cmd);b.pass=false
  b.searchAt=g.tick+(urgent?10:22)
  const seed=1+Math.floor(b.roll()*2147483646)
  const root=samplePosition(g,side,seed),from=g.tick,deck=deckValue(g.p,g.z)
  const width=work>=18?2:work>=13?3:urgent?6:4
  const edges=race&&work>=18?finalists(actions,work>=29?2:3):shortlist(actions,width,urgent)
  if(side==='z'&&!urgent&&work<21)screenFiles(actions,edges)
  if(work<18&&(urgent||potential.score<92))edges.push({cmd:null,score:urgent?53:44})
  if(edges.length===1)return potential.cmd
  const cap=race&&work>=18?Math.max(13,Math.min(68,Math.floor(1300/work))):
    work>=23?14:work>=18?30:work>=13?63:work>=9?119:220
  // Count a squash's landing, not just its wind-up. Otherwise a crowded
  // position values a fresh wall above a kill that is already committed.
  const landing=race&&side==='p'&&edges.some(a=>a.cmd?.id==='squash'&&
    race.rows.some(r=>r.y===a.cmd.y&&r.lead?.jump?.glide))?72:0
  const horizon=Math.max(landing,Math.min(cap,urgent?Math.max(57,Math.ceil(20*Math.min(o.finish+2,o.threat+2,11))):60))
  for(const a of edges){
    const branch=JSON.parse(root)
    if(a.cmd&&act(branch,side,a.cmd)){a.replies=[];a.n=0;continue}
    advance(branch,5)
    const replies=proposals(branch,enemy,b,true,urgent,race&&work>=18?4:work>=13?1:urgent?(work>=9?2:4):2)
    if(race&&work>=18&&replies.length>1){
      const field=inspect(branch)
      focus(branch,enemy,field,b,replies,deadlines(branch,field))
      replies.length=1
    }
    // Empty space for delayed resources is a meaningful answer to an early threat.
    if(!replies.length||urgent&&work<18)replies.push(null)
    Object.assign(a,{base:JSON.stringify(branch),replies,n:0,sum:0,min:Infinity,max:-Infinity,won:0,lost:0})
  }
  // Sequential halving at the root (Mctx). Compare a common first reply
  // rank before spending extra work on rarer counters to surviving lines.
  // A line whose every tested reply wins survives until it is refuted.
  const active=edges.filter(a=>a.replies.length)
  while(active.length){
    let pending=false
    for(const e of active){
      const count=active.length<=2||e.file&&edges[0].file?e.replies.length:Math.min(e.n+1,e.replies.length)
      while(e.n<count){
        const branch=JSON.parse(e.base)
        const v=run(branch,side,e.replies[e.n],b,urgent,horizon,from,deck)
        e.sum+=v;e.min=Math.min(e.min,v);e.max=Math.max(e.max,v)
        if(v>resultScale/2)e.won++
        if(v< -resultScale/2)e.lost++
        e.n++;b.visits++
      }
      if(e.n<e.replies.length)pending=true
      e.rank=read(e,urgent)
    }
    active.sort((a,b)=>b.rank-a.rank)
    if(!pending)break
    let keep=Math.ceil(active.length/2)
    for(let i=keep;i<active.length;i++){
      const e=active[i]
      if(e.won===e.n)active[keep++]=e
    }
    active.length=keep
  }
  let selected=(race&&active.length&&active[0].rank<500000&&safetyCheck(edges,b,race,work))||active[0]
  if(!selected)return potential.cmd
  if(side==='p'&&selected.stop)selected=verifyStop(edges,selected,b,work)
  if(!urgent&&side==='z'&&selected.file&&work<12)
    selected=resolveFile(g,o,b,selected,edges,deck,continuation,evaluate)
  b.pass=!selected.cmd
  return selected.cmd
}
