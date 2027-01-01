// Private, post-release comparison. Same pool, unchanged card effects.
// A random hand supplies the shared opportunity bit(s) so that each
// individual tarot still has its original marginal chance of appearing.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {isMainThread,workerData} from 'node:worker_threads'
import {safe,engine,load,begin,roll,serve,dispatch,record} from './eve-lab.mjs'
import {replay} from './eve-audit.mjs'
import {estimate} from './eve-crossover.mjs'
const modes=['independent','sun','star','identical']
const file=(name,seed)=>path.join(safe(name),'deals',seed+'.json')
const read=p=>JSON.parse(fs.readFileSync(p))
const mean=x=>x.reduce((v,q)=>v+q,0)/x.length
function metric(data,mode){
  const games=data.flatMap(d=>d.games[mode])
  const score=estimate(data.map(m=>mean(m.games[mode].map(d=>Number(d.w==='p')))))
  const flips=data.filter(d=>d.games[mode][0].w!==d.games[mode][1].w).length
  const layers={}
  const forecast=[]
  for(let fold=0;fold<5;fold++){
    const bins={}
    const id=d=>d.p+'/'+d.z
    for(const d of games)if(d.seed%5!==fold){
      const c=bins[id(d)]??={p:0,z:0}
      c[d.w]++
    }
    for(const d of games)if(d.seed%5===fold){
      const c=bins[id(d)]||{p:0,z:0}
      forecast.push(c.p===c.z?.5:Number((c.p>c.z?'p':'z')===d.w))
    }
  }
  for(const q of games){
    const tag=q.p==='sun'?(q.z==='sun'?'bothSun':'plantSun'):q.z==='sun'?'zombieSun':
      q.p==='star'?(q.z==='star'?'bothStar':'plantStar'):q.z==='star'?'zombieStar':'rest'
    const row=layers[tag]??={n:0,w:0}
    row.n++;row.w+=Number(q.w==='p')
  }
  const sorted=games.map(m=>m.duration).sort((a,b)=>a-b)
  const median=sorted[Math.floor((sorted.length-1)/2)]
  const same=games.filter(d=>d.p===d.z).length
  return {mode,n:games.length,w:games.filter(d=>d.w==='p').length,score,flips,median,same,
    accuracy:Math.round(1000*mean(forecast))/10,layers}
}
if(isMainThread){
  const [tag,name,start,size,cpu]=process.argv.slice(2)
  const dir=safe(name),source=read(path.join(safe(tag),'manifest.json'))
  assert(source.mode==='full-3v3'&&Number(start)>source.first+source.pairs)
  const settings={tag,ai:source.ai,hash:source.hash,rules:source.rules,first:Number(start),count:Number(size),modes}
  const setup=path.join(dir,'trial.json')
  if(fs.existsSync(setup))assert.deepEqual(read(setup),settings)
  else{
    fs.mkdirSync(path.join(dir,'deals'),{recursive:true})
    record(setup,settings)
  }
  const seeds=Array.from({length:Number(size)},(_,i)=>Number(start)+i)
  const jobs=seeds.filter(s=>!fs.existsSync(file(name,s)))
  await dispatch(new URL(import.meta.url),jobs,Number(cpu),{task:'tarot',tag,name},32)
  const rows=seeds.map(s=>read(file(name,s))),ok=rows.filter(d=>!d.errors)
  assert(ok.length>=.96*seeds.length)
  const stats=modes.map(m=>metric(ok,m))
  const result={ai:source.ai,rules:source.rules,scheduled:rows.length,valid:ok.length,unique:ok.reduce((s,q)=>s+q.unique,0),stats}
  record(path.join(dir,'comparison.json'),result)
  for(const d of stats)console.log(d.mode,d.n,d.w,d.score,d.flips,d.accuracy,'same',d.same,'duration',d.median)
  console.log('groups',ok.length,'unique',result.unique)
}else{
  const {tag,name}=workerData,e=await engine(tag)
  const tools={...await load(tag,'solo/features.js'),...await load(tag,'solo/board.js')}
  const {stream}=await load(tag,'solo/random.js')
  serve(seed=>{
    const rng=stream('candidate/'+seed)
    const g=begin(e,seed,0),hands=[g.p.offers.slice(),g.z.offers.slice()],donor=rng()<.5?0:1
    const shared=hands[donor]
    const adapt=keys=>{
      const output=hands.map(x=>x.slice())
      const next=output[1-donor]
      // Keep eligible non-specified slots when possible. Uniform replacement
      // among eligible values preserves exchangeability of every other card.
      const marked=shared.filter(v=>keys.includes(v))
      const rest=next.filter(v=>!keys.includes(v)),want=3-marked.length
      while(rest.length>want)rest.splice(Math.floor(rng()*rest.length),1)
      while(rest.length<want){
        const choices=e.TAROTS.filter(v=>!keys.includes(v)&&!rest.includes(v))
        rest.push(choices[Math.floor(rng()*choices.length)])
      }
      const keep=new Set([...rest,...marked])
      const need=[...keep].filter(k=>!next.includes(k))
      for(let i=0;i<3;i++)if(!keep.has(next[i]))next[i]=need.splice(Math.floor(rng()*need.length),1)[0]
      assert.equal(need.length,0)
      for(const k of keys)assert.equal(next.includes(k),shared.includes(k))
      return output
    }
    const test={independent:hands,sun:adapt(['sun']),star:adapt(['sun','star']),identical:[shared,shared]}
    const memo=new Map(),games={}
    for(const mode of modes){
      const list=games[mode]=[]
      for(const flip of [0,1]){
        const offers=flip?test[mode].slice().reverse():test[mode]
        for(const h of offers)assert(h.length===3&&new Set(h).size===3&&h.every(k=>e.TAROTS.includes(k)))
        const key=JSON.stringify([flip,offers])
        if(!memo.has(key)){
          const deal=v=>{v.p.offers=offers[0].slice();v.z.offers=offers[1].slice()}
          const d=roll(e,seed,flip,{deal,brief:true})
          assert.deepEqual(d.offers,offers)
          if(d.err.length||!d.w){
            record(file(name,seed),{seed,errors:true,mode})
            return 'excluded'
          }
          const state=begin(e,seed,flip);deal(state)
          replay(e,state,d,tools)
          memo.set(key,{seed,w:d.w,p:d.tp,z:d.tz,duration:d.time})
        }
        list.push(memo.get(key))
      }
    }
    record(file(name,seed),{seed,games,unique:memo.size})
    return memo.size+' checked'
  })
}
