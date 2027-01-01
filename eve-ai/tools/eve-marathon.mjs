// Historical training tail validation. Do not score these games as estimates
// or use their late decisions to rewrite an archived fitness measurement.
import fs from 'node:fs'
import path from 'node:path'
import {gunzipSync} from 'node:zlib'
import assert from 'node:assert/strict'
import {safe,engine,begin,load,roll,record} from './eve-lab.mjs'
import {checkGame} from './eve-check-game.mjs'
const [tag,epoch,index,number,candidate,from='0',side='p']=process.argv.slice(2)
const i=+epoch,j=+index,seed=+number,at=+from
assert([i,j,seed,at].every(k=>Number.isSafeInteger(k)&&k>=0))
const folder=path.join(safe(tag),'epoch-'+i),stem=path.join(folder,'extra-'+j+'-'+seed)
const history=JSON.parse(gunzipSync(fs.readFileSync(stem+'.json.gz')))
assert(history.seed===seed&&history.i===i&&history.j===j)
const {who,flip,prefix}=history
const read=f=>JSON.parse(fs.readFileSync(f))
const {league}=read(path.join(safe(tag),'manifest.json'))
const w=read(path.join(folder,'state.json')).candidates[j]
const [p,z,newer]=await Promise.all([tag,league[who],candidate].map(engine))
assert.equal(p.RULE_VERSION,newer.RULE_VERSION)
assert(['p','z','both'].includes(side))
const orders=[]
let peak=0
let moved=Infinity
const opponent={...p,decision(g,b){
 const use=side!=='z'&&g.phase==='battle'&&g.tick>=at
 const action=(use?newer:p).decision(g,b)
 if(action&&use){
   if(action.kind==='dig'){
    moved=Math.min(moved,g.tick)
    orders.push({at:(g.tick-g.start)/20,x:action.x,y:action.y,flags:[...g.targets],cash:g.p.money})
   }else if(orders.length&&!orders.at(-1).next){
    orders.at(-1).next=[(g.tick-g.start)/20,action.id||action.kind,action.x,action.y]
   }
 }
 return action
}}
const response=side==='p'?z:{...z,decision(g,b){
 return (g.phase==='battle'&&g.tick>=at?newer:z).decision(g,b)
}}
const d=roll(opponent,seed,flip,{other:response,brief:true,onBattle(g){peak=Math.max(peak,g.units.length)},coach(g,b){if(w)b.p.searchWeights=w}})
let k=0
for(;k<prefix.length&&k<d.moves.length;k++){
 if(JSON.stringify(prefix[k])!==JSON.stringify(d.moves[k]))break
}
if(k<prefix.length&&k<d.moves.length){
 const boundary=side==='p'?Math.min(moved,at||Infinity):Math.max(d.start,at)
 assert(Math.min(prefix[k][1],d.moves[k][1])>=boundary,'diverged before requested point')
}
const tools={...await load(tag,'solo/features.js'),...await load(tag,'solo/board.js')}
if(d.w)checkGame(p,d,tools)
else assert.equal(d.err.length,0)
const r={tag,i,j,seed,at,side,peak,candidate,k,prior:prefix.length,orders,finished:!!d.w,winner:d.w,seconds:d.time,inputs:d.moves.length,errors:d.err.length}
record(stem+'-'+candidate+'-'+at+(side==='p'?'':'-'+side)+'.json',r)
console.log(JSON.stringify(r))
