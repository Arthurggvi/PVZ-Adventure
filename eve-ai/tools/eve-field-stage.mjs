// Stage a trained board-value term in a private arena. Only model inputs,
// numeric layers and compact provenance reach browser code.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {safe,engine,load} from './eve-lab.mjs'
import {RULE_VERSION} from '../shared/version.js'
import {CARDS} from '../shared/cards.js'
import {nets} from '../solo/weights.js'
import {rowNames,globalCount} from './eve-formation.mjs'
const [tag,base,amount='1',part='both']=process.argv.slice(2)
const weight=+amount
assert(weight>0&&weight<=3&&['p','z','both'].includes(part))
const read=(root,name)=>JSON.parse(fs.readFileSync(path.join(safe(root),name+'.json')))
const prior=await engine(base)
const model=read(tag,'model'),bank=read(model.source,'bank'),issued=read(model.source,'summary')
assert.equal(issued.input,model.input)
assert.equal(model.rules,prior.RULE_VERSION)
assert.equal(model.ai,prior.AI_VERSION)
assert.equal(model.ai,bank.ai)
assert.equal(model.rules,bank.rules)
assert.deepEqual(CARDS,prior.CARDS)
assert.deepEqual(rowNames,bank.rowNames)
assert.equal(globalCount,bank.globalCount)
assert.equal(model.shared,bank.globalCount)
assert.equal(model.local,rowNames.length)
assert.equal(model.rows,bank.rows)
assert.equal(model.scale,bank.scale)
const teacher=(await load(base,'solo/weights.js')).nets
assert.deepEqual(teacher.draft,nets.draft)
assert.deepEqual(teacher.field,nets.field)
assert.equal(nets.version,RULE_VERSION)
if(model.rules!==RULE_VERSION){
 assert(nets.lineage?.includes(model.rules),'not the frozen anchor')
}
const text=f=>fs.readFileSync(f,'utf8').replaceAll('\r\n','\n')
const h=createHash('sha256')
for(const file of ['eve-fieldbank','eve-formation','eve-lab'])h.update(fs.readFileSync(new URL('./'+file+'.mjs',import.meta.url)))
assert.equal(bank.hash,h.digest('hex'))
for(const name of ['features','finance','harvest','board']){
 const loc='solo/'+name+'.js'
 assert.equal(text(path.join(safe(base),loc)),text(loc))
}
const write=(file,body)=>fs.writeFileSync(file,body)
const installed={...model,active:RULE_VERSION,weight,part}
const head='// Grouped lane predictions from tools/eve-field.py.\nexport const positionModel='
if(!model.refit)assert(process.argv.includes('--trial'),'use refit weights')
if(model.refit)assert(read(tag,'reserved').source===createHash('sha256').update(fs.readFileSync(path.join(safe(tag),'model.json'))).digest('hex'))
if(process.argv.includes('--save')){
 for(const name of ['field-infer','formation'])write('solo/'+name+'.js',text(new URL('./eve-'+name+'.mjs',import.meta.url)).replaceAll("from '../solo/","from './"))
 write('solo/field-weights.js',head+JSON.stringify(installed)+'\n')
}
console.log(tag,model.epoch,model.refit,'active',RULE_VERSION,weight,part)
