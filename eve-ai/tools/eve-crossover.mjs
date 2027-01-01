// Same random streams, same tarot offers for each faction, swap *policies*.
// A seed contributing two wins or two losses is one independent paired unit.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {isMainThread,workerData} from 'node:worker_threads'
import {pathToFileURL} from 'node:url'
import {engine,freeze,safe,record,dispatch,serve,roll,pairName} from './eve-lab.mjs'
const loadFile=p=>JSON.parse(fs.readFileSync(p))
export function estimate(x){
  const n=x.length
  if(!n)return {n}
  const avg=x.reduce((s,v)=>s+v,0)/n
  const se=Math.sqrt(x.reduce((s,v)=>s+(v-avg)**2,0)/Math.max(n-1,1)/n)
  const pct=y=>Math.round(1000*y)/10
  return {n,mean:pct(avg),lo:pct(avg-1.96*se),hi:pct(avg+1.96*se)}
}
// Use the same stable paired test as the six-figure season runner.
import {signedWins as signed} from './eve-season.mjs'
export {signed}
// Side order alternates every logic tick. Vary the order at even ticks
// independently of the offer swap, preserving old cohorts on resumption.
export function offerSwap(seed,version=2){
  if(version===1)return seed%2
  if(version===3)return 1-seed%2
  assert.equal(version,2,'unknown deal design')
  return Math.floor(seed/2)%2
}
function collect(tag,cfg){
  const list=[],excluded=[],rejected=[]
  for(let seed=cfg.first;seed<cfg.first+cfg.pairs;seed++){
    const pair=loadFile(pairName(tag,seed))
    assert.deepEqual(pair[0].offers,pair[1].offers)
    if(pair.some(g=>!g.w)){excluded.push(seed);continue}
    if(pair.some(g=>g.err.length))rejected.push(seed)
    const [p,z]=pair
    const w1=Number(p.w==='p'),w2=Number(z.w==='z')
    list.push({w1,w2,seed,p,z})
  }
  const len=f=>list.filter(f).length
  const gain=len(x=>x.w1&&x.w2),lose=len(x=>!x.w1&&!x.w2)
  const result={...estimate(list.map(x=>(x.w1+x.w2)/2)),plants:len(x=>x.w1),zombies:len(x=>x.w2),
    gain,lose,exact:signed(gain,lose),excluded,rejected}
  record(path.join(safe(tag),'cross.json'),result)
  console.log(JSON.stringify(result))
}
async function main(){
  if(!isMainThread){
    const {tag,baseline,version}=workerData,challenger=await engine(tag),old=await engine(baseline)
    assert.equal(challenger.RULE_VERSION,old.RULE_VERSION,'compare only under identical rules')
    serve(seed=>{
      const flip=offerSwap(seed,version)
      const a=roll(challenger,seed,flip,{brief:true,other:old})
      const b=roll(old,seed,flip,{brief:true,other:challenger})
      record(pairName(tag,seed),[a,b])
      return a.w+'/'+b.w
    });return
  }
  const args=process.argv.slice(2)
  const [tag,base,first,pairs,cpus,prepared]=args.filter(k=>!k.startsWith('--'))
  const design=args.filter(k=>k.startsWith('--'))
  assert(design.length<=1&&design.every(k=>['--legacy-order','--reverse-order'].includes(k)))
  const version=design[0]==='--legacy-order'?1:design[0]==='--reverse-order'?3:2
  assert(Number.isSafeInteger(+first)&&+first>0&&Number.isSafeInteger(+pairs)&&+pairs>0)
  const manifest=path.join(safe(tag),'manifest.json')
  if(!fs.existsSync(manifest)){
    const hash=prepared?loadFile(path.join(safe(prepared),'manifest.json')).hash:freeze(tag)
    if(prepared){
      fs.mkdirSync(path.join(safe(tag),'pairs'),{recursive:true})
      for(const k of ['shared','solo','package.json'])fs.cpSync(path.join(safe(prepared),k),path.join(safe(tag),k),{recursive:true})
    }
    const e=await engine(tag)
    record(manifest,{tag,first:+first,pairs:+pairs,baseline:base,hash,rules:e.RULE_VERSION,ai:e.AI_VERSION,mode:'cross',version})
  }
  const cfg=loadFile(manifest)
  assert.equal(cfg.mode,'cross')
  assert(cfg.tag===tag&&cfg.first===+first&&cfg.pairs===+pairs&&cfg.baseline===base)
  if(design.length)assert.equal(cfg.version,version)
  if(prepared)assert.equal(cfg.hash,loadFile(path.join(safe(prepared),'manifest.json')).hash)
  const jobs=Array.from({length:cfg.pairs},(_,i)=>cfg.first+i).filter(s=>!fs.existsSync(pairName(tag,s)))
  await dispatch(new URL(import.meta.url),jobs,Number(cpus)||7,{task:'cross',tag,baseline:cfg.baseline,version:cfg.version},40)
  collect(tag,cfg)
}
if(process.argv[1]&&pathToFileURL(path.resolve(process.argv[1])).href===import.meta.url)await main()
