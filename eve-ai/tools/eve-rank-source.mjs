// Provenance never changes the acceptance threshold for a single split,
// score, scaler or gain. A transferred head must keep the whole old tree.
import assert from 'node:assert/strict'

export function verifyRankSource(trained,active,rule){
  const {lineage,transferredFrom,rules,...values}=active
  assert.equal(rules,rule)
  const {rules:origin,...model}=trained
  assert(/^[0-9a-f]{16}$/.test(origin))
  assert.deepEqual(values,model,'ranker differs from the checkpoint')
  if(origin!==rule){
    assert(Array.isArray(lineage)&&lineage.includes(origin)&&lineage.includes(transferredFrom),
      'ranking checkpoint not in the installed training lineage')
    assert(transferredFrom!==rule)
  }
  return origin
}