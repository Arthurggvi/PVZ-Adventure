import assert from 'node:assert/strict'
import {PICKS, BASE} from '../shared/cards.js'
import {RULE_VERSION as rules} from '../shared/version.js'
import {channels,vector} from '../tools/eve-lineup.mjs'
import {exchanges} from '../tools/eve-exchanges.mjs'
const draft=(seed,arms,tp='death',tz='sun')=>{
 function hand(s,t,last){
    return {deck:[BASE[s],...PICKS[s].slice(0,5),PICKS[s][last]],bans:[],reserve:[],tarot:t}
 }
 return {seed,tp,tz,rows:arms.map(([p,z,w,n=1])=>({won:w,n,x:vector(hand('p',tp,p),hand('z',tz,z)).map(q=>Math.round(q*1000))}))}
}
const blocks=[draft(1,[[6,6,1],[7,6,0],[8,6,0],[6,7,0],[6,8,0],[9,9,0]]),
 draft(2,[[6,6,0],[7,6,1]]),draft(3,[[6,6,0],[7,6,1]],'strength'),
 draft(4,[[8,6,1],[8,6,0],[7,6,1]])]
const review=sets=>exchanges({rules,channels,sets})
const out=review(blocks)
assert.equal(out.eligible,3)
assert.equal(out.p.count,3)
assert.equal(out.z.count,1)
assert.equal(out.p.total,5)
assert.equal(out.z.total,3)
const x=out.p.list.find(t=>t.id===PICKS.p[6])
assert.equal(x.n,2)
assert.equal(x.own,50)
assert.equal(x.away,50)
assert.equal(x.change,0)
assert.equal(x.pairs,3)
assert.equal(out.z.list.find(t=>t.id===PICKS.z[6]).change,-100)
assert(!out.p.list.some(t=>t.id===PICKS.p[9]))
assert.equal(review([blocks[3]]).p.list.find(t=>t.id===PICKS.p[8]).own,50)
assert.throws(()=>review([...blocks,blocks[0]]))
assert.throws(()=>review([draft(5,[[6,6,1],[7,6,0]])]))
assert.deepEqual(review([draft(9,[[6,6,1],[7,7,0]])]).p.list,[])
console.log('Complete opposing deck, single exchange, strength exclusion, per-deal weighting and side symmetry OK')
