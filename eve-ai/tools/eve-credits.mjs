// Match-level accounting. Every unit of Sun rebate is assigned once to a
// payer and once to the earlier actions that enabled that actual saving.
// Equal marginal triggers share a capped discount symmetrically. A discount
// never realized by a purchase is worth zero. Do not add both views.
import assert from 'node:assert/strict'
import {isMainThread,workerData} from 'node:worker_threads'
import {pathToFileURL} from 'node:url'
import {createHash} from 'node:crypto'
import path from 'node:path'
import fs from 'node:fs'
import {engine,begin,load,safe,record,pairName,dispatch,serve,summary} from './eve-lab.mjs'
import {data,reserved} from './eve-audit.mjs'
export function ledger(deck,amount){
  const live=Object.fromEntries(deck.map(k=>[k,[]]))
  const history=[]
  return {
    history,
    pay(k,original,bill,elapsed){
      const actions=live[k],n=actions.length,saved=original-bill
      assert.equal(saved,Math.min(original,n*amount),'unaccounted billing change')
      const row={k,bill,elapsed,saved,given:0,early:0,links:{}}
      if(saved>0)for(const order of actions){
        const v=saved/n
        order.given+=v
        if(elapsed<=60)order.early+=v
        order.links[k]=(order.links[k]||0)+v
      }
      actions.length=0
      for(const id of deck)if(k!==id)live[id].push(row)
      history.push(row)
    },
    check(){
      const paid=history.reduce((x,a)=>x+a.saved,0)
      assert(Math.abs(paid-history.reduce((x,a)=>x+a.given,0))<1e-6)
      assert(Math.abs(history.reduce((x,a)=>x+(a.elapsed<=60?a.saved:0)-a.early,0))<1e-6)
      return paid
    }
  }
}
const seats=['p','z'],read=p=>JSON.parse(fs.readFileSync(p))
const revision=()=>createHash('sha256').update(fs.readFileSync(new URL(import.meta.url))).digest('hex').slice(0,12)
async function measure(tag){
  const e=await engine(tag),{promotedPrice}=await load(tag,'shared/promotions.js')
  return d=>{
    const g=begin(e,d.seed,d.flip),parts={},books={}
    for(const s of seats){
      parts[s]={tarot:d['t'+s],win:+(d.w===s),time:d.time,earned:0,refund:0,refund60:0,saved:0,slots:{}}
      if(d['t'+s]==='sun')books[s]=ledger(d['d'+s],e.SUN_DISCOUNT)
    }
    let j=0,h=0
    for(let t=0;t<=d.end;t++){
      assert.equal(t,g.tick)
      while(d.moves[j]?.[1]===t){
        const [s,...row]=d.moves[j++],cmd=e.unpack(row)
        if(cmd.kind==='play'){
          const bill=e.price(g,s,cmd.id),facts=d.profile[h++]
          assert.equal(bill,facts[3])
          assert.equal(cmd.id,facts[2])
          if(books[s])books[s].pay(cmd.id,promotedPrice(g,s,cmd.id),bill,(t-d.start)/e.TICK_RATE)
        }
        assert.equal(e.act(g,s,cmd),'')
      }
      if(t>=d.start)for(const s of seats){
        const q=parts[s],a=g[s].proc
        if(a?.at===t&&['death','chariot'].includes(q.tarot)){
          assert(a.n>0)
          q.refund+=a.n
          if(t-d.start<=60*e.TICK_RATE)q.refund60+=a.n
        }
      }
      if(t<d.end)e.advance(g,1)
    }
    assert.equal(j,d.moves.length);assert.equal(h,d.profile.length)
    assert.equal(g.winner,d.w)
    for(const [i,s] of seats.entries()){
      assert.deepEqual(summary(g,s),d.stats[i])
      const q=parts[s]
      q.earned=g[s].stat.earned
      assert(q.earned>=q.refund)
      if(!books[s])continue
      q.saved=books[s].check()
      for(const order of books[s].history){
        const a=q.slots[order.k]??={n:0,bill:0,given:0,saved:0,early:0,links:{}}
        a.n++
        for(const key of ['bill','given','saved','early'])a[key]+=order[key]
        for(const [k,r] of Object.entries(order.links))a.links[k]=(a.links[k]||0)+r
      }
    }
    return parts
  }
}
export function pool(parts){
  const out={}
  for(const side of seats){
    const row=out[side]={}
    for(const v of parts){
      const m=v[side]
      const r=row[m.tarot]??={games:0,wins:0,seconds:0,earned:0,refund:0,refund60:0,saved:0,early:0,slots:{}}
      r.games++;r.wins+=m.win;r.seconds+=m.time
      for(const k of ['earned','refund','refund60','saved'])r[k]+=m[k]
      for(const [k,a] of Object.entries(m.slots)){
        const q=r.slots[k]??={games:0,n:0,bill:0,given:0,saved:0,early:0,links:{}}
        q.games++;r.early+=a.early
        for(const key of ['n','bill','given','saved','early'])q[key]+=a[key]
        for(const [dest,delta] of Object.entries(a.links))q.links[dest]=(q.links[dest]||0)+delta
      }
    }
    if(row.sun){
      const r=row.sun
      assert(Math.abs(Object.values(r.slots).reduce((n,a)=>n+a.given,0)-r.saved)<1e-5)
      for(const [k,a] of Object.entries(r.slots)){
        const incoming=Object.values(r.slots).reduce((n,z)=>n+(z.links[k]||0),0)
        assert(Math.abs(incoming-a.saved)<1e-5)
      }
    }
  }
  return out
}
async function main(){
  const [tag,workers,mode='all']=isMainThread?process.argv.slice(2):[workerData.tag]
  const home=safe(tag),cfg=read(path.join(home,'manifest.json'))
  const dir=path.join(home,'credits-'+revision()),file=seed=>path.join(dir,seed+'.json')
  if(!isMainThread){
    const run=await measure(tag)
    serve(seed=>{const a=read(pairName(tag,seed)).map(run);record(file(seed),a);return seed})
    return
  }
  assert(['all','train'].includes(mode))
  const seeds=data(tag).filter(n=>mode==='all'||!reserved(n))
  fs.mkdirSync(dir,{recursive:true})
  await dispatch(new URL(import.meta.url),seeds.filter(n=>!fs.existsSync(file(n))),+workers||3,{tag},55)
  const all=seeds.flatMap(seed=>read(file(seed))),sides=pool(all)
  const report={rules:cfg.rules,ai:cfg.ai,mode,n:all.length,sides}
  record(path.join(home,'credits-'+mode+'.json'),report)
  for(const s of seats){
    const {sun,death}=sides[s]
    if(sun)console.log(s,'Sun',sun.games,Math.round(sun.saved/sun.games),Math.round(sun.early/sun.games),
      ...Object.entries(sun.slots).sort((a,b)=>b[1].given-a[1].given).slice(0,6).map(([k,r])=>k+' '+Math.round(r.given/r.n)+'x'+r.n))
    if(death)console.log(s,'Death',death.games,Math.round(death.refund/death.games),Math.round(death.refund60/death.games))
  }
}
if(process.argv[1]&&pathToFileURL(path.resolve(process.argv[1])).href===import.meta.url)await main()
