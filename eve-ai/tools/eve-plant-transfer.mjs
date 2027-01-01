// Stage a reviewed plant-only release and carry learned priors forward.
// This never derives a proposed balance change from a win count. Require
// the operator to spell out every value. Regenerate physical measurements
// (lanes, promotion, pressure, screens) before writing learned metadata.
// Run in a private staging copy. Source mirrors stay read-only.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {safe,engine,load} from './eve-lab.mjs'
import {RULE_VERSION} from '../shared/version.js'
import {CARDS,PICKS,HAND_SIZE,START_FUNDS,ROWS,GOAL} from '../shared/cards.js'
import {features} from '../solo/features.js'
import {axes} from '../solo/action-features.js'
import {pickAxes} from '../solo/pick-features.js'
import {channels} from '../solo/line-features.js'

const [tag,tuning]=process.argv.slice(2)
assert(tag&&tuning,'expected a frozen baseline and card.field=value list')
const save=process.argv.includes('--save')
const old=await engine(tag)
const origin=path.join(safe(tag),'shared')
const read=f=>fs.readFileSync(f,'utf8').replaceAll('\r\n','\n')
const list=dir=>fs.readdirSync(dir).filter(f=>f.endsWith('.js')&&f!=='version.js').sort()
assert.deepEqual(PICKS,old.PICKS)
assert.deepEqual([HAND_SIZE,START_FUNDS,ROWS,GOAL],[old.HAND_SIZE,100,5,old.GOAL])
assert.equal(old.START_FUNDS,100)
const source=old.RULE_VERSION
assert.equal(source,'2779e5fff8b6e0fe')
const files=list(origin)
assert.deepEqual(files,list('shared'))
const before=createHash('sha256'),after=createHash('sha256')
const changes=[]
for(const k of files){
 const a=read(path.join(origin,k)),b=read('shared/'+k)
 if(a!==b)changes.push(k)
 before.update(k+'\0').update(a)
 after.update(k+'\0').update(b)
}
const retained=read(path.join(origin,'tarot.js'))
const tuneSun=old.SUN_DISCOUNT===6
assert(tuneSun||old.SUN_DISCOUNT===4)
assert.equal(read('shared/tarot.js'),tuneSun?retained.replace('export const SUN_DISCOUNT=6','export const SUN_DISCOUNT=4'):retained)
assert.deepEqual(changes,[...(tuneSun?['tarot.js']:[]),...(tuning==='none'?[]:['touch.js'])])
assert.equal(before.digest('hex').slice(0,16),source)
assert.equal(after.digest('hex').slice(0,16),RULE_VERSION)
const original=await load(tag,'shared/touch.js')
const modified=await import('../shared/touch.js')
assert.deepEqual(modified.TOUCH,original.TOUCH)
assert.deepEqual(modified.OPENING_LANES,original.OPENING_LANES)
const changed=new Set(),expected=structuredClone(old.CARDS)
for(const op of (tuning==='none'?[]:tuning.split(','))){
 const m=/^([A-Za-z0-9]+)\.(cost|damage|cd|initial)=(\d+(?:\.\d+)?)$/.exec(op)
 assert(m,op)
 const [,id,key,value]=m,d=expected[id]
 assert(d?.side==='p'&&Number.isFinite(d[key]))
 const field=id+'.'+key
 assert(!changed.has(field))
 assert(+value!==d[key]&&+value>=0&&+value<1000)
 if(key==='damage')assert(+value>0&&Number.isInteger(+value))
 if(key==='cd')assert(+value>0)
 changed.add(field)
 if(original.TOUCH[id])d.touch=false
 d[key]=Number(value)
}
assert.equal(Object.getPrototypeOf(CARDS),Object.getPrototypeOf(old.CARDS))
assert.deepEqual(structuredClone(CARDS),expected)
for(const [k,vector,file] of [['features',features,'features'],['axes',axes,'action-features'],['pickAxes',pickAxes,'pick-features'],['channels',channels,'line-features']]){
  assert.deepEqual((await load(tag,'solo/'+file+'.js'))[k],vector)
}
const physical=['screens','lanes','pressure','promotion-data']
const learned=['capacity','experts','policy','teacher','weights','rival-prior','turn-model','pick-model','line-model','field-weights']
const pending=[]
for(const id of physical.concat(learned)){
 const f='solo/'+id+'.js',s=read(f)
 const start=s.indexOf('=',s.indexOf('export const '))+1
 assert(start>0)
 const head=JSON.parse(s.slice(start))
 const key=id==='weights'?'version':id==='field-weights'?'active':'rules'
 if(physical.includes(id)){
    assert.equal(head[key],RULE_VERSION,'regenerate '+id+' on the staged rules')
    continue
 }
 if(id==='line-model')assert.equal(head.width,channels.length)
 if(head[key]===RULE_VERSION){
    assert(head.lineage?.includes(source))
    continue
 }
 assert.equal(head[key],source,id)
 head.lineage=[...new Set([...(head.lineage||[]),head.transferredFrom,head[key]].filter(Boolean))]
 head.transferredFrom=source
 head[key]=RULE_VERSION
 const title=s.slice(0,start).replace('with identical card stats','as a prior before the plant update')
 pending.push([f,title+JSON.stringify(head)+'\n'])
}
// This prior depends on the barrier value in shared/field.js. That file
// must be byte-identical above. The live card damage is read on each turn.
const paper=read('solo/paper.js')
assert(paper.includes(source)||paper.includes(RULE_VERSION))
if(paper.includes(source))pending.push(['solo/paper.js',paper.replaceAll(source,RULE_VERSION)])
if(save)for(const [f,content] of pending)fs.writeFileSync(f,content)
console.log(tag,source,RULE_VERSION,tuning,save?'staged':'dry run',pending.length)
