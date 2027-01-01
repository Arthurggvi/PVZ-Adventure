// Receding horizon control, using only the board shown to the player.
// A lane has two clocks: loss of a target and arrival at an unprotected door.
// Relative clocks, incoming funds and affordable counters change every decision.
import {BASE,CARDS as C,GOAL,ROWS,START_FUNDS,TICK_RATE as HZ,others} from '../shared/cards.js'
import {price,SUN_DISCOUNT} from '../shared/tarot.js'
import {approach,fits} from './intercept.js'
import {playWindow} from './window.js'
import {output} from './output.js'
import {scout,matchEdge} from './scouting.js'
import {clamp} from './random.js'
const sat=x=>clamp(x,0,1)
const ramp=(t,h)=>sat(1-t/h)
const economyTime=C[BASE.p].cd
export function readPosition(g,s,o,foe,sheet,b){
  const p=s==='p',team=g[s],opp=others(s),broken=g.p.stat.broken
  const style=sheet?.style||(g.spar?.bot===s?g.spar.style:'auto')
  const target=GOAL-broken
  const flags=o.rows.filter(r=>r.flag).map(r=>r.finish).sort((a,b)=>a-b)
  const goal=flags[Math.max(0,target-1)]??100
  const riskTime=p?o.threat:goal,winTime=p?goal:o.threat
  let mayLose=0,mayWin=0
  const lanes=[]
  for(const r of o.rows){
    const exposed=r.open&&r.first<9&&(!r.trap||r.mobs.length>1)
    const door=exposed?Math.max(ramp(r.eta,22),sat(r.danger/6)):0
    const flag=r.flag?sat(r.pressure*.34+ramp(r.finish,18)*.6):0
    const risk=p?door:flag
    const window=p?(r.flag?sat((1-r.load/(r.load+400))*.45+flag):0):
      r.open?sat(.85+door*.35-r.guard/90):r.cart===1?sat(.43-r.fire/90):0
    mayLose=Math.max(mayLose,risk)
    mayWin=Math.max(mayWin,window)
    lanes.push({risk,window})
  }
  const defense=p?foe.surge/3:foe.double*.6+foe.beam*.25
  const alert=sat(Math.max(ramp(riskTime,2*economyTime),mayLose*.86)+.15*defense)
  const lethal=ramp(winTime,1.6*economyTime)
  const gap=sheet?clamp((sheet.their.gross-sheet.own.gross)/(2*START_FUNDS),-1,1):0
  const flow=sheet?.own.flow??(p?o.farms:o.graves)
  const asset=team.deck.reduce((n,k)=>Math.max(n,price(g,s,k)),0)
  const demand=sat(asset/(START_FUNDS*2))
  const growth=sat((ROWS+2*demand-flow)/ROWS+gap*.24)
  const tempo=b?.habit?.tally?.[opp+'.type']
  const rush=tempo?((tempo.tempo||0)+1)/(Object.values(tempo).reduce((n,v)=>n+v,0)+3):1/3
  const script=b?.script
  const safe=(1-alert)*(1-lethal)
  const develop=g.sudden?0:sat(growth+.2*(style==='guard')-.22*(style==='rush')+
    .24*(script==='build')-.22*(script==='press')-.3*(script==='siege')-.2*(rush-1/3))*safe
  const attack=sat(lethal+mayWin*.52+.24*(script==='press'||script==='siege')+
    .22*(style==='rush')+.14*(gap<-.35)-.32*alert-.16*develop)
  const bank=safe*sat(demand*(1-growth*.62)+.25*(style==='guard')-.25*(style==='rush'))
  return {lanes,alert,lethal,goal,riskTime,winTime,flow,attack,develop,bank,rush,style}
}
// Match a concrete answer, including its setup time, to the threatened lane.
// Reserve the missing amount only. A public payout before its deadline counts.
export function coverCost(g,s,o,foe,seconds=7){
  const team=g[s],plant=s==='p'
  const threatened=o?.rows.filter(r=>plant?r.open&&r.lead&&r.eta<24:r.flag&&r.fire>0&&r.finish<22)||[]
  const turn=playWindow(g,s,seconds)
  const lanes=plant?threatened.map(r=>approach(g,r)):[]
  const anticipate=plant&&!threatened.length&&team.deck.includes('blover')&&
    g.z.deck.some(k=>C[k].air&&foe.single?.(k)>.31)
  const choices=[]
  for(const id of team.deck){
    const d=C[id],v=scout[id]
    if(!v||g.sudden&&v.farm)continue
    if(plant){
      if(v.farm||id==='coffee'||v.direct)continue
      if(anticipate&&!d.antiAir&&id!=='tall')continue
      if(!anticipate&&!v.wall&&!v.trap&&!v.burst&&!(v.line&&(v.cheap||d.antiAir||lanes.some(Boolean)))&&id!=='bite')continue
    }else if(!v.farm&&!v.direct&&(d.edge||d.air||!v.mobile&&d.fixed!==1))continue
    const air=anticipate||threatened.some(r=>r.lead?.air)
    for(const q of turn.options(id)){
      if(q.finish>turn.end||!q.steps.length)continue
      const {due,fee,host}=q
      // A reserved bean must wake an answer on the threatened file. A
      // reserve on a different file is only useful for a global effect.
      const all=id==='blover'||id==='freeze'
      const globalAir=id==='blover'&&air
      let fit=globalAir?1:0,mask=0
      for(let i=0;i<threatened.length;i++){
        const r=threatened[i],by=plant?r.eta:r.finish
        if(due>by||host&&!all&&host.y!==r.y)continue
        if(plant){
          if(r.lead?.air&&!d.antiAir&&id!=='tall'&&id!=='freeze')continue
          if(!r.lead?.air&&id==='blover')continue
          if(lanes[i]){
            if(!fits(g,r,lanes[i],id,due,host))continue
          }else{
            if(v.line&&(r.guard*by+v.aim*Math.max(0,by-due-(output[id]?.delay||1)))<r.mass)continue
            if(id==='mine'&&!(team.levels?.mine>=2)&&by-due<15)continue
          }
        }
        mask|=1<<r.y
        const enemy=plant?r.lead:r.guns[0]
        let effect=enemy?matchEdge(id,enemy.key):0
        if(plant&&v.line&&by-due>1)effect+=sat(v.aim*(by-due)/Math.max(1,r.mass))*.62
        if(!plant&&!v.direct)effect+=sat(v.hp/Math.max(1,r.fire*10))*.5
        fit=Math.max(fit,effect)
      }
      if(!mask&&threatened.length)continue
      const ids=q.steps.map(a=>a.id)
      choices.push({id:ids[0],counter:id,ids,fee,due,fit,mask,all,
        loss:fee+due*5-fit*80-(globalAir?50:0)})
    }
  }
  if(!choices.length)return null
  choices.sort((a,b)=>a.loss-b.loss)
  const primary=choices[0],dual=threatened.length>1&&(plant?foe.surge>1.3:foe.double>.52)
  let amount=primary.fee
  if(dual){
    for(const other of choices.slice(1)){
      if(primary.all&&!(other.mask&~primary.mask)||!(other.mask|primary.mask))continue
      const files=other.mask|primary.mask
      if(!(files&(files-1))||other.ids.some(id=>primary.ids.includes(id)))continue
      const pair=turn.quote([...primary.ids,...other.ids])
      if(!pair)continue
      amount=pair.fee
      break
    }
  }
  return {...primary,amount}
}

// The macro search supplies hypotheses. Once the board changes, a plan
// loses its value continuously rather than binding the next several moves.
export function priority(g,s,o,b,foe,state,cmd){
  if(cmd.kind!=='play')return 0
  const k=cmd.id,v=scout[k],r=o.rows[cmd.y],team=g[s]
  if(!v||!r)return 0
  const {risk,window}=state.lanes[r.y],p=s==='p',cost=price(g,s,k)
  const response=foe.rebut(k),script=b.script
  const race=(p?r.flag&&r.finish<8:r.open&&r.eta<8)
  const farm=v.farm&&C[k].producer!=='feed'&&(!C[k].mushroom||team.deck.includes('coffee')&&cmd.x<=2)
  if(farm){
    if(!p&&r.flag&&r.fire>0)return 12+risk*32
    if(state.alert>.85&&cost&&team.money-cost<C[BASE[s]].cost)return -82
    const crowd=p?r.farms:r.graves.length
    const safe=1-risk
    return 59*state.develop*safe-crowd*8-31*state.lethal-
      (script==='press'||script==='siege'?26:0)+(C[k].quick?40*safe:0)
  }
  const threat=p?r.lead:r.guns[0]
  const edge=threat?matchEdge(k,threat.key):0
  let score=clamp(30*edge,-28,29)-response*(13+Math.min(22,cost/7))
  const contest=p?v.stop:Math.max(.4*v.capacity,v.blocker,Number(v.direct))
  const damage=p?(v.line||v.direct?1:0):Number(v.mobile||v.direct&&r.lead!=null)
  if(risk>0)score+=risk*(43*contest+22*edge)
  if(damage){
    score+=state.attack*(window*48+v.tempo*21+v.siege*13)
    if(!p&&r.open&&v.mobile){
      const seconds=v.crossing+(v.flank?0:r.walls*4)
      const exposure=(C[k].air?r.air:r.fire)*seconds
      score+=clamp((v.hp-exposure)/Math.max(1,v.hp),-1,1)*29
    }
    if(p&&r.flag&&r.load<r.fire*4&&r.fire>0&&r.finish<3&&!risk)score-=35
    if(p&&v.line&&script==='siege'&&r.flag&&r.load<450&&!risk)score+=33
    if(script==='press'&&!r.mobs.length&&r.cart===1&&r.fire<14)score+=25
  }
  if(k==='coffee'&&r.cells[cmd.x]?.asleep){
    const host=scout[r.cells[cmd.x].key]
    if(host?.line||host?.farm)score+=30+24*state.develop
  }
  if(!race&&risk<.25&&cost>0&&team.money-cost<C[BASE[s]].cost)
    score-=state.develop*(r.fire||!p?25:6)
  return score
}
export function reserve(g,s,o,b,foe,sheet,intent){
  const team=g[s],horizon=clamp(intent.riskTime-.35,0,6)
  const danger=intent.alert>.42
  if(danger){
    const response=coverCost(g,s,o,foe,horizon)
    if(response&&response.amount>0)return {id:response.id,price:response.amount,power:130+intent.alert*46,critical:true}
  }
  if(!sheet||g.sudden||intent.lethal>.42||b.plan?.reserve===false)return null
  const cap=sheet.at(4)
  let best=null
  for(const id of team.deck){
    const v=scout[id],d=C[id],cost=price(g,s,id)
    if(!v||!cost||cost>cap.mean||d.requires||d.producer==='feed')continue
    const due=Math.max(0,((team.cd[id]||0)-g.tick)/HZ,((team.nextPlay||0)-g.tick)/HZ)
    if(due>4)continue
    let power=0
    if(v.farm&&!d.mushroom&&intent.develop>.16){
      power=78+79*intent.develop+(d.quick?48:0)-6*due
      if(s==='p'&&!o.rows.some(r=>r.fire)&&!d.quick)power-=40
    }else if(id==='coffee'&&o.plants.some(u=>u.asleep&&!u.waking&&(C[u.key].line||C[u.key].producer)))power=146-6*due
    else if(v.strike&&intent.attack>.45&&(!v.p||!d.mushroom)){
      power=66+52*intent.attack+15*v.siege+15*v.tempo-12*foe.rebut(id)-6*due
    }
    if(power>Math.max(96,best?.power??0))best={id,power,price:cost,critical:false}
  }
  return best
}
