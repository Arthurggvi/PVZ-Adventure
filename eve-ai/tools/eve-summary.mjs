// Descriptive statistics only. Treatment effects come from matched experiments.
import fs from 'node:fs'
import path from 'node:path'
import {pathToFileURL} from 'node:url'
import {safe,engine,record} from './eve-lab.mjs'
import {estimate,signed} from './eve-crossover.mjs'
import {verified} from './eve-audit.mjs'
const names={sun:'太阳',death:'死神',world:'世界',strength:'力量',star:'星星',emperor:'皇帝',justice:'正义',tower:'高塔',chariot:'战车'}
const round=x=>Math.round(x*10)/10
const total=a=>a.reduce((s,v)=>s+v,0)
const mean=a=>a.length?round(total(a)/a.length):null
const per=(n,k)=>k?round(100*n/k):null
const quant=(a,p=.5)=>a.length?round(a.sort((a,b)=>a-b)[Math.floor(p*(a.length-1))]):null
const groupBy=(items,key)=>{
  const h={}
  for(const v of items)(h[key(v)]??=[]).push(v)
  return h
}
const winner=(games,s)=>games.reduce((v,d)=>v+Number(d.w===s),0)
function cohort(games,s){
  const w=winner(games,s)
  return {n:games.length,w,wr:per(w,games.length)}
}
// Compare within the exact same ordered pair of tarot cards. Weight a
// stratum by n1*n0/n; avoid extrapolating from sparse, missing counterfactuals.
export function within(groups,id,s){
  let difference=0,mass=0,n=0,strata=0
  for(const set of Object.values(groups)){
    const pos=set.filter(d=>d['d'+s].includes(id)),other=set.length-pos.length
    if(other<4||pos.length<4)continue
    const w=winner(pos,s),q=pos.length*other/set.length
    mass+=q;n+=pos.length;strata++
    difference+=q*(w/pos.length-(winner(set,s)-w)/other)
  }
  return {adjusted:n>=25&&mass>=12&&strata>=2?round(100*difference/mass):null,strata,supported:n}
}
function sideStats(e,D,s,pairs){
  const side=s==='p'?0:1,deck='d'+s,bans='b'+s,tarot='t'+s
  const cards=e.PICKS[s].map(id=>{
    const c=e.CARDS[id],chosen=D.filter(m=>m[deck].includes(id))
    const spent=chosen.filter(d=>d.uses[side][id]>0),unplayed=chosen.filter(d=>!d.uses[side][id])
    const ban=D.filter(d=>d[bans].includes(id)).length
    const opening=chosen.filter(d=>d[deck][1]===id).length
    const first=spent.map(d=>d.profile.find(q=>q[1]===s&&q[2]===id))
    const times=first.map((q,i)=>(q[0]-spent[i].start)/20)
    const peak=unplayed.map(d=>Math.max(0,...d.cash.map(q=>q[1+9*side]),...d.profile.filter(q=>q[1]===s).map(q=>q[4])))
    const charge=chosen.flatMap(m=>m.profile.filter(q=>q[2]===id).map(q=>q[3]))
    return {id,name:c.name,side:s,cost:c.cost,cd:c.cd,...cohort(chosen,s),ban,opening,
      pick:per(chosen.length,D.length-ban),used:spent.length,use:per(spent.length,chosen.length),
      casts:charge.length,price:mean(charge),first:quant(times),never:unplayed.length,medianPeak:quant(peak),
      ...within(pairs,id,s)}
  }).sort((a,b)=>b.n-a.n||b.ban-a.ban)
  const tarots=e.TAROTS.map(id=>{
    const dealt=D.filter(d=>d.offers[side].includes(id)),selected=D.filter(d=>d[tarot]===id)
    return {id,name:names[id],...cohort(selected,s),offers:dealt.length,rate:per(selected.length,dealt.length)}
  })
  const combinations=until=>Object.entries(groupBy(D,m=>m[deck].slice(1,until).sort().join('+'))).map(([k,A])=>{
    const t=Object.entries(groupBy(A,m=>m[tarot])).sort((a,b)=>b[1].length-a[1].length)[0]
    const layer=d=>d.tp==='sun'?(d.tz==='sun'?2:0):d.tz==='sun'?1:
      d.tp==='star'?(d.tz==='star'?5:3):d.tz==='star'?4:6
    const breakdown=A.length<20?[]:Object.entries(groupBy(A,layer)).map(([i,rows])=>{
      const live=rows.map(d=>d.cash.find(v=>v[0]===1200)).filter(Boolean)
      return {i:Number(i),...cohort(rows,s),live:live.length,earned:mean(live.map(v=>v[side*9+3]))}
    })
    return {key:k,ids:k.split('+'),names:k.split('+').map(id=>e.CARDS[id].name),...cohort(A,s),mode:names[t[0]],same:t[1].length,breakdown}
  }).sort((a,b)=>b.n-a.n)
  const decks=combinations(4)
  const allHands=combinations(undefined)
  const formations=allHands.filter(v=>v.n>=20)
  const checkpoints=[20,40,60,90,120,180].map(t=>{
    const live=D.map(d=>d.cash.find(q=>q[0]===t*20)).filter(Boolean)
    const vals=k=>mean(live.map(q=>q[side*9+1+k]))
    return {t,n:live.length,money:vals(0),spent:vals(1),earned:vals(2),goals:vals(3),actions:vals(4),farms:vals(5),crop:vals(6)}
  })
  const high=d=>d[deck].some(id=>e.CARDS[id].cost>=150)
  const premium=D.filter(high)
  const expensive=premium.filter(d=>d[deck].some(id=>e.CARDS[id].cost>=150&&d.uses[side][id]))
  const tempos=Object.entries(groupBy(D.flatMap(d=>d.profile.filter(q=>q[1]===s)),q=>q[6])).map(([k,list])=>[k,list.length])
  return {s,...cohort(D,s),cards,tarots,decks:decks.filter(d=>d.n>=6),formations,distinct:allHands.length,checkpoints,
    appearances:cards.filter(v=>v.n).length,active:cards.filter(v=>v.used).length,expensive:expensive.length,
    premium:premium.length,tempos}
}
export async function describe(tag,split='all'){
  const e=await engine(tag),cfg=JSON.parse(fs.readFileSync(path.join(safe(tag),'audit.json')))
  const D=[...verified(tag,split)]
  const pairs=groupBy(D,d=>d.tp+'/'+d.tz)
  const both=Object.entries(pairs).map(([name,A])=>({id:name,...cohort(A,'p')}))
  const times=D.map(d=>d.time)
  const pairCI=estimate(Object.values(groupBy(D,m=>m.seed)).map(g=>winner(g,'p')/g.length))
  const sum=k=>total(D.map(d=>d[k].length))
  const info={tag,rules:cfg.rules,ai:cfg.ai,hash:cfg.hash,scheduled:cfg.pairs*2,train:cfg.train,validation:cfg.val,
    n:D.length,excluded:cfg.excluded.length*2,ci:pairCI,mean:mean(times),median:quant(times),p10:quant(times,.1),p90:quant(times,.9),
    both,names,moves:sum('moves'),picks:sum('trees'),search:sum('search'),casts:sum('profile'),states:cfg.states,
    p:sideStats(e,D,'p',pairs),z:sideStats(e,D,'z',pairs)}
  record(path.join(safe(tag),split+'.json'),info)
  return info
}
export function experiments(tag){
  const dir=path.join(safe(tag),'controls')
  if(!fs.existsSync(dir))return []
  const effects=[]
  for(const experiment of fs.readdirSync(dir)){
    const dest=path.join(dir,experiment)
    if(!fs.existsSync(path.join(dest,'result.json')))continue
    const {expr,ids}=JSON.parse(fs.readFileSync(path.join(dest,'plan.json')))
    const q=ids.map(k=>path.join(dest,k+'.json')).filter(f=>fs.existsSync(f)).map(f=>JSON.parse(fs.readFileSync(f)))
    if(!q.length)continue
    const sites=q.map(j=>j.after.won-j.before.won)
    const gains=sites.filter(n=>n>0).length,losses=sites.filter(n=>n<0).length
    effects.push({experiment,expr,s:q[0].s,scheduled:ids.length,n:q.length,base:q.filter(v=>v.before.won).length,win:q.filter(v=>v.after.won).length,
      used:q.filter(v=>v.before.played.every(Boolean)).length,changed:q.filter(v=>v.after.played.every(Boolean)).length,
      gains,losses,...estimate(sites),exact:signed(gains,losses)})
  }
  return effects
}
if(process.argv[1]&&pathToFileURL(path.resolve(process.argv[1])).href===import.meta.url){
  const [tag,split]=process.argv.slice(2)
  const v=await describe(tag,split||'train')
  console.log(tag,v.n,v.ci,'time',v.median,v.p90,'turns',v.moves)
  for(const a of [v.p,v.z]){
    console.log(a.s,a.wr,'high',a.expensive+'/'+a.premium,'played',a.active,'picked',a.appearances)
    console.log(a.cards.filter(c=>c.adjusted!==null).sort((a,b)=>b.adjusted-a.adjusted).map(c=>c.id+'='+c.adjusted).join(' '))
  }
}
