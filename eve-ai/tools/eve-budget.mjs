// Counterfactual availability. Read only audited games, never change actions.
// A card counts once per initial slot, irrespective of Tower replacements.
// Stop measuring at first play. A legal window is measured before side input.
import {isMainThread,workerData} from 'node:worker_threads'
import fs from 'node:fs'
import path from 'node:path'
import {pathToFileURL} from 'node:url'
import assert from 'node:assert/strict'
import {engine,load,record,safe,pairName,begin,sideOrder,dispatch,serve} from './eve-lab.mjs'
import {data,verified} from './eve-audit.mjs'
const sides=['p','z']
const dest=(tag,n)=>path.join(safe(tag),'budget','all-'+n+'.json')
async function measure(tag){
  const e=await engine(tag)
  const {spotError,priceError}=await load(tag,'shared/battle.js')
  const {roomLeft}=await load(tag,'shared/field.js')
  const place=(g,s,k)=>{
    if(g.units.length>=110&&roomLeft(g)<=0)return false
    for(let i=0;i<9;i++){
      const x=s==='p'?i:8-i
      for(let y=0;y<5;y++)if(!spotError(g,s,k,x,y))return true
    }
    return false
  }
  return d=>{
    const g=begin(e,d.seed,d.flip)
    const x={p:{},z:{}}
    for(const s of sides)for(const k of d['d'+s].slice(1)){
      x[s][k]={ready:0,funded:0,legal:0,streak:0,long:0,first:-1,paid:null,top:0,close:Infinity,opportunity:-1,displaced:null}
    }
    let j=0,h=0
    const inspect=(s)=>{
      const a=g[s]
      for(const [k,u] of Object.entries(x[s])){
        if(u.paid!=null)continue
        if(!a.deck.includes(k)||g.tick<a.cd[k]){u.streak=0;continue}
        const price=e.price(g,s,k)
        u.ready++
        u.top=Math.max(u.top,a.money)
        u.close=Math.min(u.close,Math.max(0,price-a.money))
        if(a.money<price){u.streak=0;continue}
        u.funded++
        if(priceError(g,s,k)||!place(g,s,k)){u.streak=0;continue}
        u.legal++;u.opportunity=g.tick
        u.long=Math.max(u.long,++u.streak)
        if(u.first<0)u.first=g.tick-g.start
      }
    }
    const move=()=>{
      const [s,...row]=d.moves[j++],cmd=e.unpack(row)
      if(cmd.kind==='play'){
        const price=e.price(g,s,cmd.id),u=x[s][cmd.id]
        assert.equal(price,d.profile[h++][3])
        if(u&&u.paid==null){
          assert(u.legal>0)
          u.paid=price;u.when=g.tick-g.start
        }
      }
      const bill=cmd.kind==='play'?e.price(g,s,cmd.id):0
      assert.equal(e.act(g,s,cmd),'')
      if(bill>0)for(const [k,u] of Object.entries(x[s])){
        // Only a purchase that actually exhausts the common funds counts.
        // Use the post-play price (Sun can make the other card cheaper).
        if(u.paid!=null||u.displaced||u.opportunity!==g.tick||!g[s].deck.includes(k))continue
        const cost=e.price(g,s,k),short=cost-g[s].money
        if(short<=0||!place(g,s,k)||priceError({...g,[s]:{...g[s],money:cost}},s,k))continue
        u.displaced={at:g.tick-g.start,id:cmd.id,spent:bill,short}
      }
    }
    for(;g.phase!=='over'&&g.tick<29500;e.advance(g,1)){
      if(g.phase==='battle'){
        for(const s of sideOrder(d.seed,d.flip,g.tick)){
          if(g.phase==='over')break
          inspect(s)
          while(d.moves[j]?.[1]===g.tick&&d.moves[j][0]===s)move()
        }
      }else while(d.moves[j]?.[1]===g.tick)move()
      assert(d.moves[j]?.[1]!==g.tick)
    }
    assert.equal(j,d.moves.length);assert.equal(g.winner,d.w);assert.equal(g.tick,d.end)
    for(const s of sides)for(const u of Object.values(x[s])){
      u.why=u.paid!=null?'played':!u.ready?'cold':!u.funded?'poor':!u.legal?'blocked':u.long<60?'short':'open'
    }
    return x
  }
}
export function* budgets(tag,split='all'){
  let n,buf
  for(const d of verified(tag,split)){
    if(d.seed!==n){n=d.seed;buf=JSON.parse(fs.readFileSync(dest(tag,n)))}
    yield {...d,budget:buf[d.flip]}
  }
}
// Aggregate distinct purchases per price floor. A single purchase can displace
// multiple cards, but is only one budget decision.
export function conflicts(games,e,side,bands){
  const out=Object.fromEntries(bands.map(k=>[k,{slots:0,bills:0,choices:{}}]))
  for(const d of games){
    const seen=new Map()
    for(const [k,u] of Object.entries(d.budget[side])){
      if(!u.displaced||u.why==='played')continue
      const {at,id}=u.displaced
      const bill=seen.get(at)||{id,costs:[]}
      assert.equal(id,bill.id)
      bill.costs.push(e.CARDS[k].cost);seen.set(at,bill)
    }
    for(const {id,costs} of seen.values())for(const f of bands){
      const n=costs.filter(cost=>cost>=f).length
      if(!n)continue
      const q=out[f],name=e.CARDS[id].name
      q.slots+=n;q.bills++;q.choices[name]=(q.choices[name]||0)+1
    }
  }
  return out
}
export function summarize(games,e,side){
  const C=e.CARDS
  const out={}
  for(const k of e.PICKS[side])out[k]={cost:C[k].cost,banned:0,seen:0,chosen:0,played:0,cold:0,poor:0,blocked:0,short:0,open:0,won:0,displaced:0,replacedBy:{}}
  for(const d of games){
    const t=new Set(d.trees.filter(v=>v[1]===side&&v[2]!=='ban').flatMap(a=>a[4].map(edge=>edge[0])))
    for(const [k,a] of Object.entries(out)){
      a.banned+=Number(d['b'+side].includes(k));a.seen+=Number(t.has(k))
      const u=d.budget[side][k]
      assert.equal(!!u,d['d'+side].slice(1).includes(k))
      if(u){
        a.chosen++;a[u.why]++;a.won+=Number(d.w===side)
        if(u.why!=='played'&&u.displaced){
          const alt=C[u.displaced.id].name
          assert(u.legal>0&&u.displaced.short>0)
          a.displaced++;a.replacedBy[alt]=(a.replacedBy[alt]||0)+1
        }
      }
    }
  }
  return out
}
if(process.argv[1]&&pathToFileURL(path.resolve(process.argv[1])).href===import.meta.url){
  if(isMainThread){
    const tag=process.argv[2]
    fs.mkdirSync(path.join(safe(tag),'budget'),{recursive:true})
    await dispatch(new URL(import.meta.url),data(tag).filter(n=>!fs.existsSync(dest(tag,n))),Number(process.argv[3])||6,{tag,task:'budget'},100)
    const games=[...budgets(tag)],e=await engine(tag)
    for(const s of sides){
      const o=summarize(games,e,s)
      record(path.join(safe(tag),'budget','all-'+s+'.json'),o)
      console.log(s,'searched chosen played poor open')
      for(const [k,a] of Object.entries(o))if(a.seen||a.chosen)console.log(k,a.seen,a.chosen,a.played,a.poor,a.open)
    }
  }else{
    const {tag}=workerData
    const review=await measure(tag)
    serve(seed=>{
      const list=JSON.parse(fs.readFileSync(pairName(tag,seed))).map(review)
      record(dest(tag,seed),list)
    })
  }
}
