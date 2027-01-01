import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch,act,advance} from '../shared/match.js'
import {position} from '../solo/position.js'
import {scoreField} from '../solo/equity.js'
import {draftView} from '../evaluation/draft-view.js'
import {DRAFT_SAMPLES,draftTree,draftEstimate,draftSignals} from '../evaluation/draft.js'
import {draftStream,latestDraft} from '../evaluation/draft-stream.js'
import {openingPercent,ratingGap} from '../evaluation/pregame.js'
const score=scoreField(position)
function draw(p='sun',z='death'){
  const g=createMatch('room')
  g.p.tarot=p;g.z.tarot=z
  return g
}
test('Two public seats are rated, hidden cards and private locks never leak',()=>{
  const v=createMatch('test')
  const publicView=draftView(v)
  assert.equal(openingPercent(.5,400),91)
  assert.equal(openingPercent(.5,-400,1),50)
  const s={p:{elo:1511},z:{elo:1480}}
  assert.equal(ratingGap(s),31)
  assert.equal(ratingGap({...s,solo:true}),0)
  assert.equal(ratingGap({...s,p:{}}),0)
  v.p.offers=['world','star','sun']
  act(v,'p',{kind:'tarot',id:'world'})
  v.p.reserve=['pea','snow'];v.z.reserve=['imp']
  v.tick+=13;v.rng=777;v.seed=42
  assert.deepEqual(draftView(v),publicView)
  const plan=draftStream(score,position.draft).start(v)
  assert.equal(plan.step(),true)
  const out=plan.finish()
  assert.equal(out.stage,'sealed')
  assert.equal(out.chance,position.draft?.base??.5)
  assert.equal(out.scored,0)
})
for(const [p,z] of [['sun','death'],['world','world'],['tower','strength']]){
  test('Exact odds at every visible prefix, including reserve and rewind '+p+'/'+z,()=>{
    const g=draw(p,z),run=draftStream(score,position.draft)
    let steps=0,reused=0
    function runOne(){
      const v=draftView(g)
      const plan=run.start(v)
      while(!plan.step()){}
      const out=plan.finish(),tree=draftTree(v,score)
      assert.equal(out.stage,tree.stage)
      assert.equal(out.progress,tree.progress)
      assert.equal(out.chance,draftEstimate(draftSignals(tree,score),position.draft))
      assert.equal(out.p+out.z,100)
      if(steps++===1)assert.equal(out.reused,DRAFT_SAMPLES)
      reused+=out.reused
    }
    while(g.phase!=='ready'){
      runOne()
      advance(g,g.until-g.tick)
    }
    assert.ok(reused>=DRAFT_SAMPLES)
    assert.ok(steps>=21)
    Object.assign(g,draw(p,z));runOne()
  })
}
test('A single queue cancels an obsolete sample, respects a battle handoff and recovers from a malformed request',()=>{
  const outputs=[],tasks=[]
  let n=0
  const send=latestDraft(score,position.draft,task=>tasks.push(task),x=>outputs.push(x),()=>n+=6)
  const v=draw()
  send({id:-1,draft:v});tasks.shift()()
  for(let id=-2;id>=-12;id--)send({id,draft:draw('world','star')})
  assert.equal(tasks.length,1)
  while(tasks.length)tasks.shift()()
  assert.deepEqual(outputs.map(d=>d.id),[-12])
  assert.equal(outputs[0].stage,'reveal')
  send({id:-13,draft:draw()});tasks.shift()();send(null)
  while(tasks.length)tasks.shift()()
  assert.equal(outputs.length,1)
  send({id:-14,draft:{}})
  tasks.shift()()
  assert.deepEqual(outputs[1],{id:-14,unavailable:true})
  send({id:-15,draft:v})
  while(tasks.length)tasks.shift()()
  assert.equal(outputs[2].id,-15)
  assert.equal(outputs[2].reused,0)
})
