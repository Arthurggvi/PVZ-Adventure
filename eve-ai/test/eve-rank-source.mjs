import assert from 'node:assert/strict'
import {verifyRankSource} from '../tools/eve-rank-source.mjs'
const old='a'.repeat(16),via='b'.repeat(16),active='c'.repeat(16)
const baseline={rules:old,p:{gain:20,trees:[[1,2,3]]},z:{gain:0,trees:[]}}
const copy={...baseline,rules:active,lineage:[old,via],transferredFrom:via}
assert.equal(verifyRankSource(baseline,baseline,old),old)
assert.equal(verifyRankSource(baseline,copy,active),old)
for(const revised of [{rules:via},{lineage:[]},{lineage:[old]},{lineage:[via]},{transferredFrom:active},
 {z:{gain:1,trees:[]}},{p:{gain:20,trees:[[1,2,4]]}},{unknown:'ignored'}]){
  assert.throws(()=>verifyRankSource(baseline,{...copy,...revised},active))
}
console.log('Rank provenance verified')