// Synthetic data only. Count opening-slot conversion separately from Tower
// substitutes and the amount actually paid. All comparisons cluster by deal.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {pathToFileURL} from 'node:url'
import {safe,record,engine,pairName} from './eve-lab.mjs'
import {budgets,summarize,conflicts} from './eve-budget.mjs'
import {verified} from './eve-audit.mjs'
import {signed,estimate} from './eve-crossover.mjs'
const read=file=>JSON.parse(fs.readFileSync(file))
const bands=[0,25,50,75,100,125,150,175,200,225,250,275,300,500,800]
const mean=rows=>rows.length?Math.round(rows.reduce((a,b)=>a+b,0)/rows.length*10)/10:null
const med=rows=>rows.length?rows.sort((a,b)=>a-b)[Math.floor(rows.length/2)]:null
const has=(g,k,i)=>!!g.uses[i][k]
export function measure(games,e,s){
 const i=Number(s==='z'),C=e.CARDS
 const stats={n:games.length,wins:0,fees:{},cards:{},tarots:{},paid0:0}
 for(const c of bands)stats.fees[c]={pick:0,play:0,fee:0,slots:0,used:0}
 for(const k of e.PICKS[s])stats.cards[k]={name:C[k].name,price:C[k].cost,banned:0,pick:0,play:0,total:0,paid:0,full:0,first:[],win:0}
 const starts=[],steps=[],turns=[],peaks=[]
 for(const d of games){
   const deck=d['d'+s].slice(1),a=d.profile.filter(q=>q[1]===s)
   const tariff=stats.tarots[d['t'+s]]??={pick:0,wins:0,expensive:0,paid:0}
   const win=Number(d.w===s)
   stats.wins+=win;tariff.pick++;tariff.wins+=win
   const heavy=deck.filter(k=>C[k].cost>=200&&has(d,k,i))
   tariff.expensive+=Number(!!heavy.length)
   tariff.paid+=Number(a.some(q=>q[3]>=200))
   turns.push(a.length)
   peaks.push(Math.max(...a.map(q=>q[4]),...d.cash.map(r=>r[s==='p'?1:10])))
   for(const k of d['b'+s])if(stats.cards[k])stats.cards[k].banned++
   for(const k of deck){
     const r=stats.cards[k]
     assert(r,'card '+k)
     r.pick++;r.win+=win
     const paid=a.filter(q=>q[2]===k)
     if(!paid.length)continue
     r.play++
     r.total+=paid.length;r.full+=paid.filter(q=>q[3]>=r.price).length
     r.paid+=paid.reduce((n,q)=>n+q[3],0)
     r.first.push((paid[0][0]-d.start)/20)
   }
   for(const c of bands){
     const band=stats.fees[c],eligible=deck.filter(k=>C[k].cost>=c)
     const used=eligible.filter(k=>has(d,k,i))
     band.pick+=Number(eligible.length>0);band.play+=Number(used.length>0)
     band.fee+=Number(a.some(q=>q[3]>=c));band.slots+=eligible.length;band.used+=used.length
   }
   stats.paid0+=a.filter(q=>q[3]===0).length
   const first=a.find(q=>deck.includes(q[2])&&C[q[2]].cost>=200)
   if(first)starts.push((first[0]-d.start)/20)
   steps.push(d.moves.filter(q=>q[0]===s&&q[2]===7).length)
 }
 for(const r of Object.values(stats.cards)){r.first=med(r.first);r.mean=r.total?Math.round(10*r.paid/r.total)/10:null}
 return {...stats,median200:med(starts),steps:mean(steps),turns:mean(turns),bank:med(peaks)}
}
export async function evidence(tag){
 const e=await engine(tag),dir=safe(tag)
 const m=read(path.join(dir,'manifest.json'))
 const meta={tag,ai:e.AI_VERSION,rules:e.RULE_VERSION}
 if(m.mode==='cross'){
   const checked=read(path.join(dir,'checked.json'))
   const cross=read(path.join(dir,'cross.json'))
   const old=await engine(m.baseline)
   assert.equal(old.RULE_VERSION,e.RULE_VERSION)
   const D=Array.from({length:m.pairs},(_,i)=>read(pairName(tag,m.first+i)))
   assert.equal(D.length,checked.primary.n)
   const tally={...meta,baseline:old.AI_VERSION,cross,checked,old:{},next:{},changed:{}}
   for(const s of ['p','z']){
     const i=+(s==='z')
     const a=measure(D.map(p=>p[1-i]),old,s),b=measure(D.map(p=>p[i]),e,s)
     tally.old[s]=a;tally.next[s]=b
     const both=(metric)=>{
       let gain=0,loss=0,change=[]
       for(const pair of D){
         const old=!!metric(pair[1-i]),next=!!metric(pair[i])
         gain+=Number(next&&!old);loss+=Number(!next&&old)
         change.push(Number(next)-Number(old))
       }
       return {...estimate(change),gain,loss,exact:signed(gain,loss)}
     }
     tally.changed[s]={win:both(d=>d.w===s)}
     for(const cost of bands){
       tally.changed[s][cost]=both(d=>d['d'+s].slice(1).some(k=>e.CARDS[k].cost>=cost&&has(d,k,i)))
     }
     console.log(s,'wins',a.wins,b.wins,'200+ played',a.fees[200].play,b.fees[200].play,'paid',a.fees[200].fee,b.fees[200].fee)
   }
   return tally
 }
 const cfg=read(path.join(dir,'audit.json')),hasBudget=fs.existsSync(path.join(dir,'budget','all-p.json'))
 const A=hasBudget?[...budgets(tag)]:[...verified(tag,'all')]
 assert.equal(A.length,cfg.accepted.length*2)
 const out={...meta,verified:A.length,excluded:cfg.excluded.length,states:cfg.states,train:cfg.train,locked:cfg.val,
   actions:A.reduce((n,v)=>n+v.moves.length,0),duration:med(A.map(v=>v.time))}
 for(const s of ['p','z']){
   const results=out[s]=measure(A,e,s)
   if(hasBudget){
     results.review=summarize(A,e,s)
     if(A.every(d=>Object.values(d.budget[s]).every(u=>Object.hasOwn(u,'displaced')))){
       results.competing=conflicts(A,e,s,bands)
       for(const f of bands){
         const count=Object.values(results.review).reduce((q,a)=>q+(a.cost>=f?a.displaced:0),0)
         assert.equal(results.competing[f].slots,count)
       }
     }
     for(const [k,v] of Object.entries(results.review)){
       assert.equal(v.chosen,results.cards[k].pick,k)
       assert.equal(v.played,results.cards[k].play,k)
       assert.equal(v.chosen,v.played+v.open+v.cold+v.poor+v.short+v.blocked,k)
     }
   }
   console.log(s,A.length,'wins',results.wins,'200+ picked played paid',results.fees[200])
 }
 return out
}
if(process.argv[1]&&pathToFileURL(path.resolve(process.argv[1])).href===import.meta.url){
 for(const tag of process.argv.slice(2))record(path.join(safe(tag),'evidence.json'),await evidence(tag))
}
