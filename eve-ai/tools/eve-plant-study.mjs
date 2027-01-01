// Local causal study on a frozen mirror only. The public BP is copied once
// per opening. Both players re-plan all battle actions after the intervention.
// Never write rules to the working tree or feed results to the live record.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {isMainThread,workerData} from 'node:worker_threads'
import {createHash} from 'node:crypto'
import {safe,engine,load,record,serve,dispatch,pairName} from './eve-lab.mjs'
import {verified} from './eve-audit.mjs'
import {battleRunner} from './eve-battle-run.mjs'
import {offerSwap,estimate,signed} from './eve-crossover.mjs'
import {checkGame} from './eve-check-game.mjs'
const [tag,source,tier,limit,workers,...modes]=process.argv.slice(2)
const cfg=isMainThread?{tag,source,tier,limit:+limit,modes}:workerData
const dir=safe(cfg.tag),read=f=>JSON.parse(fs.readFileSync(f)),file=seed=>path.join(dir,'trials',seed+'.json')
const e=await engine(cfg.source),C=e.CARDS,H=e.TICK_RATE
const verify={...await load(cfg.source,'solo/features.js'),...await load(cfg.source,'solo/board.js')}
const {spotError,priceError}=await load(cfg.source,'shared/battle.js')
const stock=structuredClone(C)
const choices=e.PICKS.p.filter(k=>C[k].damage>0&&!C[k].quick&&!C[k].producer)
const walls=e.PICKS.p.filter(k=>C[k].wall||C[k].trap)
const group=(ids,k,v)=>Object.fromEntries(ids.map(id=>[id,{[k]:v(stock[id])}]))
const cheaper=(ids,v=25)=>group(ids,'cost',d=>Math.max(0,d.cost-v))
const base={
  neutral:{},
  // Independent probes for supply, stamina, affordable defense and offense.
  grow:{sun:{cost:35}},
  refill:{sun:{cd:7.5}},
  body:group(['sun',...e.PICKS.p.filter(k=>!C[k].quick&&!C[k].trap)],'hp',d=>Math.round(d.hp*1.33)),
  defend:{...cheaper(['nut','tall','guardnut','endurian','pumpkin','squash','mine']),iceberg:{cd:20}},
  fire:group(choices,'damage',d=>Math.round(d.damage*1.25)),
  buy:cheaper(['repeat','dandelion','cabbage','snow','magic','snap','three','melon','cactus']),
  more:group(choices.filter(k=>!C[k].requires),'cd',d=>d.cd*.75),
  control:{...group(walls,'cd',d=>d.cd*.75),nut:{cd:15,initial:0},iceberg:{cd:20,initial:10},squash:{cd:22.5,initial:10}}
}
function patch(mode){
  const diff={}
  for(const k of mode.split('+')){
    const updates=base[k]??(k.includes('=')?Object.fromEntries(k.split(',').map(pair=>{
      const [field,v]=pair.split('='),[id,name]=field.split('.')
      assert(['cost','damage','initial','cd','hp'].includes(name))
      return [id,{[name]:Number(v)}]
    })):null)
    assert(updates,'unknown arm '+k)
    for(const [id,fields] of Object.entries(updates)){
      assert.equal(C[id].side,'p')
      for(const [f,x] of Object.entries(fields)){
        assert(Number.isFinite(C[id][f])&&Number.isFinite(x)&&x>=0)
        assert(!(f in (diff[id]||{})))
        ;(diff[id]??={})[f]=x
      }
    }
  }
  return diff
}
const variants=cfg.modes.map(patch)
const index=['sec','holes','targets','remainingHP','activeGuns','exposed','short','cooldown','openReply','dps','zLife','pFarms','pEarn','zEarn','pSpend','cash','threats','exposedFarms','exposedOpen']
function measure(g){
 const v=e.perception(g,'p'),b=verify.inspect(v)
 const hot=b.rows.filter(r=>r.cart>=0&&r.mobs.length&&r.eta<=25&&!r.trap)
 const bare=hot.filter(r=>r.guard<1)
 let short=0,cooling=0,open=0
 const probe={...v,p:{...v.p,money:10000,cd:{}}}
 const options=v.p.deck.filter(id=>{
    const d=C[id]
    return (d.line||d.wall||d.trap||id==='squash')&&!d.mushroom&&!d.economy&&!d.producer&&!d.requires
 })
 for(const r of bare){
   let ready=false,can=false,any=false
   for(const k of options){
     if(priceError(probe,'p',k))continue
     let fits=false
     for(let x=0;x<e.front(v,'p',r.y,k);x++)if(!spotError(probe,'p',k,x,r.y)){fits=true;break}
     if(!fits)continue
     any=true
     if(v.p.cd[k]>v.tick)continue
     ready=true
     if(!priceError(v,'p',k)){can=true;break}
   }
   if(can)open++
   else if(ready)short++
   else if(any)cooling++
 }
 const sum=f=>b.rows.reduce((a,r)=>a+f(r),0)
 return [(g.tick-g.start)/H,b.holes,g.p.stat.broken,g.targets.reduce((a,n)=>a+n,0),sum(r=>r.guns.length),
   bare.length,short,cooling,open,Math.round(sum(r=>r.fire)),Math.round(sum(r=>r.mass)),b.farms,
   g.p.stat.earned,g.z.stat.earned,g.p.stat.spent,g.p.money,hot.length,bare.filter(r=>r.farms>0).length,
   bare.filter(r=>r.open).length]
}

function study({seed,flip}){
 const frozen=read(pairName(cfg.source,seed))[flip]
 let timeline
 const instrument={...e,decision(g,b){
   if(b.side==='p'&&g.phase==='battle'&&g.tick>g.start&&(g.tick-g.start)%(5*H)===0&&g.tick-g.start<=120*H){
      const a=measure(g)
      assert(a.length===index.length&&a.every(Number.isFinite))
      timeline.push(a)
   }
   return e.decision(g,b)
 }}
 const sim=battleRunner(instrument,[e])
 const legs=[]
 for(const [j,updates] of [{},...variants].entries()){
   timeline=[]
   try{
     for(const [id,q] of Object.entries(updates))Object.assign(C[id],q)
     const d=sim.run(0,seed,flip)
     if(!j||!Object.keys(updates).length){
       for(const k of ['moves','end','stats','err','visits','w','cash'])assert.deepEqual(d[k],frozen[k],k+' drift')
     }
     assert.deepEqual(d.moves.filter(q=>q[1]<d.start),frozen.moves.filter(q=>q[1]<frozen.start))
     assert.equal(d.start,frozen.start)
     for(const k of ['dp','dz','bp','bz','tp','tz'])assert.deepEqual(d[k],frozen[k])
     if(d.w)checkGame(e,d,verify,seed)
     else assert.equal(d.end,29500)
     const spend=d.profile.filter(a=>a[0]<d.start+H*60&&a[1]==='p')
     const rebate=spend.reduce((a,v)=>a+C[v[2]].cost-v[3],0)
     const stop=g=>d.cash.find(r=>r[0]===g*H)?.[4]??d.stats[0][3]
     legs.push({w:d.w,sec:d.time,moves:d.moves.length,err:d.err.length,stats:d.stats,uses:d.uses,
       end:stop(90),flags:stop(60),p60:spend.length,rebate,timeline})
   }finally{for(const id of Object.keys(updates))Object.assign(C[id],stock[id])}
 }
 assert.deepEqual(sim.stats(),{miss:1,hit:variants.length})
 const {tp,tz,dp,dz}=frozen
 return {seed,flip,tp,tz,dp,dz,legs}
}
function result(rows){
 const clean=rows.filter(d=>d.legs.every(a=>a.w))
 assert(clean.length)
 const classify=t=>['death','sun','star'].includes(t)?t:'other'
 const by={}
 for(const d of clean){
    for(const key of ['all',classify(d.tp),d.tp==='sun'?'withSun':'noSun','v-'+classify(d.tz),'pair-'+classify(d.tp)+'-'+classify(d.tz)]){
      ;(by[key]??=[]).push(d)
    }
 }
 const compare=q=>['base',...cfg.modes].map((k,i)=>{
   const deltas=q.map(d=>Number(d.legs[i].w==='p')-Number(d.legs[0].w==='p'))
   const up=deltas.filter(d=>d>0).length,down=deltas.filter(d=>d<0).length
   return {mode:k,w:q.filter(d=>d.legs[i].w==='p').length,n:q.length,up,down,delta:estimate(deltas),p:signed(up,down)}
 })
 return {total:rows.length,n:clean.length,hidden:clean.reduce((n,d)=>n+d.legs.filter(a=>a.err).length,0),
   checks:clean.reduce((n,d)=>n+d.legs.reduce((n,a)=>n+a.moves,0),0),
   groups:Object.fromEntries(Object.entries(by).map(([k,q])=>[k,compare(q)]))}
}
if(!isMainThread){
 serve(job=>{
   const recordable=study(job)
   record(file(job.seed),recordable)
   return job.seed+' '+recordable.legs.map(d=>d.w||'?').join('/')
 })
}else{
 assert(['train','validation'].includes(tier)&&+limit>0&&+workers>0&&cfg.modes.length)
 const seen=new Map(),jobs=[]
 for(const d of verified(source,tier)){
   if(!d.w||d.err.length)continue
   if(!seen.has(d.seed)||d.flip===offerSwap(d.seed))seen.set(d.seed,{seed:d.seed,flip:d.flip})
 }
 for(const d of seen.values()){
   if(jobs.length===+limit)break
   jobs.push(d)
 }
 assert(jobs.length)
 const hash=createHash('sha256')
 for(const tool of ['lab','plant-study','battle-run','check-game'])hash.update(fs.readFileSync(new URL('./eve-'+tool+'.mjs',import.meta.url)))
 const sourceId=read(path.join(safe(source),'manifest.json'))
 const meta={...cfg,index,ai:e.AI_VERSION,rules:e.RULE_VERSION,sourceId:sourceId.hash,hash:hash.digest('hex'),variants,jobs}
 const manifest=path.join(dir,'manifest.json')
 assert.equal(sourceId.ai,meta.ai);assert.equal(sourceId.rules,meta.rules)
 fs.mkdirSync(path.dirname(file(1)),{recursive:true})
 if(fs.existsSync(manifest))assert.deepEqual(read(manifest),meta)
 else record(manifest,meta)
 await dispatch(new URL(import.meta.url),jobs.filter(v=>!fs.existsSync(file(v.seed))),Number(workers),cfg,10)
 const all=jobs.map(({seed,flip})=>{
   const d=read(file(seed));assert(d.seed===seed&&d.flip===flip&&d.legs.length===variants.length+1);return d
 })
 const summary=result(all)
 record(path.join(dir,'report.json'),summary)
 console.log(summary.n,summary.total,'commands',summary.checks,'hidden',summary.hidden)
 for(const k of ['all','sun','noSun','death','star','other'])if(summary.groups[k])
   console.log(k,summary.groups[k][0].n,summary.groups[k].map(r=>r.mode+' '+r.w+' +'+r.up+' -'+r.down).join(', '))
}
