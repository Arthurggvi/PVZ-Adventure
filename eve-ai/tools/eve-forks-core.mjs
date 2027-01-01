// The same headless match runner drives the trainer and the local review UI.
// No Node APIs here. The policy only sees the board through perception().
const limit=(x,l,h)=>Math.max(l,Math.min(x,h))
const norm=x=>limit(x,0,1)
// A replay unpacks members in tape order, live choices may put wave last.
// Both spellings and implicit choices (e.g. castling with yourself) must
// occupy one candidate slot. Follow-ups and distinct destinations stay distinct.
import {pack} from '../solo/tape.js'
const key=c=>c?JSON.stringify(pack(0,c)):'wait'
export const code=key
export function context(a,team,tick,seed,habit){
  return {...a.player(team,3,'rehearsal/'+seed),at:tick,turn:'battle',began:true,
    nextReview:tick+32,minPlanAt:tick+32,reconsider:tick+32,habit:structuredClone(habit||{})}
}
export function menu(env,g,s,logged,cap=7,habit){
  const {actor:a,sim:e,inspect,options,spotError}=env
  const view=a.perception(g,s),o=inspect(view),brain=context(a,s,g.tick,119,habit)
  const q=a.decision(view,brain)
  const raw=options(view,s,o,context(a,s,g.tick,119,habit),true)
  const rows=[],seen=new Set()
  function add(cmd,purpose){
    const k=key(cmd)
    if(seen.has(k)||rows.length>=cap)return
    if(cmd&&e.act(structuredClone(view),s,cmd))return
    rows.push({cmd:cmd||null,purpose})
    seen.add(k)
  }
  if(logged)add(logged,'recorded')
  add(q,'predicted')
  add(null,'wait')
  // A pruned candidate can still be legal. For a marcher, preserve both
  // flanks independently of the ranking returned by options().
  const moving=cmd=>cmd?.kind==='play'&&e.CARDS[cmd.id].speed&&!e.CARDS[cmd.id].enemy
  if(s==='z'&&moving(logged)){
    for(const y of [0,e.ROWS-1,(e.ROWS-1)>>1]){
      if(!spotError(view,s,logged.id,logged.x,y))add({...logged,y},'file')
    }
  }
  const risk=o.rows.slice().sort((x,y)=>s==='p'?x.eta-y.eta:x.finish-y.finish)[0]
  for(const p of raw)if(p.cmd.y===risk.y&&p.cmd.id!==logged?.id){add(p.cmd,'critical');break}
  for(const p of raw)if(p.cmd.kind==='skill'){add(p.cmd,'skill');break}
  for(const p of raw)if(p.cmd.id&&e.CARDS[p.cmd.id].economy){add(p.cmd,'grow');break}
  const used=new Set(rows.map(x=>x.cmd?.id))
  for(const p of raw)if(p.cmd?.id&&!used.has(p.cmd.id)){add(p.cmd,'change');used.add(p.cmd.id)}
  for(const p of raw)add(p.cmd,'alternate')
  return rows
}
export {describe} from '../solo/action-features.js'
function clocks(g,s){
 const a=g[s].stat
 return [a.earned,a.spent,a.broken,a.kills,g[s].money]
}
// Change one decision and continue BOTH policies. Use the same randomized
// future and two policy streams across choices. Do not credit censored
// branches as actual wins or convert a rejected order to a bonus retry.
export function continueGame(env,root,s,action,seed,style,span,options={}){
 const {actor:a,rival:b,sim:e,evaluate,deckValue}=env,opp=e.others(s)
 const g=JSON.parse(root),start=g.tick,until=start+span
 const sideFirst=seed&1?[s,opp]:[opp,s]
 const habits=options.habits||{}
 const agents={[s]:context(a,s,g.tick+6,seed,habits[s]),[opp]:context(b,opp,g.tick+1,seed,habits[opp])}
 const active={[s]:a,[opp]:b}
 const asStyle=style==='auto'?null:{bot:opp,style,bans:4,aiBans:4,income:100,delay:0}
 const before=[clocks(g,s),clocks(g,opp)]
 const decisions=[]
 let rejected=0
 function commit(side,c){
   const err=e.act(g,side,c)
   if(!err){
     active[e.others(side)].observe(g,side,c,agents[e.others(side)].habit)
     if(options.trace)decisions.push([g.tick-start,side,c])
   }
   return err
 }
 if(action&&commit(s,action))return {invalid:'first'}
 if(options.frame)options.frame(g)
 while(g.phase==='battle'&&g.tick<until){
   e.advance(g,1)
   if(g.phase!=='battle')break
   for(const side of sideFirst){
     const view=side===opp&&asStyle?{...g,spar:asStyle}:g
     const cmd=active[side].decision(view,agents[side])
     if(cmd){
       const err=commit(side,cmd)
       if(err){
         const probe=e.perception(structuredClone(g),side)
         if(e.act(probe,side,cmd))return {invalid:err}
         rejected++
       }
     }
     if(g.phase!=='battle')break
   }
   if(options.frame)options.frame(g)
   if(g.events.length>64)g.events.length=0
 }
 if(options.frame)options.frame(g,true)
 const after=[clocks(g,s),clocks(g,opp)]
 const difference=after.map((r,i)=>r.map((v,j)=>v-before[i][j]))
 const result=g.winner?(g.winner===s?1:-1):0
 const score=result||.58*Math.tanh(evaluate(e.perception(g,s),s,deckValue(g.p,g.z),start)/525)
 const out={result,score:+score.toFixed(5),ticks:g.tick-start,difference,rejected}
 if(options.trace)out.decisions=decisions
 return out
}
