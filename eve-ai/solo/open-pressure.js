// Geometry and response windows at first contact. A damaged mower or a
// credible lethal shot hands control to the regular endgame solver.
import {BASE,CARDS as C,ROWS,FRONT,TARGET_HP,TICK_RATE as HZ} from '../shared/cards.js'
import {CROP_FIRST} from '../shared/drops.js'
import {clamp} from './random.js'
import {scout} from './scouting.js'
import {profile} from './output.js'
import {contactTrap} from './board.js'
import {funds} from './finance.js'
import {affordableAt} from './investment.js'
import {playWindow} from './window.js'
const cycle=C[BASE.z].cd
const sat=v=>clamp(v,0,1)
const spread=(y,k)=>Math.abs(y-k)
const firstHarvest=(CROP_FIRST[0]+CROP_FIRST[1])/200
export const runner=k=>!!C[k]?.speed&&!C[k].enemy&&!C[k].producer&&!C[k].economy
export const windowEnds=Math.min(scout.basic.crossing,cycle+2*firstHarvest)
const active=(g,o)=>!g.sudden&&o.age<windowEnds&&!o.holes&&g.p.stat.broken===0&&o.finish>cycle&&o.threat>cycle
// Number of legal firing rows from which a single volley can cover this
// lane. Also count whether it would cover the other marcher for free.
function firingAngles(g,o){
  const gate=playWindow(g,'p',windowEnds)
  const budgets=new Map()
  const at=t=>{
    if(!budgets.has(t))budgets.set(t,funds(g,'p',t))
    return budgets.get(t)
  }
  const budget=at(windowEnds).mean
  const weapons=[]
  let cross=0,single=0,soon=Infinity
  for(const k of gate.ready){
    const d=C[k],v=scout[k],f=profile(k,g.p.levels[k])
    if(!v||d.producer||d.economy||!f?.focus&&!v.burst)continue
    let q,eta=Infinity
    for(const a of gate.options(k)){
      if(!a.steps.length||a.fee>budget)continue
      // A bean or a purple upgrade cannot be played earlier than the
      // previous ingredient. Charge each actual step at its public time.
      let slip=0
      for(const step of a.steps){
        const due=(step.tick-g.tick)/HZ+slip
        const next=affordableAt(at,g.p.money,step.fee,due,windowEnds)
        if(!Number.isFinite(next)){slip=Infinity;break}
        slip+=next-due
      }
      const able=a.due+slip+(f?.delay||0)
      if(able<eta){q=a;eta=able}
    }
    if(!q||eta>=windowEnds)continue
    const power=sat((f?.focus||TARGET_HP)/profile('pea').focus)
    const weight=power*sat(1-eta/windowEnds)*sat((g.p.money+1)/(q.fee+1))
    if(f?.flank>0)cross+=weight*Math.min(1,f.flank/f.focus)
    else single+=weight
    if(d.line&&f?.focus)weapons.push({d,f,eta,host:q.host?.y,fee:q.fee})
    soon=Math.min(soon,eta)
  }
  return {risk:sat((.5+cross)/(1+cross+single)),soon,weapons}
}
// A single well-timed response can cover both advances. Compute the
// overlap from the measured firing pattern, including a pre-existing host.
// Two lanes out of reach of each other force separate purchases.
function sharedReply(g,cmd,traffic,weapons){
  if(!traffic.length||!weapons.length)return 0
  const d=C[cmd.id],target=scout[cmd.id],end=target.crossing
  let share=0
  for(const lane of traffic){
    if(spread(lane.y,cmd.y)>2)continue
    const lead=lane.lead,life=Math.max(1,lane.mass)
    if(!lead||lane.eta<=0)continue
    for(const q of weapons){
      if(q.eta>=end||q.eta>=lane.eta||(d.air||lead.air)&&!q.d.antiAir)continue
      const begin=q.host??Math.max(0,Math.max(lane.y,cmd.y)-1)
      const last=q.host??Math.min(ROWS-1,Math.min(lane.y,cmd.y)+1)
      for(let y=begin;y<=last;y++){
        if(spread(y,lane.y)>1||spread(y,cmd.y)>1)continue
        const dmg=t=>t===y?q.f.focus:q.f.flank
        const inFront=dmg(lane.y)*Math.max(0,lane.eta-q.eta)
        const spare=Math.max(0,end-q.eta)
        const after=lane.y===cmd.y?Math.max(0,dmg(cmd.y)*spare-life)+q.f.overlap*spare:dmg(cmd.y)*spare
        const cover=Math.min(sat(inFront/life),sat(after/Math.max(1,target.hp)))
        share=Math.max(share,cover*sat((g.p.money+C[BASE.p].cost)/(q.fee+1)))
      }
    }
  }
  return share
}
function approach(g,r,cmd){
  const v=scout[cmd.id],d=C[cmd.id],air=d.air&&!r.p.some(u=>C[u.key].wall&&C[u.key].antiAir)
  const path=Math.max(0,(d.edge?FRONT+2.9:cmd.x)-Math.max(0,r.reach)-.3)
  const march=path/Math.max(.1,d.speed)
  const loss=(air?r.air:r.fire)*march
  const shield=air||v.flank||v.breach?0:r.shield
  const hp=v.hp+Math.min(r.cover,v.hp)
  const cleared=sat(1-loss/Math.max(1,hp))*sat(1-shield/(shield+hp))
  if(!air&&!r.mobs.length){
    const entrant={key:cmd.id,air:!!d.air}
    const start=d.edge?FRONT+2.9:cmd.x
    for(const u of r.p)if(u.x<=start+.42&&contactTrap(g,u,entrant,v.delay+Math.max(0,start-u.x-.5)/d.speed))return 0
  }
  return cleared
}
export function openingFiles(g,o,b,list){
  if(b.level!==3||b.side!=='z'||!active(g,o))return
  const candidates=list.filter(a=>a.cmd.kind==='play'&&runner(a.cmd.id))
  if(candidates.length<2)return
  const deployed=Object.entries(g.z.stat.byCard).reduce((n,[k,u])=>n+(runner(k)?u:0),0)
  if(deployed>=2)return
  const phase=sat((windowEnds-o.age)/cycle)
  const traffic=o.rows.filter(r=>r.z.some(u=>runner(u.key)&&!u.retreat&&!u.reverse))
  const {risk,soon,weapons}=firingAngles(g,o)
  const energy=C[BASE.z].cost
  const distributions=[]
  for(const a of candidates){
    const {cmd}=a,y=cmd.y,r=o.rows[y],d=C[cmd.id]
    if(d.boss||r.cart!==1||!scout[cmd.id]?.mobile)continue
    const cleared=approach(g,r,cmd)
    if(r.fire&&r.finish<cycle+firstHarvest||cleared<.18)continue
    // An empty file with no allied tombstone is an uncovered objective:
    // a cheap screen both threatens a mower and shields it from pea fire.
    const uncovered=r.flag&&!r.graves.length&&!r.fire
    const distance=traffic.length?Math.min(...traffic.map(t=>spread(t.y,y))):0
    const both=traffic.length&&distance>0
    const reach=both?sat(distance/(ROWS-1)):0
    const overlap=sharedReply(g,cmd,traffic,weapons)
    const freedom=1-(Math.min(ROWS-1,y+1)-Math.max(0,y-1))/2
    const wake=Number(!r.p.length)
    const fast=sat(firstHarvest/Math.max(1,scout[cmd.id].crossing))
    const time=sat(1-Math.min(1,soon/windowEnds))
    const front=(uncovered?.19:0)+freedom*(.6+.45*risk)+wake*.1
    const stagger=reach*(.35+.18*time)-overlap*.78-(traffic.length&&!distance?.2:0)
    const synergy=stagger+front
    const positive=synergy>0?cleared:1
    // The other purchases in the hand keep their normal ranking. Scores
    // compare landing choices of the same card, not unrelated actions.
    const leverage=phase*positive*(.8+.2*fast)
    const value=energy*leverage*synergy*(.28+.72*risk)
    const q={a,value,traffic:traffic.length,clear:cleared,y,reach}
    distributions.push(q)
  }
  if(distributions.length<2)return
  const groups=new Map()
  for(const q of distributions){
    const key=q.a.cmd.id
    if(!groups.has(key))groups.set(key,[])
    groups.get(key).push(q)
  }
  for(const rows of groups.values()){
    if(rows.length<2)continue
    const before=Math.max(...rows.map(q=>q.a.score))
    const after=Math.max(...rows.map(q=>q.a.score+q.value))
    // Do not force a fresh attack when the budget favours growing or saving.
    for(const {a,value,y,reach,clear} of rows){
      a.score=before+((a.score+value)-after)
      a.file={y,reach,clear,split:value}
    }
  }
}
// Keep competing paths through the first round of root elimination. Never
// displace the best non-marching action or emergency defences.
export function screenFiles(list,short){
  const first=short.find(a=>a.file)
  if(!first)return
  const viable=list.filter(a=>a.file&&a.cmd.id===first.cmd.id&&a.file.clear>.2)
  if(viable.length<2)return
  const second=viable.filter(a=>a!==first).sort((a,b)=>{
    const merit=q=>q.score+spread(q.file.y,first.file.y)*C[BASE.z].cost/(ROWS-1)
    return merit(b)-merit(a)
  })[0]
  const rivals=viable.filter(a=>!a.file.y||a.file.y===ROWS-1)
  for(const a of [first,second,...rivals]){
    if(!short.includes(a)&&list[0].score-a.score<=C[BASE.z].cost*1.5)short.push(a)
  }
}
