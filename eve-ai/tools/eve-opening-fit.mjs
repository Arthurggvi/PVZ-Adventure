// Search calibration only. The outcome split of a descendant is kept
// separate. All inputs are replay-verified synthetic games.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {fileURLToPath} from 'node:url'
import {data,reserved} from './eve-audit.mjs'
import {read,hash,snapshot} from './eve-snapshot.mjs'
import {pairName,safe} from './eve-lab.mjs'
import {readModel} from './eve-metrics.mjs'
import {scoreField} from '../solo/equity.js'
import {handQuality} from '../solo/composition.js'
import {deckValue} from '../solo/value.js'
import {rankHands} from '../solo/line-value.js'
import {openingBoard} from '../solo/opening-board.js'
import {logistic} from '../solo/equity-calibration.js'

const avg=(a,f)=>a.reduce((x,g)=>x+f(g),0)/a.length
const round=x=>Math.round(x*1e6)/1e6
function stats(a,f){
  const mu=avg(a,f),sigma=Math.sqrt(avg(a,r=>(f(r)-mu)**2))
  return [mu,Math.max(.001,sigma)]
}
export function fitOpening(train,side){
  assert(side==='p'||side==='z')
  assert(train.length>=16&&train.some(g=>g.y===0)&&train.some(g=>g.y===1))
  const [ma,sa]=stats(train,g=>g[side]),[mb,sb]=stats(train,g=>g.v)
  const rows=train.map(g=>({x:(g[side]-ma)/sa,y:(g.v-mb)/sb,t:g.y}))
  assert(rows.every(r=>[r.x,r.y,r.t].every(Number.isFinite)&&(r.t===1||r.t===0)))
  const w=[0,0,0]
  for(let n=0;n<320;n++){
    const grad=w.map((x,i)=>i?.025*x:0)
    for(const r of rows){
      const err=(logistic(w[0]+r.x*w[1]+r.y*w[2])-r.t)/rows.length
      grad[0]+=err;grad[1]+=err*r.x;grad[2]+=err*r.y
    }
    for(let i=0;i<3;i++)w[i]-=grad[i]
    w[1]=Math.max(0,w[1]);w[2]=Math.max(0,w[2])
  }
  const a=w[1]/sa,b=w[2]/sb,c=w[0]-ma*a-mb*b
  const score=r=>r[side]*a+r.v*b+c
  const [m,s]=stats(train,score)
  return {
    logit:[a,b,c].map(round),
    // Restore the original scale for PUCT and the coverage bonus.
    search:b?[a*sa/s,b*sa/s,ma+(c-m)*sa/s].map(round):[1,0,0]
  }
}
export function calibrationHands(packs,net){
  const scorer=scoreField(net),rows=[],seen=new Set()
  for(const name of packs){
    const pack=read(path.join(safe(name),'index.json'))
    assert.equal(pack.test,false,'opening calibration cannot use a test pack')
    assert.equal(pack.rules,net.meta.rules)
    // An exported feature-only pack might not include raw synthetic duels.
    // In that case continue using the frozen parent as the search prior.
    if(!fs.existsSync(path.join(safe(pack.tag),'audit.json')))return []
    const accepted=new Set(data(pack.tag))
    for(const f of pack.files){
      if(f.split!=='calibration')continue
      assert(reserved(f.seed)&&accepted.has(f.seed)&&!seen.has(f.seed),'invalid or repeated BP seed')
      seen.add(f.seed)
      const pair=read(pairName(pack.tag,f.seed))
      assert.deepEqual(pair.map(x=>[x.flip,x.w]),f.labels.map(([flip,y])=>[flip,y]))
      for(const m of pair){
        assert.equal(m.seed,f.seed)
        assert(!m.err.length&&(m.w==='p'||m.w==='z'))
        const g=openingBoard({p:{deck:m.dp,tarot:m.tp},z:{deck:m.dz,tarot:m.tz}})
        assert(g,'opening hand incomplete')
        const base=Math.max(-6,Math.min(6,deckValue(g.p,g.z)))*.62+handQuality(g,'p')-handQuality(g,'z')
        const v=scorer.leaf(scorer(g),0)
        rows.push({seed:f.seed,y:+(m.w==='p'),p:base+rankHands(g,{side:'p'}),z:base,v})
      }
    }
  }
  return rows
}
export function withOpening(net,rows,inherited=null){
  const ok=rows.length>=16&&rows.some(r=>r.y===0)&&rows.some(r=>r.y===1)
  if(!ok){
    if(!inherited)return net
    return {...net,policy:{...net.policy,opening:inherited}}
  }
  const p=fitOpening(rows,'p').search,z=fitOpening(rows,'z').search
  const seen=[...new Set([...(net.meta.seen||[]),...rows.map(q=>q.seed)])].sort((i,j)=>i-j)
  return {...net,meta:{...net.meta,seen,opening:{games:rows.length,corpus:hash(JSON.stringify(rows))}},
    policy:{...net.policy,opening:{share:1,p,z}}}
}
if(process.argv[1]&&fileURLToPath(import.meta.url)===path.resolve(process.argv[1])){
  const [tag,from,...packs]=process.argv.slice(2)
  assert(tag&&from&&tag!==from&&packs.length,'usage: eve-opening-fit.mjs OUT PARENT TRAIN_PACK ...')
  const model=readModel(from),rows=calibrationHands(packs,model)
  const next=withOpening(model,rows)
  assert.notEqual(next,model,'need at least 16 verified calibration games and both winners')
  const cfg=await snapshot(tag,next)
  console.log(tag,cfg.ai,next.meta.opening.games,next.policy.opening)
}
