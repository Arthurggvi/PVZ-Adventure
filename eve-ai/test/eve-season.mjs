import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'
import * as cards from '../shared/cards.js'
import {sliceOf,interval,signedWins,editSpec,claimChunk} from '../tools/eve-season.mjs'

test('250,000 matches in arbitrary disjoint shards exactly cover 125,000 seeds',()=>{
 const pairs=125000,count=73,n=Math.ceil(pairs/count)
 for(const nodes of [1,3,127]){
  const seen=new Uint8Array(pairs)
  for(let j=0;j<nodes;j++)for(const i of sliceOf(n,j,nodes))
    for(let k=i*count;k<Math.min(pairs,(i+1)*count);k++)seen[k]++
  assert.ok(seen.every(n=>n===1))
 }
 assert.throws(()=>sliceOf(1,2,2))
})
test('large matched samples use a pair statistic, half-splits counted only once',()=>{
 assert.equal(signedWins(0,0),1)
 assert.equal(signedWins(50000,50000),1)
 assert.equal(signedWins(29,30),1)
 assert.ok(Math.abs(signedWins(6,0)-1/32)<1e-12)
 assert.ok(Math.abs(signedWins(21,8)-.0241195447742939)<1e-10)
 const p=signedWins(50500,49500)
 assert.ok(p>0.001&&p<.002)
 assert.equal(p,signedWins(49500,50500))
 assert.equal(interval(0,0,0).mean,null)
 assert.equal(interval(1,.5,.25).lo,null)
 const t=interval(50000,.5,12500)
 assert.deepEqual(t,{n:50000,lo:.5,hi:.5,mean:.5})
})
test('economic probes change exactly one real selection parameter',()=>{
 const before=JSON.stringify(cards.CARDS)
 assert.deepEqual(editSpec('pea:cost:0',cards),{side:'p',field:'cost',id:'pea',from:cards.CARDS.pea.cost,to:0})
 assert.equal(editSpec('basic:cd:8.15',cards).to,8.15)
 for(const raw of ['pea:cost:NaN','pea:cd:0','pea:cd:8.17','pea:cost:-1','pea:cost:1:2',
   'pea:initial:20','../pea:cost:99','sun:cost:20','constructor:cost:90','pea:cost:'+cards.CARDS.pea.cost])
  assert.throws(()=>editSpec(raw,cards),raw)
 assert.equal(JSON.stringify(cards.CARDS),before)
})
test('an overlapping partition cannot claim an in-flight chunk',()=>{
 const root=process.env.STAR_LAB
 assert.ok(root&&path.isAbsolute(root),'set STAR_LAB')
 const file=path.join(root,'test-season-'+process.pid+'.lease')
 const release=claimChunk(file)
 try{
   assert.ok(release)
   assert.equal(claimChunk(file),null)
   const note=JSON.parse(fs.readFileSync(file))
   assert.equal(note.pid,process.pid)
   assert.equal(note.host,os.hostname())
 }finally{release?.()}
 assert.ok(!fs.existsSync(file))
 const retry=claimChunk(file)
 assert.ok(retry);retry()
})

import {packageFor,legalAnchor} from '../tools/eve-season.mjs'
test('a conditional tuning trial spends normal picks, respects bans, and accounts for upgrade hosts',()=>{
 const spec={side:'p',id:'electric'},plan=packageFor(cards,spec,5)
 assert.deepEqual(plan.cards,['pea','electric'])
 assert.throws(()=>packageFor(cards,spec,1))
 assert.deepEqual(packageFor(cards,{side:'p',id:'gloom'},6).cards,['coffee','fume','gloom'])
 const g={draftAction:'pick',p:{deck:['sun'],bans:[]}}
 const play=legalAnchor(plan,()=>false)
 for(let n=1;n<=3;n++){
    assert.equal(play(g,'z'),undefined)
    assert.equal(play(g,'p'),undefined)
 }
 assert.equal(play(g,'p'),'pea')
 g.p.deck.push('pea')
 assert.equal(play(g,'p'),'electric')
 assert.equal(play(g,'p'),undefined)
 g.p.bans=['electric'];g.p.deck=['sun']
 const banned=legalAnchor(plan,()=>false)
 for(let n=1;n<=6;n++)assert.equal(banned(g,'p'),undefined)
})
