// One-sided intervention vs frozen self-play. Keep the deal and RNG.
// A change in any legal decision lets both policies react from that point.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {isMainThread,workerData} from 'node:worker_threads'
import {checkGame} from './eve-check-game.mjs'
import {engine,load as moduleFor,safe,record,freeze,dispatch,serve,roll,pairName} from './eve-lab.mjs'
import {verified,reserved} from './eve-audit.mjs'
import {signed,offerSwap} from './eve-crossover.mjs'
const load=p=>JSON.parse(fs.readFileSync(p))
const prefix=(trial,seed,flip)=>path.join(safe(trial),'pairs',seed+'-'+flip+'.json')
const names={p:'p',z:'z'}
const keep=(where,d,s)=>where.startsWith('own-')?d['t'+s]===where.slice(4):where==='solar'?d.tp==='sun':where==='long'?d.time>360:where==='vsStar'?d.tz==='star':where==='supported'?d.time>360||d.moves.some(m=>m[0]==='z'&&m[3]==='hazeRadio'&&m[2]===3):
  where==='noDeal'?!['sun','star','death'].includes(d.tp):
  where==='star'?d.tz==='star'&&d.tp!=='sun':where==='flat'?d.tp!=='sun'&&d.tz!=='sun':
  where==='rest'?d.tz!=='star':where==='behind'?d.tz==='sun'&&d.tp!=='sun':where==='both'?d.tp==='sun'&&d.tz==='sun':where==='nonSun'?d.tp!=='sun':where==='all'
// A completed crossover has the same deal and actor order in both legs.
// Replace the challenger only on the requested side and keep the original
// opponent. flip encodes initiative, not the row number in a crossover.
function paired(source,parent,leg){
  const checks=load(path.join(safe(source),'checked.json'))
  assert.equal(checks.primary.n,parent.pairs)
  const games=[]
  for(let i=0;i<parent.pairs;i++){
    const seed=parent.first+i
    if(reserved(seed))continue
    const p=load(pairName(source,seed))
    assert.equal(p[0].flip,p[1].flip)
    assert.equal(p[leg].seed,seed)
    assert(p[leg].w)
    games.push(p[leg])
  }
  return games
}
// Evaluate a response against a policy that has already changed a seat.
// A matched holdout must exclude every discovery seed, even unfinished jobs.
function responseSet(source,parent,side,avoid){
  assert(parent.checked&&parent.single&&parent.side!==side)
  const effect=load(path.join(safe(source),'effect.json'))
  const files=fs.readdirSync(path.join(safe(source),'pairs')).sort().filter(n=>n.endsWith('.json'))
  assert.equal(files.length,effect.n+effect.excl)
  const ignore=new Set()
  if(avoid){
    const cfg=load(path.join(safe(avoid),'manifest.json'))
    assert.equal(cfg.base,source)
    for(const q of cfg.draw)ignore.add(q.seed)
  }
  const seen=new Set(),games=[]
  for(const file of files){
    const d=load(path.join(safe(source),'pairs',file))
    assert(file===d.seed+'-'+d.flip+'.json'&&!reserved(d.seed)&&!seen.has(d.seed))
    seen.add(d.seed)
    if(!ignore.has(d.seed)&&d.w)games.push(d)
  }
  return games
}
if(isMainThread){
  const [source,trial,side,where,workers,subset,copy]=process.argv.slice(2).filter(v=>!v.startsWith('--'))
  const single=process.argv.includes('--independent')
  const avoid=process.argv.find(s=>s.startsWith('--holdoutOf='))?.slice(12)
  assert(Object.hasOwn(names,side))
  const parent=load(path.join(safe(source),'manifest.json')),dest=path.join(safe(trial),'manifest.json')
  if(!fs.existsSync(dest)){
    assert(['full-3v3','cross','compare'].includes(parent.mode))
    assert(!avoid||parent.mode==='compare')
    let hash
    if(copy){
      const ref=load(path.join(safe(copy),'manifest.json'))
      assert(ref.rules===parent.rules&&ref.hash)
      assert(!fs.existsSync(safe(trial)))
      fs.mkdirSync(path.join(safe(trial),'pairs'),{recursive:true})
      for(const dir of ['solo','shared','package.json'])fs.cpSync(path.join(safe(copy),dir),path.join(safe(trial),dir),{recursive:true})
      hash=ref.hash
    }else hash=freeze(trial)
    const e=await engine(trial)
    assert.equal(e.RULE_VERSION,parent.rules)
    record(dest,{hash,rules:e.RULE_VERSION,ai:e.AI_VERSION,source,trial,side,where,mode:'compare',copy,single,avoid,independentDesign:2,checked:true})
  }
  const m=load(dest)
  assert(m.trial===trial&&m.source===source&&m.side===side&&m.where===where&&m.mode==='compare')
  assert(m.copy===copy&&!!m.single===single&&m.avoid===avoid)
  const reply=parent.mode==='compare'
  const leg=parent.mode==='cross'?+(side==='z'):null
  const opponent=leg===null?source:parent.baseline
  let list=(reply?responseSet(source,parent,side,avoid):leg===null?[...verified(source)]:paired(source,parent,leg)).filter(d=>keep(where,d,side))
  if(single){
    const groups=new Map()
    for(const g of list)if(!groups.has(g.seed)||g.flip===offerSwap(g.seed,m.independentDesign??1))groups.set(g.seed,g)
    list=[...groups.values()]
  }
  const games=list.slice(0,subset?+subset:undefined)
  assert(games.length)
  const jobs=games.filter(d=>!fs.existsSync(prefix(trial,d.seed,d.flip))).map(({seed,flip})=>({seed,flip}))
  await dispatch(new URL(import.meta.url),jobs,+workers,{source,trial,side,opponent,leg,reply},50)
  const V=games.map(d=>({old:d,after:load(prefix(trial,d.seed,d.flip))})).filter(v=>v.after.w&&(m.checked||!v.after.err.length))
  const gain=V.filter(v=>v.old.w!==side&&v.after.w===side).length,loss=V.filter(v=>v.old.w===side&&v.after.w!==side).length
  const by=col=>{
    const group=V.map(v=>v[col])
    const summary={n:group.length,win:group.filter(d=>d.w===side).length}
    for(const t of [60,70,80,90]){
      const q=group.map(m=>m.cash.find(a=>a[0]===t*20)).filter(Boolean),avg=i=>+(q.reduce((a,row)=>a+row[i],0)/q.length).toFixed(2)
      summary[t]=[q.length,avg(6),avg(3),avg(15),avg(12)]
    }
    return summary
  }
  const report={n:V.length,checked:m.checked,independent:single,hidden:V.reduce((n,v)=>n+v.after.err.length,0),excl:games.length-V.length,changed:V.filter(v=>JSON.stringify(v.old.moves)!==JSON.stringify(v.after.moves)).length,
    gain,loss,old:by('old'),after:by('after'),exact:signed(gain,loss)}
  record(path.join(safe(trial),'effect.json'),report)
  console.log(JSON.stringify(report))
}else{
  const {source,trial,side,opponent,leg}=workerData,base=await engine(opponent),alt=await engine(trial)
  assert.equal(base.RULE_VERSION,alt.RULE_VERSION)
  const audit={...await moduleFor(source,'solo/board.js'),...await moduleFor(source,'solo/features.js')}
  serve(({seed,flip})=>{
    const old=workerData.reply?load(prefix(source,seed,flip)):load(pairName(source,seed))[leg??flip]
    assert.equal(old.flip,flip)
    const d=roll(side==='p'?alt:base,seed,flip,{other:side==='z'?alt:base,brief:true})
    assert.deepEqual(d.offers,old.offers)
    assert.equal(old.seed,seed);assert.equal(d.flip,flip)
    if(d.w)checkGame(base,d,audit,seed)
    record(prefix(trial,seed,flip),d)
    return old.w+'>'+d.w
  })
}
