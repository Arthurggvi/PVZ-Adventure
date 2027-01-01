// Compare two *full* local versions. Each version drafted independently
// and used its own referee. Re-use only offer sets and controller seeds.
// Rates here describe the plant faction, never the AI vs a human player.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {safe,pairName} from './eve-lab.mjs'
import {estimate,signed} from './eve-crossover.mjs'
const read=f=>JSON.parse(fs.readFileSync(f))
const mean=q=>q.reduce((t,n)=>t+n,0)/q.length
export function loadSeries(a,b,part='all'){
  const source=tag=>{
    const m=read(path.join(safe(tag),'manifest.json')),v=read(path.join(safe(tag),'audit.json'))
    assert(m.mode==='full-3v3'&&v.hash===m.hash&&v.rules===m.rules)
    assert.equal(v.accepted.length+v.excluded.length,m.pairs)
    assert(m.pairs>0&&v.accepted.length>=m.pairs*.95)
    return {...m,ok:new Set(v.accepted)}
  }
  const old=source(a),next=source(b),rows=[]
  assert(['all','train','validation'].includes(part))
  const low=Math.max(old.first,next.first),high=Math.min(old.first+old.pairs,next.first+next.pairs)
  assert(low<high)
  let skipped=0
  for(let seed=low;seed<high;seed++){
    if(part!=='all'&&(seed%5===0)!==(part==='validation'))continue
    if(!old.ok.has(seed)||!next.ok.has(seed)){skipped++;continue}
    const x=read(pairName(a,seed)),y=read(pairName(b,seed))
    assert.equal(x.length,2);assert.equal(y.length,2)
    for(const flip of [0,1]){
      const first=x[flip],last=y[flip]
      for(const leg of [first,last]){
        assert(leg.seed===seed&&leg.flip===flip&&['p','z'].includes(leg.w)&&!leg.err.length)
        assert(leg.cash[0][1]===100&&leg.cash[0][10]===100)
      }
      assert.deepEqual(first.offers,last.offers)
      rows.push({seed,flip,x:first,y:last})
    }
  }
  assert(rows.length)
  return {a,b,part,prior:old.rules,following:next.rules,policy:[old.ai,next.ai],skipped,rows}
}
export function summarize(rows){
  if(!rows.length)return {n:0}
  const seeds=new Map()
  let dealDiff=0,bpDiff=0
  const d=rows.map(({seed,x,y})=>{
    const v=Number(y.w==='p')-Number(x.w==='p')
    if(!seeds.has(seed))seeds.set(seed,[])
    seeds.get(seed).push(v)
    dealDiff+=+(x.tp!==y.tp||x.tz!==y.tz)
    bpDiff+=+['dp','dz','bp','bz'].some(k=>String(x[k])!==String(y[k]))
    return v
  })
  const wins=key=>rows.filter(q=>q[key].w==='p').length
  // Use the seed as cluster. Keep both orientations if a subset contains
  // them and never report duplicate openings as independent experiments.
  const averages=[...seeds.values()].map(mean)
  const pos=averages.filter(n=>n>0).length,neg=averages.filter(n=>n<0).length
  return {n:rows.length,old:wins('x'),next:wins('y'),up:d.filter(n=>n>0).length,down:d.filter(n=>n<0).length,
    openings:seeds.size,delta:estimate(averages),positiveSeeds:pos,negativeSeeds:neg,pSign:signed(pos,neg),
    dealDiff,bpDiff}
}
export function seriesReport({rows,...meta}){
  const none=k=>!['sun','star','death'].includes(k)
  const subsets={
    all:()=>true,bothSun:x=>x.tp==='sun'&&x.tz==='sun',
    plantSun:x=>x.tp==='sun'&&x.tz!=='sun',
    zombieSun:x=>x.tp!=='sun'&&x.tz==='sun',
    neither:x=>x.tp!=='sun'&&x.tz!=='sun',
    nonSun:x=>x.tp!=='sun',chess:x=>x.tp==='star',refund:x=>x.tp==='death',rest:x=>none(x.tp)
  }
  const cells={}
  for(const [label,test] of Object.entries(subsets))cells[label]=summarize(rows.filter(r=>test(r.x)))
  return {...meta,cells}
}
import {pathToFileURL} from 'node:url'
if(process.argv[1]&&pathToFileURL(path.resolve(process.argv[1])).href===import.meta.url){
  const result=seriesReport(loadSeries(...process.argv.slice(2)))
  const {a,b,part,skipped}=result
  console.log(a,b,part,'missing pairs',skipped)
  for(const [k,r] of Object.entries(result.cells))if(r.n)
    console.log(k,r.n,r.old+'→'+r.next,'+'+r.up+' -'+r.down,'paired',r.delta.mean,r.delta.lo,r.delta.hi,'sign',r.pSign.toFixed(5),'BP',r.bpDiff)
  const dest=path.join(safe(b),'vs-'+a+'-'+part+'.json')
  if(fs.existsSync(dest))assert.deepEqual(read(dest),result)
  else fs.writeFileSync(dest,JSON.stringify(result)+'\n')
}
