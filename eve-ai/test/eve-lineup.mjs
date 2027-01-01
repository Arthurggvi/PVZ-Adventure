// Private training artifacts stay under STAR_LAB. Run after eve-lineup.py.
import fs from 'node:fs'
import assert from 'node:assert/strict'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {CARDS as C, HAND_SIZE} from '../shared/cards.js'
import {RULE_VERSION} from '../shared/version.js'
import {predictMove} from '../solo/turn-order.js'
import {channels,vector} from '../tools/eve-lineup.mjs'
import {safe} from '../tools/eve-lab.mjs'
const side=(tarot,...deck)=>({deck,bans:[],tarot,reserve:[]})
const g={handSize:HAND_SIZE,
 p:side('star','sun','sunshroom','iceberg','coffee','nut','repeat','dandelion'),
 z:side('death','grave','football','bobsled','basic','explorer','rocketimp','door')}
const x=vector(g.p,g.z)
assert.equal(new Set(channels).size,channels.length)
assert.equal(x.length,channels.length)
assert(x.every(Number.isFinite))
const changed=structuredClone(g)
changed.p.deck[3]='scaredy'
assert(C.scaredy.mushroom)
assert(vector(changed.p,g.z)[channels.indexOf('p_stranded')]>0)
assert.deepEqual(x,vector({...g.p,reserve:['melon'],offers:['tower']},{...g.z,offers:[]}))
const tag=process.argv[2]
if(tag){
 const dir=safe(tag)
 const bytes=name=>fs.readFileSync(path.join(dir,name))
 const read=name=>JSON.parse(bytes(name+'.json'))
 const meta=read('calibrate'),doc=read('slates'),examples=read('parity')
 const trained=JSON.parse(bytes('line-model.js').toString().split('export const hands=')[1])
 assert.deepEqual(channels,doc.channels)
 assert.deepEqual(meta.features,channels)
 assert.equal(meta.rules,doc.rules)
 if(meta.rules!==RULE_VERSION){
   assert(process.argv.includes('--lineage'),'pass --lineage to check an inherited equivalent model')
   const {hands}=await import('../solo/line-model.js')
   assert.equal(hands.rules,RULE_VERSION)
   assert(hands.lineage.includes(meta.rules))
   const {lineage,transferredFrom,...active}=hands
   assert.deepEqual({...active,rules:meta.rules},trained)
 }
 assert.equal(meta.input,createHash('sha256').update(bytes('slates.json')).digest('hex'))
 assert.equal(trained.source,meta.input.slice(0,16))
 assert.equal(trained.rules,meta.rules)
 assert.equal(trained.width,channels.length)
 assert.equal(trained.p.gain,meta.calibrated.gain)
 assert.equal(doc.sets.length,new Set(doc.sets.map(d=>d.seed)).size)
 assert(doc.sets.every(d=>d.seed%5&&d.rows.length>=2&&d.rows.filter(q=>q.baseline).length===1))
 assert.equal(examples.length,80)
 const max=Math.max(...examples.map(([v,y])=>{
   assert(v.length===channels.length&&v.every(Number.isSafeInteger))
   return Math.abs(predictMove('p',v.map(n=>n/1000),trained)/1e6-y)
 }))
 assert(max<.000045)
 console.log(tag,doc.sets.length,'matched deals',examples.length,'probes',max)
}
console.log(channels.length,'public channels')