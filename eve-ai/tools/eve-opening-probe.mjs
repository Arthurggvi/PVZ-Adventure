import fs from 'node:fs'
import path from 'node:path'
import {fileURLToPath} from 'node:url'
import assert from 'node:assert/strict'
import {data,reserved} from './eve-audit.mjs'
import {read} from './eve-snapshot.mjs'
import {record,pairName,safe} from './eve-lab.mjs'
import {readModel} from './eve-metrics.mjs'
import {calibrate,quality} from './eve-odds-calibrate.mjs'
import {scoreField} from '../solo/equity.js'
import {handQuality} from '../solo/composition.js'
import {deckValue} from '../solo/value.js'
import {rankHands} from '../solo/line-value.js'
import {openingBoard} from './eve-opening-value.mjs'
const same=fn=>g=>({seed:g.seed,y:g.y,x:[{raw:fn(g),age:0}]})
export function openingProbe(name,training,check,tags){
  const names=['draft','priors','priorsZ',...tags]
  const evaluators=tags.map(id=>scoreField(readModel(id)))
  const seen=new Set()
  const series=(src,fit)=>src.flatMap(t=>data(t).filter(k=>!fit||reserved(k)).flatMap(k=>{
    assert(!seen.has(k))
    seen.add(k)
    return read(pairName(t,k)).map(m=>{
      const g=openingBoard({p:{deck:m.dp,tarot:m.tp},z:{deck:m.dz,tarot:m.tz}})
      const draft=deckValue(g.p,g.z),base=Math.max(-6,Math.min(6,draft))*.62+handQuality(g,'p')-handQuality(g,'z')
      const q=[draft,base+rankHands(g,{side:'p'}),base,...evaluators.map(v=>v(g))]
      assert(q.every(Number.isFinite))
      return {seed:k,flip:m.flip,y:+(m.w==='p'),q}
    })
  }))
  const cal=series(training,true),cases=series(check,false)
  const result=Object.fromEntries(names.map((tag,i)=>{
    // Center and scale before regularized logistic fitting. Card ranks
    // have arbitrary units, unlike absolute neural log odds.
    const mu=cal.reduce((x,g)=>x+g.q[i],0)/cal.length
    const sigma=Math.sqrt(cal.reduce((x,g)=>x+(g.q[i]-mu)**2,0)/cal.length)||1
    const value=same(g=>(g.q[i]-mu)/sigma)
    const c=calibrate(cal.map(value),'position')
    const scores=quality(cases.map(value),c,'position')
    const bySeed=new Map()
    for(const a of cases){
      if(!bySeed.has(a.seed))bySeed.set(a.seed,[])
      bySeed.get(a.seed).push(a)
    }
    const split=[...bySeed.values()].filter(([a,b])=>a.y!==b.y)
    const order=split.filter(([a,b])=>(a.q[i]-b.q[i])*(a.y-b.y)>0).length
    console.log(tag,scores.games,scores.brier.toFixed(4),scores.logLoss.toFixed(4),scores.accuracy.toFixed(3),order,split.length)
    return [tag,{scores,c,mu,sigma,order,n:split.length}]
  }))
  fs.mkdirSync(safe(name),{recursive:true})
  record(path.join(safe(name),'openings.json'),{training,check,result})
  return result
}
if(process.argv[1]&&fileURLToPath(import.meta.url)===path.resolve(process.argv[1])){
  const [name,training,check,...tags]=process.argv.slice(2)
  openingProbe(name,training.split(','),check.split(','),tags)
}
