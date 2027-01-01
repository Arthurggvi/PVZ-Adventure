// Information-set tree for BP. An unexposed World reserve is rebuilt from a
// sampled opponent policy, never from the arbiter's private hand.
import {slots,others,PICKS} from '../shared/cards.js'
import {act} from '../shared/match.js'
import {guideDraft} from './mentor.js'
import {opening} from './opening.js'
import {deckValue,policy,equity} from './value.js'
import {openingTrust} from './opening-board.js'
import {handQuality} from './composition.js'
import {tendency} from './adapt.js'
import {clamp} from './random.js'
import {explore} from './frontier.js'
import {rankHands} from './line-value.js'
import {commitments} from './commitments.js'
import {readiness} from './readiness.js'
import {endgame} from './endgame.js'
import {solar,disrupt} from './solar.js'
import {respond} from './response.js'
import {paperDraft,counterDraft} from './paper.js'
import {liquidity} from './liquidity.js'
import {responseWeights,pressureWeights} from './draft-response.js'

function position(g){
  const seat=t=>({deck:t.deck.slice(),bans:t.bans.slice(),reserve:t.reserve.slice(),tarot:t.tarot})
  return {p:seat(g.p),z:seat(g.z),tick:g.tick,until:g.until,draftAction:g.draftAction,turn:g.turn,
    phase:g.phase,spar:g.spar,bansPerRound:g.bansPerRound,handSize:g.handSize}
}
function play(g,s,id){
  const ban=g.draftAction==='ban',team=g[s]
  if(!ban&&g.draftAction==='pick'&&team.deck.length===slots(g,s)-1&&g[others(s)].deck.length===slots(g,others(s))){
    team.deck.push(id);g.phase='ready'
    return
  }
  const error=act(g,s,{kind:ban?'ban':'pick',id})
  if(error)throw Error('BP '+error+' '+id)
}
function seat(g,root){
  if(g.turn)return g.turn
  if(g[root].tarot==='world'&&g[root].reserve.length!==3)return root
  return others(root)
}
// A private workspace lives for one BP decision. Conditional teacher
// residuals and opponent counts are constant for a seat, action and stage.
// Keep noise and learned log odds in their original order for exact replays.
function adjustments(g,s,b,n,work){
  if(!work)return null
  const ban=g.draftAction==='ban',own=s===b.side
  if(own&&(n>3||b.plan?.train))return null
  const target=ban?others(s):s,count=ban?g[target].bans.length:g[s].deck.length
  const key=s+g.draftAction+':'+count+':'+g[s].reserve.length
  const previous=work.get(key)
  if(previous)return previous
  const ids=PICKS[target]
  const rival=!own&&b.book?.table?ids.map(id=>tendency(g,s,{kind:ban?'ban':'pick',id},b)):null
  let instructor=null
  if(!b.plan?.train){
    const vals=ids.map(id=>({id,score:0}))
    guideDraft(g,s,vals,n,own)
    const byId=Object.fromEntries(vals.map(q=>[q.id,q.score]))
    instructor=ids.map(id=>byId[id])
  }
  const result={rival,instructor}
  work.set(key,result)
  return result
}
function menu(g,s,b,n,work){
  const ban=g.draftAction==='ban'
  const bias=adjustments(g,s,b,n,work)
  const root=n===7&&s===b.side&&!b.plan?.train
  const moves=opening(g,s,3,b.roll,s===b.side?b.plan:undefined,n,bias,root?0:n)
  if(root)commitments(g,s,moves)
  if(root&&s==='p'&&g.p.tarot!=='sun')respond(g,s,moves,g.z.tarot==='star'&&g.p.tarot==='star'?pressureWeights:responseWeights)
  if(root&&ban)disrupt(g,s,moves)
  if(root&&!ban)solar(g,s,moves)
  if(root&&s==='z'&&!ban)paperDraft(g,moves)
  if(root&&(ban||g[s].deck.length<=slots(g,s)-3))liquidity(g,s,moves)
  if(root&&!ban)explore(g,s,moves,n)
  if(root&&s==='p'&&!ban)counterDraft(g,moves)
  if(root&&!ban){endgame(g,s,moves);readiness(g,s,moves)}
  moves.length=Math.min(n,moves.length)
  const temp=ban?26:21
  let total=0
  for(const m of moves)total+=m.p=Math.exp((m.score-moves[0].score)/temp)
  for(const m of moves){m.p/=total;m.n=0;m.total=0}
  return moves
}
function sample(options,roll){
  let q=roll()
  for(const a of options)if((q-=a.p)<0)return a
  return options[0]
}
function bound(node,sign,roll){
  let best=null,top=-1e8
  for(const a of node.edges){
    const v=(a.n?sign*(a.total/a.n-node.total/node.n):.25)+
      2.5*a.p*Math.sqrt(node.n+1)/(1+a.n)+.02*roll()
    if(v>top){best=a;top=v}
  }
  return best
}
// One deterministic slice per simulation tick during the normal BP clock.
// A BP turn lasts far longer than the search and this avoids a one-frame burst.
export function* buildDraft(g,b){
  const root=b.side,sign=root==='p'?1:-1
  const work=new Map()
  const value=b.plan?.train||g.spar?.bot===root?null:openingTrust(policy.opening,equity,root)
  const tree={n:0,total:0,edges:menu(g,root,b,7,work)}
  if(tree.edges.length===1)return tree.edges[0].id
  const entropy=-tree.edges.reduce((t,a)=>t+a.p*Math.log(Math.max(a.p,1e-9)),0)/Math.log(tree.edges.length)
  const budget=3*Math.ceil((g.draftAction==='ban'?11:9)+entropy*6)
  const limit=slots(g,root)+slots(g,others(root))+(g.spar?g.spar.bans+g.spar.aiBans:4*(g.bansPerRound??1))
  for(let i=0;i<budget;i++){
    const a=position(g),path=[tree]
    let node=tree,leaf=false
    for(let depth=0;a.phase==='draft'&&depth<limit;depth++){
      const side=seat(a,root),own=side===root
      if(!node.edges)node.edges=menu(a,side,b,leaf?3:5,work)
      const edge=depth===0&&i<tree.edges.length?tree.edges[i]:
        leaf||!own&&b.roll()<.68?sample(node.edges,b.roll):bound(node,own?1:-1,b.roll)
      play(a,side,edge.id)
      path.push(edge)
      node=edge
      if(!edge.n)leaf=true
    }
    const prior=clamp(deckValue(a.p,a.z),-6,6)*.62+handQuality(a,'p')-handQuality(a,'z')+rankHands(a,b)
    const v=sign*(value?value(a,prior):prior)+(path[1].coverage||0)
    for(const n of path){n.n++;n.total+=v;n.squares=(n.squares||0)+v*v}
    if(i%3===2&&i+1<budget)yield
  }
  b.visits+=budget
  let best,score=-1e9
  for(const a of tree.edges){
    const post=(a.total+tree.total/tree.n*5)/(a.n+5)
    if(!a.n)continue
    const spread=Math.sqrt(Math.max(0,a.squares/a.n-(a.total/a.n)**2)/(a.n+5))
    const v=post-.35*spread+Math.log(Math.max(a.p,1e-9))*.29+.1*Math.log(1+a.n)
    if(v>score){best=a;score=v}
  }
  return best.id
}
export function searchDraft(g,b){
  const it=b.draft||buildDraft(g,b)
  let result
  do {result=it.next()}while(!result.done)
  return result.value
}
