// Offline, allow-listed transfer of the pre-promotion prior. No games,
// labels, trajectories or rank deltas enter the new league from here.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {safe,engine,load} from './eve-lab.mjs'
import {stamp,hash} from './eve-snapshot.mjs'
import {positionFile} from './eve-metrics.mjs'
import {RULE_VERSION} from '../shared/version.js'
import {units,seconds} from '../shared/promotion-book.js'
import {CARDS,PICKS,HAND_SIZE,START_FUNDS,ROWS,GOAL} from '../shared/cards.js'
import {scoreField} from '../solo/equity.js'

const [tag]=process.argv.slice(2)
const save=process.argv.includes('--save')
const timing=RULE_VERSION==='0a120fde5cbae348'
const careerRules='cf729d1ee4e11776',careers=RULE_VERSION===careerRules
const expected=careers?careerRules:timing?'0a120fde5cbae348':'0decdf7c3c0704d3'
const source=careers?'0a120fde5cbae348':timing?'0decdf7c3c0704d3':'db28ef89e52db486'
const read=f=>fs.readFileSync(f,'utf8').replaceAll('\r\n','\n')
const old=await engine(tag)
assert.equal(stamp('shared'),expected,'unreviewed rule changes')
assert.equal(stamp(path.join(safe(tag),'shared')),source)
assert.equal(RULE_VERSION,expected)
assert.equal(old.RULE_VERSION,source)
if(timing){
  const list=fs.readdirSync('shared').filter(name=>name.endsWith('.js')&&name!=='version.js').sort()
  const previous=name=>read(path.join(safe(tag),'shared',name))
  assert.deepEqual(list.filter(name=>read('shared/'+name)!==previous(name)),['chess.js','promotion-book.js'])
  assert.equal(read('shared/promotion-book.js'),previous('promotion-book.js').replace('seconds = [8,16,32,64]','seconds = [10,20,40,80]'))
}
if(careers){
  const previous=await load(tag,'shared/promotion-book.js')
  assert.deepEqual(seconds,[10,20,40,80])
  assert.deepEqual(seconds,previous.seconds)
  assert.deepEqual(Object.keys(units),Object.keys(previous.units))
  assert.equal(Object.keys(units).length,120)
  assert.equal(Object.values(units).filter(v=>v.career).length,52)
  for(const [id,v] of Object.entries(units)){
    assert.equal(v.steps.length,4)
    assert(!CARDS[id].boss)
    if(!v.career)assert.deepEqual(v,previous.units[id],id)
  }
}
assert.deepEqual(structuredClone(old.CARDS),structuredClone(CARDS))
assert.deepEqual(PICKS,old.PICKS)
assert.deepEqual([HAND_SIZE,START_FUNDS,ROWS,GOAL],[old.HAND_SIZE,old.START_FUNDS,5,old.GOAL])
assert(read('shared/field.js').includes("if(v.key==='neonpaper'&&v.armor>0)n=Math.max(0,n-50)"))
const parent=path.join(safe(tag),'solo')
// Check the inputs themselves as well as their dimensions. Preserve the
// reviewed rollout fix, independently of the network used for training.
for(const name of ['features','line-features','pick-features','action-features','equity-input','formation','field-infer','public-view','equity','board','equity-calibration']){
  const rel=name+'.js'
  assert.ok(read('solo/'+rel)===read(path.join(parent,rel)),rel+' changed')
}
const pending=[]
for(const name of ['screens','lanes','pressure','promotion-data','capacity','experts','policy','teacher','weights','rival-prior','turn-model','pick-model','line-model','field-weights','campaign-model']){
  const file='solo/'+name+'.js',s=read(file),prefix=s.indexOf('=',s.indexOf('export const '))+1
  const head=JSON.parse(s.slice(prefix))
  const key=name==='weights'?'version':name==='field-weights'?'active':'rules'
  if(['screens','lanes','pressure','promotion-data'].includes(name)){
    assert.equal(head[key],expected,'regenerate '+name)
    if(careers){
      if(name==='promotion-data'){
        const revision=createHash('sha256').update(fs.readFileSync(new URL('eve-probe.mjs',import.meta.url)))
          .update(fs.readFileSync(new URL('eve-promote.mjs',import.meta.url))).update(expected).digest('hex').slice(0,16)
        assert.equal(head.revision,revision)
        assert.equal(head.count,125400)
        assert.deepEqual(Object.keys(head.p),PICKS.p.filter(k=>k!=='coffee'))
        assert.deepEqual(Object.keys(head.z),PICKS.z)
        for(const [side,foe] of [['p','z'],['z','p']])for(const row of Object.values(head[side])){
          assert.equal(Buffer.from(row,'base64').length,4*Object.keys(head[foe]).length)
        }
      }else if(name==='pressure'){
        assert.equal(head.levelCount,4*head.count)
        assert.deepEqual(Object.keys(head.entries),Object.keys(head.levels))
      }else if(name==='lanes'){
        assert.deepEqual(Object.keys(head.matrix),PICKS.p)
        assert.deepEqual(head.z,PICKS.z)
      }else assert.equal(Object.keys(head.through).length,21)
    }
    if(timing){
      const prev=read(path.join(parent,name+'.js'))
      const archived=JSON.parse(prev.slice(prev.indexOf('=',prev.indexOf('export const '))+1))
      const compare={...head,[key]:source}
      if(name==='promotion-data'){
        // The probe cache key includes the rule version. Verify both cache
        // identities from the generator, then compare every measured pair.
        const revisionFor=id=>createHash('sha256').update(fs.readFileSync(new URL('eve-probe.mjs',import.meta.url)))
          .update(fs.readFileSync(new URL('eve-promote.mjs',import.meta.url))).update(id).digest('hex').slice(0,16)
        assert.equal(head.revision,revisionFor(expected))
        assert.equal(archived.revision,revisionFor(source))
        compare.revision=archived.revision
      }
      assert.deepEqual(compare,archived,'unexpected change to combat measurement '+name)
    }
    continue
  }
  const original=read(path.join(parent,name+'.js'))
  if(head[key]===expected){
    assert.equal(head.transferredFrom,source)
    assert(head.lineage.includes(source))
    continue
  }
  assert.ok(s===original,name+' modified')
  assert.equal(head[key],source,name)
  head.lineage=[...new Set([...(head.lineage||[]),head.transferredFrom,source].filter(Boolean))]
  head.transferredFrom=source
  head[key]=expected
  pending.push([file,s.slice(0,prefix)+JSON.stringify(head)+'\n'])
}
const paper=read('solo/paper.js'),prior=read(path.join(parent,'paper.js'))
assert.ok(prior===paper||prior.replaceAll(source,expected)===paper)
if(paper===prior)pending.push(['solo/paper.js',prior.replaceAll(source,expected)])
const previous=(await load(tag,'solo/position.js')).position
assert.equal(previous.meta.rules,source)
assert.equal(previous.meta.schema,'bcd5cf4f397b2210879d75dd3db9220c7a0d29f1a8051bb4b82c751f70ff38eb')
const net=structuredClone(previous)
net.meta={...previous.meta,rules:expected,transferredFrom:source,
  transferredWeights:hash(JSON.stringify(previous.members)),priorGames:previous.meta.games,
  priorCalibrationGames:previous.draft?.games||0,currentGames:0}
if(timing||careers)net.meta.lineage=[...new Set([...(previous.meta.lineage||[]),previous.meta.transferredFrom,source].filter(Boolean))]
scoreField(net)
if(positionFile(net)!==read('solo/position.js')){
 const now=(await import('../solo/position.js')).position
 assert.equal(now.meta.rules,source,'refusing to replace a trained model')
 pending.push(['solo/position.js',positionFile(net)])
}
if(save)for(const [file,text] of pending)fs.writeFileSync(file,text)
console.log(tag,source,expected,save?'staged':'dry run',pending.length)
