import {treasury} from './treasury.js'
import {commandPlan} from './campaign.js'
import {denyLanding} from './deny-landing.js'
import {paperTurn} from './paper.js'
import {rivalBook} from './adapt.js'
import {fundTurn} from './purchase.js'
import {prefer} from './turn-order.js'
import {buildDraft,searchDraft} from './draft-tree.js'
import {perception} from './perception.js'
import {watchCrops} from './cadence.js'
import {priceError} from '../shared/battle.js'
import {starsFor,relocates} from '../shared/chess.js'
import {planTick} from './strategy.js'
import {stream} from './random.js'
import {draw,opening} from './opening.js'
import {inspect} from './board.js'
import {options} from './options.js'
import {arrange} from './director.js'
import {solve} from './rollout.js'
import {openingFiles} from './open-pressure.js'
import {pressureClock,counterPush} from './tempo.js'
import {siege,fullFront} from './siege.js'
import {canScreen} from './interpose.js'
import {lastTarget} from './last-target.js'
import {surge} from './surge.js'
import {triage} from './triage.js'
import {planting} from './planting.js'
import {longRank} from './end-rank.js'
import {castPlan} from './cast-plan.js'
import {rearrange} from './replant.js'
import {defendDoor} from './rescue.js'
import {alarm,afterVerdict,combo,counter,secondWave,landing} from './timing.js'

export function player(side,level,key,book=null){
  if(level===3)book=rivalBook(book)
  return {side,level,book,roll:stream('side/'+side+'/'+key),at:-1,turn:'',visits:0,habit:{},lastAct:-1}
}
export function toMove(g,s){
  if(g.phase==='tarot')return !g[s].tarot
  if(g.phase==='draft')return g.draftAction==='world'?g[s].tarot==='world'&&g[s].reserve.length<3:g.turn===s
  return g.phase==='battle'
}
export function think(g,b){
  const s=b.side
  if(!toMove(g,s))return null
  const view=perception(g,s)
  if(g.phase==='battle'&&b.level===3)watchCrops(view,b)
  if(g.phase==='tarot')return {kind:'tarot',id:draw(s,view[s].offers,b.level,b.roll,g.spar?.style)}
  if(g.phase==='draft'){
    const kind=g.draftAction==='ban'?'ban':'pick'
    if(b.level===3)return {kind,id:b.prepared||searchDraft(view,b)}
    const picks=opening(view,s,b.level,b.roll)
    return {kind,id:picks[0].id}
  }
  const team=g[s]
  if(!team.strike&&!team.return&&!team.repair&&team.tarot!=='emperor'&&
    (team.ability>g.tick||team.cast)&&!team.deck.some(id=>!priceError(g,s,id)))return null
  const board=inspect(view)
  if(view.sudden&&b.level===3&&!b.plan?.train){
    const rank=longRank(view,b,board)
    if(rank)return rank
  }
  const actions=options(view,s,board,b)
  // A public destination can be blocked by a unit still emerging. Avoid
  // spending the next several turns asking the referee for the same move.
  if(b.leap&&b.leap.until>g.tick){
    const {x,y}=b.leap
    for(let j=actions.length-1;j>=0;j--){
      const cmd=actions[j].cmd
      if(cmd.kind==='skill'&&relocates(cmd.sign)&&cmd.x===x&&cmd.y===y)actions.splice(j,1)
    }
  }
  if(b.level===3&&!b.plan?.train){
    secondWave(view,b,board,actions)
    combo(view,b,board,actions)
  }
  if(b.level===3&&actions.length)arrange(view,s,board,b,actions)
  if(b.level===3&&s==='z'&&!b.plan?.train){
    siege(view,board,b,actions)
    counterPush(view,board,b,actions)
    surge(view,board,b,actions)
    lastTarget(view,board,actions)
    openingFiles(view,board,b,actions)
    fullFront(view,board,actions)
    actions.sort((x,y)=>y.score-x.score)
    while(actions.length&&actions[actions.length-1].score<31)actions.pop()
  }
  let screen=false
  if(s==='p'&&b.level===3&&!b.plan?.train){
    planting(view,board,actions)
    const reserved=triage(view,board,actions)
    defendDoor(view,board,b,actions)
    castPlan(view,board,actions)
    const change=rearrange(view,b,board,actions)
    if(change)return change
    // A replant or a deliberate Death offer already owns this turn.
    screen=!reserved&&relocates(view.z.cast?.sign)
  }
  // A validated second jump has already reserved its cost in continueLeap.
  if(b.level===3&&!b.plan?.train&&!b.vault&&actions.length)treasury(view,s,board,actions)
  if(!actions.length)return screen?denyLanding(view,b,board,null):null
  if(b.level===3&&!b.plan?.train)prefer(view,s,board,actions)
  if(b.level===3&&!b.plan?.train){
    commandPlan(view,b,board,actions)
    const next=fundTurn(view,b,board,actions,solve(view,b,board,actions))
    const chosen=landing(view,b,actions,screen?denyLanding(view,b,board,next):next)
    return s==='z'?paperTurn(view,board,chosen):chosen
  }
  if(b.level===1&&b.roll()<.32&&actions[1]&&actions[0].score<130)return actions[1].cmd
  return actions[0].cmd
}
export function decision(g,b){
  if(b.level===3&&!b.plan?.train){planTick(g,b);pressureClock(g,b)}
  if(!toMove(g,b.side)){b.turn='';b.draft=null;b.prepared='';return null}
  const battle=g.phase==='battle'
  const turn=battle?'battle':g.phase+'-'+g.draftAction+'-'+g.until+'-'+g[b.side].reserve.length
  if(turn!==b.turn){
    b.turn=turn
    b.prepared=''
    b.draft=g.phase==='draft'&&b.level===3?buildDraft(perception(g,b.side),b):null
    b.at=g.tick+(battle?[0,17,8,4][b.level]:g.phase==='tarot'?27:15+Math.floor(b.roll()*10))
  }
  if(b.draft&&!b.prepared&&g.tick<b.at){
    const step=b.draft.next()
    if(step.done){b.prepared=step.value;b.draft=null}
  }
  if(battle&&b.level===3&&!b.plan?.train){
    const t=alarm(g,b.side)
    const ready=!g[b.side].cast&&(g[b.side].ability<=g.tick||g[b.side].return)
    const screen=t&&canScreen(g,b.side)
    const signal=t&&(ready||screen)?t+'/'+starsFor(g,b.side).wave+'/'+(g[b.side].return?.at||0)+'/'+Number(!!screen)+'/'+Number(!!ready&&afterVerdict(g,b.side,t)):''
    if(signal&&b.alarm!==signal){
      b.alarm=signal
      const cmd=counter(watchCrops(perception(g,b.side),b),b,t)
      if(cmd){b.at=g.tick+5;return cmd}
    }
  }
  if(g.tick<b.at)return null
  const cmd=think(g,b)
  if(cmd?.kind==='skill'&&relocates(cmd.sign)&&!cmd.follow){
    b.leap={x:cmd.x,y:cmd.y,until:g.tick+19}
    if(b.side==='z')b.vault=b.vaults?.find(q=>q.cmd===cmd)||null
  }
  b.vaults=null
  b.at=g.tick+(battle?Math.floor([0,22,9,5][b.level]+b.roll()*[0,15,7,3][b.level]):10)
  return cmd
}
