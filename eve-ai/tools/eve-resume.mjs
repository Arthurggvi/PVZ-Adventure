// Offline continuation of a complete, natural Eve v Eve match. A frame
// includes each planner's recurrent state, observation history, position in
// its own random stream, and the order of actors still to move this tick.
// Nothing in this module runs in a browser game or in the referee.
import assert from 'node:assert/strict'
import {relocates} from '../shared/chess.js'
import {roll,sideOrder,summary} from './eve-lab.mjs'
import {stream} from '../solo/random.js'

const seats=['p','z']
// Keep the original policy stream untouched through BP. Continue from a
// shared immutable sequence with a private cursor for every successor.
// No guess about how many draws the original policy will consume next.
export function tape(next){
  const recorded=[]
  const at=position=>{
    assert(Number.isSafeInteger(position)&&position>=0&&position<=recorded.length)
    const draw=()=>{
      if(position===recorded.length)recorded.push(next())
      return recorded[position++]
    }
    draw.at=()=>position
    return draw
  }
  return at
}

function retain(b){
  const {roll,traceList,traceSearch,traceDraft,...state}=b
  assert(!b.draft,'only live board states can be captured')
  return {state,cursor:roll.at()}
}
function restore(s,tapes,archive){
  const {state,cursor}=archive[s]
  state.roll=tapes[s](cursor)
  return state
}

// observe(view) is a retrospective position selector. Only public features,
// never a match seed or an unrevealed entity, should train a decision rule.
// Pass a second engine for crossovers whose policies share the same rules.
export function collect(p,seed,flip,observe,z=p){
  assert.equal(p.RULE_VERSION,z.RULE_VERSION)
  const entries={p,z},tapes={},marks=[],menus={}
  let log,brains,anchor
  const capture=(g,cmd,previous)=>structuredClone({g,p:retain(brains.p),z:retain(brains.z),cmd,previous})
  function boundary(g){
    if(seats.some(k=>brains[k].planner))return
    // A generator may consult the opponent history AGAIN upon completion.
    // Never copy its final answer to a counterfactual branch. Save the
    // latest frame before a possible planning interval and rerun to cursor.
    if(!anchor||seats.some(s=>!brains[s].began||g.tick>=brains[s].nextReview))anchor=capture(g)
  }
  function visit(g,side,cmd,previous){
    const key=observe({g,side,cmd,menus:menus[side]||[],i:log.moves.length})
    if(key==null||key===false)return
    const rewind=seats.some(k=>!!brains[k].planner)
    const memory=rewind?anchor:capture(g,cmd,previous)
    assert(memory&&memory.g.tick<=g.tick)
    const index=side?sideOrder(seed,flip,g.tick).indexOf(side):0
    assert(index>=0)
    marks.push({key,memory,tapes,seed,flip,index,side,entries,i:log.moves.length,rewind,tick:g.tick,
      expected:cmd?p.pack(g.tick,cmd):null})
  }
  const wrap=e=>({...e,decision(g,b){
    if(g.phase!=='battle')return e.decision(g,b)
    const before=b.leap
    menus[b.side]=[]
    const cmd=e.decision(g,b)
    if(cmd)visit(g,b.side,cmd,before)
    return cmd
  }})
  const original=roll(wrap(p),seed,flip,{brief:true,other:wrap(z),ready(g,d,b){
    log=d;brains=b
    for(const s of seats){
      const at=tapes[s]=tape(b[s].roll)
      b[s].roll=at(0)
      b[s].traceList=(_,options)=>{menus[s]=options.map(a=>({cmd:a.cmd,score:a.score}))}
    }
  },onBattle(g){boundary(g);visit(g,null,null)}})
  return {original,marks}
}

// Resume exactly once from the point after thinking and before payment.
// Changing an order does not undo the time or policy RNG consumed by think.
// Actual candidate generation must use perception(), never memory.g.
export function resume(mark,replace,limit=29500,{future=0,boundary}={}){
  assert(Number.isSafeInteger(future)&&future>=0)
  const {entries,tapes,seed,flip,index,side}=mark,e=entries.p
  const archive=structuredClone(mark.memory),{g}=archive
  const bots={p:restore('p',tapes,archive),z:restore('z',tapes,archive)}
  if(mark.rewind){
    while(g.tick<=mark.tick){
      const order=sideOrder(seed,flip,g.tick)
      for(let j=0;j<2;j++){
        const s=order[j],bot=bots[s]
        const atCursor=g.tick===mark.tick&&j===index
        if(atCursor&&!side)break
        const old=bot.leap,cmd=entries[s].decision(g,bot)
        if(atCursor){
          assert.deepEqual(e.pack(g.tick,cmd),mark.expected)
          archive.cmd=cmd;archive.previous=old
          break
        }
        if(!cmd||e.act(g,s,cmd))continue
        e.observe(g,s,cmd,bots[e.others(s)].habit)
        if(cmd.kind==='play')bot.lastSpend=g.tick
      }
      if(g.tick===mark.tick)break
      e.advance(g,1)
      assert(g.phase==='battle')
    }
  }
  assert.equal(g.tick,mark.tick)
  const moves=[],err=[]
  let first=true
  if(replace!==undefined){
    assert(side,'a frame boundary can be replayed but cannot grant an extra turn')
    const robot=bots[side]
    if(archive.previous)robot.leap=archive.previous
    else delete robot.leap
    // Same public action bookkeeping as solo/player.js. Only these two
    // cast types reserve a currently occupied destination.
    if(replace?.kind==='skill'&&!replace.follow&&relocates(replace.sign))
      robot.leap={x:replace.x,y:replace.y,until:g.tick+19}
  }
  while(g.phase!=='over'&&g.tick<limit){
    const order=sideOrder(seed,flip,g.tick)
    for(let j=first?index:0;j<2&&g.phase!=='over';j++){
      const s=order[j],bot=bots[s],enemy=e.others(s)
      const cmd=first&&s===side?(replace===undefined?archive.cmd:structuredClone(replace)):entries[s].decision(g,bot)
      if(!cmd)continue
      const op=e.pack(g.tick,cmd),message=e.act(g,s,cmd)
      if(message){err.push([s,message,op]);continue}
      e.observe(g,s,cmd,bots[enemy].habit)
      if(cmd.kind==='play')bot.lastSpend=g.tick
      moves.push([s,...op])
    }
    // Both orders at the cursor are committed before drawing the new future.
    // Existing clocks, pending casts, projectiles and memories are preserved.
    // Apply the same new environmental and policy streams in both arms.
    if(first&&future){
      const key=['branch',seed,flip,mark.tick,mark.index,future].join('/')
      const draw=stream(key+'/field')
      g.seed=Math.floor(draw()*4294967296)
      g.rng=Math.floor(draw()*4294967296)||1
      for(const s of seats)bots[s].roll=stream(key+'/'+s)
    }
    first=false
    e.advance(g,1)
    if(boundary&&g.phase==='battle')boundary(g,g.tick-mark.tick)
  }
  return {moves,err,w:g.winner,reason:g.reason,end:g.tick,visits:[bots.p.visits,bots.z.visits],
    stats:seats.map(s=>summary(g,s)),uses:seats.map(s=>g[s].stat.byCard)}
}
export function verify(mark,original){
  const result=resume(mark)
  assert.deepEqual(result.moves,original.moves.slice(mark.i))
  for(const k of ['w','end','reason','uses','stats','visits'])assert.deepEqual(result[k],original[k],k+' mismatch')
  assert.deepEqual(result.err,original.err.filter(([s,why,op])=>op[0]>mark.tick||
    op[0]===mark.tick&&(sideOrder(mark.seed,mark.flip,op[0]).indexOf(s)>=mark.index)))
  return result
}
