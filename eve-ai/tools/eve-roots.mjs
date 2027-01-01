// Discovery only. Compare legal conditional plans in a matched development
// league before fitting a public policy. Never inspect the opposing reserve.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {isMainThread,workerData} from 'node:worker_threads'
import {engine,safe,load,roll,dispatch,record,serve,pairName} from './eve-lab.mjs'
import {checkGame} from './eve-check-game.mjs'
import {verified,reserved} from './eve-audit.mjs'
import {estimate,signed} from './eve-crossover.mjs'
const [tag,base,s,limit,cpu,filter,...arms]=process.argv.slice(2)
const cfg=isMainThread?{tag,base,s,filter,arms,limit:+limit}:workerData
const dir=safe(cfg.tag),read=f=>JSON.parse(fs.readFileSync(f))
const file=(seed,j)=>path.join(dir,'plan-'+j,seed+'.json')
const other=await engine(cfg.base),side=cfg.s,opp=other.others(side)
const manifest=read(path.join(safe(cfg.base),'manifest.json'))
const cross=manifest.mode==='cross'
const one=manifest.mode==='compare'
if(one){
 assert.equal(manifest.side,opp)
 assert.equal(read(path.join(safe(manifest.source),'manifest.json')).mode,'full-3v3')
 assert.equal(read(path.join(safe(cfg.base),'effect.json')).checked,true)
}
const e=cross?await engine(manifest.baseline):one?await engine(manifest.source):other
assert.equal(e.RULE_VERSION,other.RULE_VERSION)
// On a signed crossover, vary the older policy against the new side.
// Only development seeds are eligible for discovery after the report.
const leg=+(side==='p')
function* pool(){
 if(one){
   const dir=path.join(safe(cfg.base),'pairs')
   for(const f of fs.readdirSync(dir).sort()){
     if(!f.endsWith('.json'))continue
     const d=read(path.join(dir,f))
     assert(!reserved(d.seed)&&f===d.seed+'-'+d.flip+'.json')
     if(d.w&&!d.err.length)yield d
   }
   return
 }
 if(!cross){yield* verified(cfg.base);return}
 const checked=read(path.join(safe(cfg.base),'checked.json'))
 assert.equal(checked.primary.n,manifest.pairs)
 for(let i=0;i<manifest.pairs;i++){
   const seed=manifest.first+i
   if(reserved(seed))continue
   const d=read(pairName(cfg.base,seed))[leg]
   assert(d.w&&d.seed===seed)
   if(!d.err.length)yield d
 }
}
const verify={...await load(cfg.base,'solo/features.js'),...await load(cfg.base,'solo/board.js')}
const {pickError,banError}=await load(cfg.base,'shared/draft.js')
const parse=(keys,s)=>keys?keys.split(',').map(k=>{assert(e.PICKS[s].includes(k));return k}):[]
const policies=cfg.arms.map(v=>{
  const [name,a,b,tarot]=v.split(':')
  if(tarot)assert(e.TAROTS.includes(tarot)||/^other[12]$/.test(tarot))
  return {name,ban:parse(a,opp),pick:parse(b,side),tarot}
})
const brief=d=>{
  const i=+(side==='z'),stats=d.stats[i]
  const phase=t=>d.cash.find(q=>q[0]===t*20)?.[4+9*i]??stats[3]
  return {win:+(d.w===side),plays:stats[4],spent:stats[1],broken:stats[3],early:phase(60),mid:phase(90),
    time:d.time,bans:d['b'+opp],hand:d['d'+side],opposes:d['d'+opp],used:d.uses[i],steps:d.moves.length}
}
if(!isMainThread){
  serve(({seed,flip,j})=>{
    const original=one?read(path.join(safe(cfg.base),'pairs',seed+'-'+flip+'.json')):read(pairName(cfg.base,seed))[cross?leg:flip],strategy=policies[j]
    assert.equal(original.flip,flip)
    let first=null,selected=null
    const replacement={...e,decision(g,b){
      const cmd=e.decision(g,b)
      if(!cmd||b.side!==side)return cmd
      if(g.phase==='tarot'&&strategy.tarot){
        const offers=e.perception(g,side)[side].offers
        selected=strategy.tarot.startsWith('other')?offers.filter(k=>k!==cmd.id)[Number(strategy.tarot.at(-1))-1]:strategy.tarot
        assert(offers.includes(selected))
        if(cmd.id!==selected){
          first={at:g.tick,prior:cmd.id,id:selected}
          return {...cmd,id:selected}
        }
      }
      if(g.phase!=='draft')return cmd
      const legal=cmd.kind==='ban'?banError:pickError
      const view=e.perception(g,side)
      const id=strategy[cmd.kind].find(k=>!legal(view,side,k))
      if(!id||id===cmd.id)return cmd
      if(!first)first={at:g.tick,prior:cmd.id,id}
      return {...cmd,id}
    }}
    const now=roll(side==='p'?replacement:other,seed,flip,{brief:true,other:side==='p'?other:replacement})
    const prefix=d=>first?d.moves.filter(q=>q[1]<first.at):d.moves
    assert.deepEqual(prefix(original),prefix(now))
    if(strategy.tarot)assert(selected&&now['t'+side]===selected)
    const hidden=now.w?checkGame(e,now,verify,seed):0
    if(!now.w)assert.equal(now.end,29500)
    const q={seed,flip,unfinished:!now.w,tp:now.tp,tz:now.tz,first,hidden,a:brief(original),b:brief(now)}
    record(file(seed,j),q)
    return strategy.name+' '+q.a.win+'→'+q.b.win
  })
}else{
  assert(['p','z'].includes(side)&&cfg.limit>0&&arms.length)
  const {stream}=await load(base,'solo/random.js'),random=stream('roots/stratified/'+base+side)
  const unique=new Set(),draw=[]
  for(const {d} of [...pool()].map(d=>({d,order:random()})).sort((a,b)=>a.order-b.order)){
    if(unique.has(d.seed))continue
    if(policies.some(a=>a.tarot&&!a.tarot.startsWith('other')&&!d.offers[+(side==='z')].includes(a.tarot)))continue
    if(filter==='quiet'&&d['t'+side]==='sun'||filter==='pressure'&&!['sun','star'].includes(d['t'+opp]))continue
    if(filter==='behind'&&(d['t'+opp]!=='sun'||d['t'+side]==='sun'))continue
    if(filter==='noDeal'&&['sun','star','death'].includes(d['t'+side]))continue
    if(filter==='weakAndSun'&&(!['star','sun'].includes(d['t'+opp])||d['t'+side]==='sun'))continue
    if(filter==='sunNoLine'&&(d['t'+side]!=='sun'||d['d'+side].includes('scaredy')))continue
    if(filter.startsWith('own-')&&d['t'+side]!==filter.slice(4))continue
    if(filter.startsWith('vs-')&&d['t'+opp]!==filter.slice(3))continue
    unique.add(d.seed);draw.push({seed:d.seed,flip:d.flip})
    if(draw.length===cfg.limit)break
  }
  assert(draw.length)
  fs.mkdirSync(dir,{recursive:true})
  const version=createHash('sha256').update(fs.readFileSync(new URL(import.meta.url))).digest('hex')
  const meta={...cfg,version,rules:e.RULE_VERSION,ai:e.AI_VERSION,opponent:other.AI_VERSION,draw},dest=path.join(dir,'manifest.json')
  if(fs.existsSync(dest))assert.deepEqual(read(dest),meta)
  else record(dest,meta)
  for(const j of policies.keys())fs.mkdirSync(path.join(dir,'plan-'+j),{recursive:true})
  const jobs=draw.flatMap(o=>policies.map((_,j)=>({...o,j}))).filter(v=>!fs.existsSync(file(v.seed,v.j)))
  await dispatch(new URL(import.meta.url),jobs,+cpu||4,cfg,60)
  const incomplete=new Set()
  for(const v of draw)for(const j of policies.keys())if(read(file(v.seed,j)).unfinished)incomplete.add(v.seed)
  const closed=draw.filter(v=>!incomplete.has(v.seed))
  assert(closed.length)
  record(path.join(dir,'censored.json'),{all:draw.length,kept:closed.length,excluded:[...incomplete]})
  const report={}
  for(const [j,policy] of policies.entries()){
    const a=closed.map(v=>read(file(v.seed,j)))
    const count=f=>a.filter(f).length,up=count(q=>q.b.win>q.a.win),down=count(q=>q.b.win<q.a.win)
    const r=report[policy.name]={old:count(q=>q.a.win),next:count(q=>q.b.win),up,down,exact:signed(up,down),
      delta:estimate(a.map(q=>q.b.win-q.a.win)),progress:estimate(a.map(q=>(q.b.early-q.a.early)/3)),
      hidden:count(q=>q.hidden),steps:a.reduce((n,q)=>n+q.b.steps,0)}
    console.log(policy.name,a.length,r.old,r.next,up,down,r.delta.mean,r.delta.lo,r.delta.hi,r.progress.mean)
  }
  record(path.join(dir,'report.json'),report)
}
