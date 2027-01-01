// In a combat-only search, all siblings play exactly the same BP. Reuse
// the public decisions on this worker, never a battle command. Re-apply
// each through the referee. Move both private policy cursors the exact
// original number of draws and give every trial its own cloned habit.
import assert from 'node:assert/strict'
import {roll} from './eve-lab.mjs'
export function battleRunner(a,rivals,{reuse=true}={}){
 const store=new Map()
 let hit=0,miss=0
 const run=(who,seed,flip,weights)=>{
   const other=rivals[who]
   const k=who+'/'+seed+'/'+flip
   const cached=reuse&&store.get(k)
   const log=cached||{p:[],z:[],draws:{p:0,z:0}}
   const cursor={p:0,z:0}
   const wrap=e=>({...e,player(...args){
     const b=e.player(...args)
     if(!cached){
       const base=b.roll
       b.roll=()=>{log.draws[b.side]++;return base()}
       b.restoreCursor=()=>{b.roll=base;delete b.restoreCursor}
     }
     return b
   },decision(g,b){
     if(g.phase!=='tarot'&&g.phase!=='draft')return e.decision(g,b)
     if(!cached){
       const cmd=e.decision(g,b)
       if(cmd)log[b.side].push([g.tick,{...cmd}])
       return cmd
     }
     const cmd=log[b.side][cursor[b.side]]
     if(!cmd||cmd[0]>g.tick)return null
     assert.equal(cmd[0],g.tick)
     cursor[b.side]++
     return {...cmd[1]}
   }})
   const ready=(g,d,bot)=>{
     if(cached){
       hit++
       assert.equal(g.tick,log.end)
       for(const s of ['p','z']){
         const b=bot[s]
         assert.equal(cursor[s],log[s].length)
         assert.deepEqual(b.habit,log.brains[s].habit)
         for(let i=0;i<log.draws[s];i++)b.roll()
         Object.assign(b,structuredClone(log.brains[s]))
       }
     }else{
       miss++;log.end=g.tick;log.brains={}
       for(const s of ['p','z']){
         bot[s].restoreCursor()
         // draft is a completed generator, cleared by decision() on the
         // next ready frame. Its internal nodes are never used in combat.
         const {roll:random,draft,searchWeights:unused,...state}=bot[s]
         log.brains[s]=structuredClone(state)
       }
       if(reuse){
         if(store.size>=4)store.delete(store.keys().next().value)
         store.set(k,log)
       }
     }
     if(weights)bot.p.searchWeights=weights
   }
   return roll(wrap(a),seed,flip,{other:wrap(other),brief:true,ready})
 }
 return {run,stats:()=>({hit,miss})}
}