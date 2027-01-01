import {createMatch,act,advance} from '../shared/match.js'
import {others} from '../shared/cards.js'
import {RULE_VERSION} from '../shared/version.js'
import {AI_VERSION} from './version.js'
import {pack,unpack,checkTape,maxTicks,maxActions} from './tape.js'
import {constraints} from './custom.js'
import {orderError,directed} from './orders.js'
import {decision,player} from './player.js'
import {observe,distill} from './adapt.js'

export function session({level,side,seed,book=null,record=true,review=false,tuning=null,sample=null,beforeCommand=null}){
  const opponent=others(side)
  const g=createMatch('practice/'+seed,{privateSeed:'private/'+seed})
  const b=player(opponent,level,'mind/'+seed,book)
  const spar=constraints(level,opponent,tuning)
  if(spar)g.spar=spar
  let custom=!!spar,pending='',lastTry=-10
  let log=record&&level===3&&!custom?[]:null
  function order(id){
    if(level!==3)return '仅伊芙可指定'
    const why=orderError(g,opponent,id)
    if(why)return why
    if(id){custom=true;log=null}
    pending=id
    dirty=true;lastTry=-10
    return ''
  }
  const trace=review?[]:null
  let dirty=true
  const save=(s,cmd)=>{
    if(trace){
      const row=[s,...pack(g.tick,cmd)]
      trace.push(row)
      sample?.accepted(g,row,trace.length-1)
    }
  }
  function waitingForPlayer(){
    const bot=g[opponent]
    if(g.phase==='tarot')return !g[side].tarot&&!!bot.tarot
    if(g.phase!=='draft')return false
    if(g.draftAction==='world')return bot.tarot!=='world'||bot.reserve.length===3
    return g.turn===side
  }
  // A local observer may prepare a receipt. It never gets to approve
  // moves. Only committed commands are delivered, including the AI's.
  const apply=(s,cmd)=>{
    let commit
    if(beforeCommand&&g.phase==='battle'){
      try{commit=beforeCommand(g,s,cmd)}catch{}
    }
    const why=act(g,s,cmd)
    if(!why&&commit)try{commit()}catch{}
    return why
  }
  function human(cmd){
    // Take the public features before the move, append only after acceptance.
    const before=g.phase==='draft'?{...g,p:{...g.p,deck:[...g.p.deck],bans:[...g.p.bans]},z:{...g.z,deck:[...g.z.deck],bans:[...g.z.bans]}}:g
    const error=apply(side,cmd)
    if(error)return error
    if(pending&&g.phase==='draft'&&orderError(g,opponent,pending))pending=''
    observe(before,side,cmd,b.habit)
    if(log&&(g.tick>=maxTicks||log.length>=maxActions))log=null
    if(log)log.push(pack(g.tick,cmd))
    save(side,cmd)
    dirty=true
    return ''
  }
  function step(){
    if(g.phase==='over')return
    const phase=g.phase,until=g.until
    advance(g,1)
    if(g.phase!==phase||g.until!==until)dirty=true
    if(pending&&(g.phase==='ready'&&phase==='draft'||orderError(g,opponent,pending))){
      pending='';dirty=true
    }
    let cmd=decision(g,b)
    if(pending&&g.phase==='draft'&&cmd?.kind==='pick'){
      cmd={kind:'pick',id:pending}
    }else if(pending&&g.phase==='battle'){
      // Hold funds for the order. Star reactions are still available.
      if(cmd?.kind==='play')cmd=null
      if(!cmd&&g.tick>=lastTry+3&&g.tick>=(g[opponent].nextPlay||0)){
        lastTry=g.tick
        cmd=directed(g,b,pending)
      }
    }
    if(cmd){
      const why=apply(opponent,cmd)
      if(!why){
        if(pending&&cmd.id===pending&&(cmd.kind==='pick'||cmd.kind==='play'))pending=''
        save(opponent,cmd);dirty=true
      }
      // The public view can omit an emerging unit whose square blocks a jump.
      // A rejected attempt never gets an extra action or a hidden-state retry.
    }
  }
  function finished(){
    if(!log||g.tick>maxTicks||g.phase!=='over'||!g.start||g.tick<=g.start||!g[side].stat.plays||
        g.reason==='我方认输'||(g.winner!==side&&g.winner!==opponent))return null
    return {ai:AI_VERSION,rules:RULE_VERSION,level:3,seed,side,book:book?.rev||0,end:g.tick,log}
  }
  const loss=()=>g.winner===side?finished():null
  return {g,b,step,human,loss,finished,trace,order,waitingForPlayer,get pending(){return pending},get custom(){return custom},changed(){const d=dirty;dirty=false;return d}}
}
// An attacker cannot supply AI actions, a winner, balances, card ownership, or
// a fabricated terminal board. Rebuild the opponent from the original version.
export function verify(v,book,sample=null,both=false){
  if(!checkTape(v)||v.book!==(book?.rev||0))return
  const run=session({side:v.side,level:3,seed:v.seed,book,review:true,record:false,sample})
  const {g}=run
  let i=0,hero
  for(let t=0;t<v.end;t++){
    if(g.phase==='over'||g.tick!==t)return
    while(i<v.log.length&&v.log[i][0]===t){
      const cmd=unpack(v.log[i++])
      if(run.human(cmd))return
    }
    if(!hero&&g.phase==='ready')hero={p:g.p.deck.slice(),z:g.z.deck.slice(),bp:g.p.bans,bz:g.z.bans,tp:g.p.tarot,tz:g.z.tarot}
    sample?.observe(g)
    run.step()
  }
  if(i!==v.log.length||g.phase!=='over'||(g.winner!==v.side&&(!both||g.winner!==others(v.side)))||g.tick!==v.end||!hero)return
  return {seed:v.seed,level:3,side:v.side,winner:g.winner,book:v.book,ticks:g.tick-g.start,hero,
    ...(sample?{training:sample.finish(g)}:{}),
    replay:run.trace,habit:distill(run.b.habit),broken:[g.p.stat.broken,g.z.stat.broken]}
}
