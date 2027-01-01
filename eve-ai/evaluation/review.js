// Retrospective grading from one pre-action board. All compared actions
// face the same hidden samples and response schedules. The running game,
// later inputs and end result are never consulted.
import {advance,act} from '../shared/match.js'
import {TICK_RATE as H,CARDS as C,others,SUDDEN} from '../shared/cards.js'
import {price} from '../shared/tarot.js'
import {inspect} from '../solo/board.js'
import {options,select} from '../solo/options.js'
import {arrange} from '../solo/director.js'
import {critical} from '../solo/rollout.js'
import {samplePosition} from '../solo/perception.js'
import {visiblePosition} from './observe.js'
import {estimate} from './calibration.js'
import {confirm} from './classify.js'

function signature(c){
  return [c.kind,c.id,c.sign,c.key,c.x,c.y,c.tx,c.ty,c.uid,c.partner,c.follow].join('/')
}
function choices(v,s,o=inspect(v)){
  const bot={side:s,level:3,habit:{}}
  const list=options(v,s,o,bot,true)
  if(list.length)arrange(v,s,o,bot,list,true)
  return list
}
function shortlist(board,side,cmd,o,cap){
  const list=choices(board,side,o)
  const line=[cmd,null],used=new Set([signature(cmd)])
  function offer(c){
    if(!c||line.length===cap)return
    const key=signature(c)
    if(!used.has(key)){used.add(key);line.push(c)}
  }
  // Include a different file with the same piece when one is credible.
  // Preserve variety among commitments and always keep the option to wait.
  offer(list[0]?.cmd)
  if(cmd.kind==='play')offer(list.find(a=>a.cmd.id===cmd.id&&a.cmd.y!==cmd.y)?.cmd)
  for(const a of select(list,cap))offer(a.cmd)
  return line
}
const sample=(t,i)=>Math.imul(331+Math.floor(t/(H*10)),[17839,71993,95987][i])>>>0
function playNext(g,s,rank=0){
  if(g.phase!=='battle')return
  const v=visiblePosition(g),list=choices(v,s)
  if(!list.length)return
  const a=list[rank]||list[0]
  act(g,s,{...a.cmd})
}
function at(g,side,value,coef,opinions){
  if(g.phase==='over')return Number(g.winner===side)
  const v=value(visiblePosition(g),undefined,opinions)
  const age=(g.tick-g.start)/H
  function chance(raw){
    const prob=estimate(coef,{raw,forward:raw,urgent:false,age})
    return side==='p'?prob:1-prob
  }
  for(let i=0;i<opinions.length;i++)opinions[i]=chance(opinions[i])
  return chance(v)
}
function continuation(frame,side,move,reply,horizon,urgent,variant,value,coef){
  const g=JSON.parse(frame),other=others(side),t=g.tick,last=g.uid
  const spent=move?.kind==='play'?price(g,side,move.id):0
  const kills=g[other].stat.kills
  const gates=()=>g[side].stat.broken-g[other].stat.broken+
    (g.guard?.[side]||0)-(g.guard?.[other]||0)
  const balance=gates()
  if(move&&act(g,side,{...move}))return null
  // One opponent has already committed to an action. Another observes the
  // result before answering. A tactical third probe tries a runner-up reply.
  if(variant===0){
    if(reply)act(g,other,{...reply})
  }else{
    advance(g,variant===1?6:11)
    playNext(g,other,variant===2?1:0)
  }
  // Use the median decision intervals of the three practice levels
  // (fast chain, regular follow-up, deliberate response) rather than one
  // assumed reaction time. Hold the second reply at the same clock tick.
  const follow=variant===0?6:variant===1?12:29
  advance(g,t+follow-g.tick)
  playNext(g,side)
  advance(g,33-follow)
  if(g.phase==='battle'&&(urgent||g[other].strike||g[other].return))playNext(g,other)
  advance(g,8)
  const first=[],opinions=[]
  const early=at(g,side,value,coef,first)
  if(g.phase==='battle'&&(urgent||g[side].strike||g[side].return))playNext(g,side)
  advance(g,t+horizon-g.tick)
  const end=g.phase==='over'?(g.winner===side?1:-1):0
  const chance=end?Number(end===1):.32*early+.68*at(g,side,value,coef,opinions)
  for(let i=0;i<opinions.length;i++)opinions[i]=.32*first[i]+.68*opinions[i]
  const sacrifice=spent>0&&!C[move.id].quick&&!C[move.id].economy&&g[other].stat.kills>kills&&
    g.events.some(e=>(e.kind==='die'||e.kind==='fade')&&e.uid===last+1&&e.side===side)
  return {chance,end,sacrifice,objectives:gates()-balance,opinions}
}

export function review(input,side,cmd,value,coef,explain=false){
  if(!input||input.phase!=='battle'||!['p','z'].includes(side)||
     !['play','skill','repair','capital','dig'].includes(cmd?.kind))return null
  if(cmd.kind==='play'&&(!Object.hasOwn(C,cmd.id)||!input[side].deck.includes(cmd.id)))return null
  const g=visiblePosition(input),o=inspect(g),age=g.tick-g.start
  const race=critical(g,o)
  const urgent=!!(race.p||race.z||g.p.cast||g.z.cast||cmd.kind==='skill'||Math.abs(SUDDEN-age)<=4*H)
  const full=g.units.length+g.shots.length/2+g.jobs.length/2>45
  const depth=urgent&&!full?3:2,horizon=Math.round(H*(full?3.5:urgent?7:5))
  const moves=shortlist(g,side,cmd,o,full?4:urgent?6:5)
  const reply=choices(g,others(side),o)[0]?.cmd
  const frames=Array.from({length:depth},(_,i)=>samplePosition(g,'w',sample(age,i)))
  const lines=[],played=explain?[]:null
  let probes=0
  for(const move of moves){
    const row=frames.map((f,i)=>continuation(f,side,move,reply,horizon,urgent,i,value,coef))
    probes+=row.length
    if(row.some(v=>!v)){
      if(move===cmd)return null
      continue
    }
    // Two cells can be the very same solution, e.g. a row-wide clear.
    // Never penalize the user for choosing another equivalent source cell.
    if(move&&move!==cmd&&cmd.kind==='play'&&move.id===cmd.id&&move.y===cmd.y&&
      row.every((v,i)=>Math.abs(v.chance-lines[0][i].chance)<.008&&v.end===lines[0][i].end&&v.objectives===lines[0][i].objectives))continue
    lines.push(row)
    played?.push(move)
  }
  const opinions=[]
  const result=confirm(lines,at(g,side,value,coef,opinions),opinions)
  if(result&&played){
    // Optional offline diagnostics. Never send suggested plays to a live room.
    result.comparison=lines.map((row,i)=>({
      move:played[i]?{...played[i]}:null,
      mean:row.reduce((sum,q)=>sum+q.chance,0)/row.length,
      samples:row.map(q=>q.chance)
    }))
  }
  return result&&{...result,probes,horizon}
}
