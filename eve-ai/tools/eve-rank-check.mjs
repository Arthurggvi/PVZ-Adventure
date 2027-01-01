// Byte-stable browser inference is verified against LightGBM's own predict(),
// not just a second traversal of the exported nodes.
import assert from 'node:assert/strict'
import path from 'node:path'
import fs from 'node:fs'
import {ranker} from '../solo/turn-model.js'
import {predictMove} from '../solo/turn-order.js'
import {axes} from '../solo/action-features.js'
import {RULE_VERSION} from '../shared/version.js'
import {verifyRankSource} from './eve-rank-source.mjs'
const tag=process.argv[2]
assert(/^\w+$/.test(tag))
const root=path.join(process.env.STAR_LAB,'rank',tag)
const read=name=>JSON.parse(fs.readFileSync(path.join(root,name+'.json'),'utf8'))
const meta=read('validation'),data=read('examples'),model=read('trees')
const isDraft=meta.signature.type==='draft'
assert.deepEqual(meta.signature.axes,isDraft?(await import('../solo/pick-features.js')).pickAxes:axes)
assert.equal(model.rules,meta.signature.rules)
if(!process.argv.includes('--snapshot')){
  assert.equal(meta.partial,false)
  const active=isDraft?(await import('../solo/pick-model.js')).draftRanker:ranker
  const source=verifyRankSource(model,active,RULE_VERSION)
  console.log('learned',source,'installed',RULE_VERSION)
}
for(const s of ['p','z']){
 let error=0
 for(const [x,v] of data[s]){
    assert.equal(x.length,meta.signature.axes.length)
    error=Math.max(error,Math.abs(predictMove(s,x.map(r=>r/1000),model)/1e6-v))
 }
 assert(data[s].length>=24&&error<.00004)
 console.log(s,data[s].length,'max gap',error)
}
