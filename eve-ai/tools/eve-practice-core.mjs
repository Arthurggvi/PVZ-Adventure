// Exercise the actual practice scheduler, no network and no balance changes.
// The proxy owns the human controls, never the judge or the opponent AI.
// Only archived intent is imported. Both contestants see a new natural deal.
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {engine,load} from './eve-lab.mjs'
import {imitations} from './eve-imitation.mjs'
const version='practice-seat-v1'
export const sampleId=i=>createHash('sha256').update(version+'/'+i).digest('hex').slice(0,32)
export async function userSeat(tag){
 const e=await engine(tag),prepare=await imitations(tag,e)
 const {banError,pickError}=await load(tag,'shared/draft.js')
 return {e,create(plan,key,opening){
   const side=e.others(plan.side),bot=e.player(side,3,'proxy/'+key)
   const pilot=opening?prepare(plan.sequence,opening):null
   function move(g){
     if(g.phase==='tarot'){
       assert(!g[side].tarot&&g[side].offers.includes(plan.tarot))
       return {kind:'tarot',id:plan.tarot}
     }
     if(g.phase==='draft'){
       const ban=g.draftAction==='ban',kind=ban?'ban':'pick',legal=ban?banError:pickError
       const view=e.perception(g,side)
       const id=plan[kind].find(k=>!legal(view,side,k))
       return id?{kind,id}:e.think(g,bot)
     }
     return pilot?pilot.choose(g,bot):e.decision(g,bot)
   }
   return {side,move,bot,stats:pilot?.stats}
 }}
}
export async function practiceSeat(tag){
 const e=await engine(tag)
 const {session,verify}=await load(tag,'solo/session.js')
 function eligible(plan,n){
   const side=e.others(plan.side),seed=sampleId(n)
   const g=e.createMatch('practice/'+seed,{privateSeed:'private/'+seed})
   return g[side].offers.includes(plan.tarot)
 }
 function play(pilot,plan,n,opening,audit=true){
   assert.equal(pilot.e.RULE_VERSION,e.RULE_VERSION)
   const seed=sampleId(n),proxy=pilot.create(plan,seed,opening),side=proxy.side
   const x=session({level:3,side,seed,book:null,review:true}),{g}=x
   const own=g[side].offers.slice(),other=g[plan.side].offers.slice()
   assert(own.includes(plan.tarot))
   let begin=false,failed=0,chess=0,active=0
   function input(){
     const c=proxy.move(g)
     if(!c)return false
     const why=x.human(c)
     if(why){
       // A hidden unit can occupy a visible jump endpoint. Do not peek at
       // its identity, and never give the player a replacement action.
       assert.equal(g.phase,'battle',why)
       failed++
       return false
     }
     if(g.phase==='battle'){
       if(c.kind==='skill')chess++
       if(c.kind==='play')active++
     }
     return true
   }
   while(g.phase!=='over'&&g.tick<29500){
     if(g.phase==='tarot'&&!g[side].tarot)assert(input())
     let draft=0
     while(x.waitingForPlayer()){
       assert(++draft<=16)
       assert(input(),'proxy must choose a legal card')
     }
     if(g.phase==='battle'){
       if(!begin){
         assert(g.tick===g.start&&g[side].tarot===plan.tarot)
         assert.equal(g.p.money,100);assert.equal(g.z.money,100)
         begin=true
       }
       input()
     }else if(g.phase==='ready')proxy.move(g)
     if(g.phase==='over')break
     const before=g.phase==='draft'?{...g,p:{...g.p,deck:[...g.p.deck],bans:[...g.p.bans]},z:{...g.z,deck:[...g.z.deck],bans:[...g.z.bans]}}:null
     const from=x.trace.length
     x.step()
     // Match the normal observation interface. No unpublished reserves or
     // planned moves from the opposing search tree enter the proxy policy.
     if(x.trace.length>from){
       const [actor,...row]=x.trace[from]
       assert.equal(actor,plan.side)
       if(before||g.phase==='battle')e.observe(before||g,actor,e.unpack(row),proxy.bot.habit)
     }
   }
   assert(begin)
   const won=g.winner===plan.side
   const common={own,other,tp:g.p.tarot,tz:g.z.tarot,side:plan.side,ticks:g.tick-g.start,
     moves:x.trace.length,failed,chess,active,stats:proxy.stats}
   if(g.phase!=='over')return {...common,unfinished:true}
   const tape=x.finished()
   assert(tape&&e.checkTape(tape),'practice would not submit this game')
   // The seed and commands stay in memory. A simulated game cannot join any
   // human denominator or leave a replay in the public upload queue.
   if(audit){
     const ok=verify(tape,null,null,true)
     assert(ok&&ok.winner===g.winner&&ok.ticks===common.ticks)
     assert.deepEqual(ok.replay,x.trace)
   }
   return {...common,won,audit,dp:g.p.deck.slice(),dz:g.z.deck.slice()}
 }
 return {e,eligible,play}
}