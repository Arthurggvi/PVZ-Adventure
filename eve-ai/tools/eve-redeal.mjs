// Counterfactual tarot choices on preselected, legal training offers only.
// Rerun all bans and all battle actions with common randomness.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {isMainThread,workerData} from 'node:worker_threads'
import {safe,record,engine,dispatch,serve,roll,pairName} from './eve-lab.mjs'
import {verified} from './eve-audit.mjs'
import {signed} from './eve-crossover.mjs'
const target=(tag,o)=>path.join(safe(tag),'redeal',[o.side,o.from,o.to,o.seed,o.flip].join('-')+'.json')
if(isMainThread){
 const [tag,cpu,...sets]=process.argv.slice(2)
 const data=[...verified(tag)]
 if(sets.length===1&&sets[0]==='--all'){
   sets.length=0
   const tests=new Set()
   for(const d of data)for(const side of ['p','z']){
     const from=d['t'+side]
     for(const to of d.offers[+(side==='z')])if(to!==from)tests.add([side,from,to].join('-'))
   }
   sets.push(...tests)
 }
 const output=path.join(safe(tag),'redeal');fs.mkdirSync(output,{recursive:true})
 const all=[]
 for(const pair of sets){
   const [side,from,to]=pair.split('-')
   assert(['p','z'].includes(side)&&[from,to].every(s=>/^[a-z]+$/.test(s)))
   for(const d of data)if(d['t'+side]===from&&d.offers[+(side==='z')].includes(to)){
     all.push({side,from,to,seed:d.seed,flip:d.flip,pair})
   }
 }
 await dispatch(new URL(import.meta.url),all.filter(o=>!fs.existsSync(target(tag,o))),+cpu,{tag,task:'tarot'},50)
 for(const pair of sets){
   const cases=all.filter(o=>o.pair===pair).map(o=>JSON.parse(fs.readFileSync(target(tag,o)))).filter(o=>!o.errors&&o.w)
   const win=cases.filter(o=>o.w===o.side).length,gain=cases.filter(o=>o.w===o.side&&o.old!==o.side).length,lost=cases.filter(o=>o.w!==o.side&&o.old===o.side).length
   // Two orientations are correlated. Count decisive seeds for the
   // matched sign test, but show game-level wins separately.
   const pairs=new Map()
   for(const d of cases)pairs.set(d.seed,(pairs.get(d.seed)||0)+Number(d.w===d.side)-Number(d.old===d.side))
   const plus=[...pairs.values()].filter(x=>x>0).length
   const minus=[...pairs.values()].filter(x=>x<0).length
   console.log({pair,n:cases.length,win,gain,lost,plus,minus,p:signed(plus,minus)})
 }
}else{
 const {tag}=workerData,e=await engine(tag)
 serve(o=>{
   const {seed,flip,side,to}=o
   const old=JSON.parse(fs.readFileSync(pairName(tag,seed)))[flip]
   const game=roll(e,seed,flip,{brief:true,tarot:{[side]:to}})
   assert.deepEqual(old.offers,game.offers);assert.equal(game['t'+side],to)
   assert.equal(old['t'+e.others(side)],game['t'+e.others(side)])
   record(target(tag,o),{...o,old:old.w,w:game.w,errors:game.err.length,moves:game.moves})
 })
}
