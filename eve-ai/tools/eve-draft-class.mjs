// A group starts from the same public draft node and same hidden deal.
// Replace one legal pick, leave every other ban/action to the two players.
// No comparison against a pre-scripted battle or a random deck.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {isMainThread,workerData} from 'node:worker_threads'
import {createHash} from 'node:crypto'
import {safe,engine,load,roll,dispatch,serve,record,begin} from './eve-lab.mjs'
import {replay} from './eve-audit.mjs'
import {pickVector,pickAxes} from '../solo/pick-features.js'
import {RULE_VERSION} from '../shared/version.js'
const [name,basis,baseline,start,n,cpu]=process.argv.slice(2)
const cfg=isMainThread?{name,basis,baseline,start:+start,n:+n}:workerData
const dir=safe(cfg.name),file=i=>path.join(dir,'blocks',i+'.json')
const a=await engine(cfg.basis),b=await engine(cfg.baseline)
assert(a.RULE_VERSION===RULE_VERSION&&a.RULE_VERSION===b.RULE_VERSION)
const read=f=>JSON.parse(fs.readFileSync(f))
if(!isMainThread){
 const tools={...await load(cfg.basis,'solo/board.js'),...await load(cfg.basis,'solo/features.js')}
 const {pickError}=await load(cfg.basis,'shared/draft.js')
 const {opening}=await load(cfg.basis,'solo/opening.js')
 const {explore}=await load(cfg.basis,'solo/frontier.js')
 const {composition}=await load(cfg.basis,'solo/composition.js')
 const C=a.CARDS
 serve(seed=>{
  const j=seed-cfg.start,s=j%2?'z':'p',seat=+(s==='z'),flip=(j>>1)&1
  const other=(j>>2)&1?a:b,entry=seat?other:a,foe=seat?a:other
  const at=4+(j>>3)%3
  let panel,tarot,tick
  const simulate=pick=>roll(entry,seed,flip,{other:foe,brief:true,pick})
  let q=0
  const recorded=simulate((g,t,id)=>{
   if(t!==s||++q!==at)return
   const x=composition(g,s,true),order=opening(g,s,3,()=>.5,null,7)
   explore(g,s,order,7)
   tick=g.tick;tarot=g[s].tarot
   // A near prior and an economically distinct alternative. Avoid
   // dangling prerequisite picks that no future slot could activate.
   const pool=order.filter(r=>r.id!==id&&r.score>-95&&!pickError(g,s,r.id)&&
      (!C[r.id].requires||x.hand.includes(C[r.id].requires))&&
      (!C[r.id].mushroom||x.hand.includes('coffee')||C[r.id].cost===0))
   if(!pool.length)return
   const second=pool[0].id,pivot=C[id].cost>a.START_FUNDS
   const alt=pool.filter(r=>r.id!==second&&(C[r.id].cost>a.START_FUNDS)!==pivot)
   const third=alt[Math.min(alt.length-1,(j>>5)%3)]?.id||pool[1]?.id
   const keys=[id,second,...(third?[third]:[])]
   panel=keys.map(k=>{
     const input=pickVector(g,s,x,k)
     assert(input.length===pickAxes.length&&input.every(Number.isFinite))
     return {id:k,x:input.map(z=>Math.round(1000*z)/1000)}
   })
  })
  const rows=[]
  const measurements=[]
  if(panel&&recorded.w&&!recorded.err.length){
    const results=[]
    for(const item of panel){
      let i=0
      const game=results.length===0?recorded:simulate((g,t,id)=>{
        if(s===t&&++i===at){
          assert.equal(id,panel[0].id)
          assert.equal(g.tick,tick)
          return item.id
        }
      })
      if(!game.w||game.err.length)break
      assert.deepEqual(game.moves.filter(v=>v[1]<tick),recorded.moves.filter(v=>v[1]<tick))
      assert(game['d'+s].includes(item.id))
      replay(a,begin(a,seed,flip),game,tools)
      results.push(game.w===s?1:-1)
      const used=game.profile.filter(r=>r[1]===s&&r[2]===item.id)
      measurements.push([item.id,used.length,used[0]?.[3]??null])
    }
    if(results.length===panel.length)rows.push({s,i:at,dt:tick,why:tarot,
      obs:[{mode:'match',values:results,ends:results}],list:panel.map(v=>v.x),measurements})
  }
  record(file(seed),{seed,holdout:seed%5===0,rows})
  return s+'/'+at+'/'+(rows[0]?.obs[0].ends.join(',')||'skip')
 })
}else{
 assert(Number.isSafeInteger(cfg.start)&&cfg.start>0&&Number.isSafeInteger(cfg.n)&&cfg.n>0)
 const seeds=Array.from({length:cfg.n},(_,i)=>i+cfg.start)
 const rev=createHash('sha256').update(fs.readFileSync(new URL(import.meta.url)))
     .update(fs.readFileSync(new URL('../solo/pick-features.js',import.meta.url))).digest('hex').slice(0,16)
 const manifest={...cfg,rules:RULE_VERSION,rev,seeds,ai:a.AI_VERSION,opponent:b.AI_VERSION,axes:pickAxes}
 const f=path.join(dir,'manifest.json')
 fs.mkdirSync(path.join(dir,'blocks'),{recursive:true})
 if(fs.existsSync(f))assert.deepEqual(read(f),manifest)
 else record(f,manifest)
 await dispatch(new URL(import.meta.url),seeds.filter(i=>!fs.existsSync(file(i))),+cpu||5,cfg,24)
 const rows=seeds.flatMap(i=>read(file(i)).rows)
 console.log('valid',rows.length,'of',seeds.length,'disagreements',rows.filter(q=>new Set(q.obs[0].ends).size>1).length,
   'matches',rows.reduce((n,r)=>n+r.list.length,0))
}
