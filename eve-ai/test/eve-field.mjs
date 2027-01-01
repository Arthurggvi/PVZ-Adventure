import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {safe} from '../tools/eve-lab.mjs'
import {evaluator} from '../tools/eve-field-infer.mjs'
import {formation,rowNames,globalCount} from '../tools/eve-formation.mjs'
import {createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {perception} from '../solo/perception.js'
import {inspect} from '../solo/board.js'
import {revenue} from '../solo/features.js'
import {ROWS,TICK_RATE as H} from '../shared/cards.js'
const g=createMatch('public-board',{fixed:true})
g.phase='battle';g.start=g.tick=100;setupField(g)
const vector=(g,s)=>{
  const v=perception(g,s),o=inspect(v),x=formation(v,o,revenue(v,o))
  assert(x.length===globalCount+ROWS*rowNames.length&&x.every(Number.isFinite))
  return x
}
const p=vector(g,'p'),z=vector(g,'z')
const u=summoned(g,'basic',6,0,H*2)
assert.deepEqual(vector(g,'p'),p)
assert.notDeepEqual(vector(g,'z'),z)
u.born=g.tick
assert.notDeepEqual(vector(g,'p'),p)
const clean=vector(g,'p')
const alt=structuredClone(g)
alt.rng=577;alt.seed=1001;alt.skyCS=12;alt.botSkyCS=93;alt.z.offers=['star']
assert.deepEqual(vector(alt,'p'),clean)
console.log('Public features',globalCount,ROWS,rowNames.length)
if(process.argv[2]){
 const tag=process.argv[2],dir=safe(tag),read=k=>JSON.parse(fs.readFileSync(path.join(dir,k+'.json')))
 const model=read('model'),tests=read('examples'),run=evaluator(model)
 const summary=JSON.parse(fs.readFileSync(path.join(safe(model.source),'summary.json')))
 assert.equal(summary.input,model.input)
 const {rows,local,shared}=model
 assert.deepEqual([rows,local,shared],[ROWS,rowNames.length,globalCount])
 assert.equal(tests.length,96)
 let dy=0,dr=0
 const aux=new Float64Array(rows*2),mirrored=new Float64Array(rows*2)
 const vectors=tests.map(([q,y,risks])=>{
   const x=q.map(v=>v/model.scale)
   const v=run(x,aux)
   dy=Math.max(dy,Math.abs(v-y))
   for(let i=0;i<aux.length;i++)dr=Math.max(dr,Math.abs(aux[i]-risks[i>>1][i%2]))
   const reflected=x.slice(0,shared)
   for(let j=rows-1;j>=0;j--)reflected.push(...x.slice(shared+j*local,shared+(j+1)*local))
   assert(Math.abs(run(reflected,mirrored)-v)<1e-9)
   for(let j=0;j<rows;j++)for(let i=0;i<2;i++)assert(Math.abs(aux[2*j+i]-mirrored[2*(rows-1-j)+i])<1e-9)
   assert.equal(run(x),v)
   return x
 })
 assert(dy<.0001&&dr<.0001)
 let sum=0
 for(let i=0;i<700;i++)sum+=run(vectors[i%vectors.length])
 const t=performance.now()
 for(let i=0;i<10000;i++)sum+=run(vectors[i%vectors.length])
 console.log('max error',dy,dr,'inference us',((performance.now()-t)/10).toFixed(2),'sum',sum.toFixed(3))
}