// Deterministic head-to-head tournament. Each seed is replayed with
// policies exchanged, identical offers and the same side initiative.
import fs from 'node:fs'
import path from 'node:path'
import {isMainThread,workerData} from 'node:worker_threads'
import {fileURLToPath} from 'node:url'
import assert from 'node:assert/strict'
import {engine,load,safe,record,dispatch,serve,roll} from './eve-lab.mjs'
import {checkGame} from './eve-check-game.mjs'
import {offerSwap,signed} from './eve-crossover.mjs'
import {immutable,read,replica,hash} from './eve-snapshot.mjs'
import {change} from './eve-metrics.mjs'

const name=(tag,i,j,k)=>path.join(safe(tag),'duels',i+'-'+j+'-'+k+'.json')
export function summarize(names,games){
  const n=names.length
  const table=()=>Array.from({length:n},()=>Array(n).fill(null))
  const seats=table(),win=table(),complete=table()
  const cells=[]
  for(let i=0;i<n;i++)for(let j=i+1;j<n;j++){
    const rows=games.filter(d=>d.i===i&&d.j===j)
    if(!rows.length)continue
    const valid=rows.filter(q=>q.a&&q.b)
    const m=valid.length
    if(!m)throw Error('no completed games for '+names[i]+'/'+names[j])
    const p=valid.filter(q=>q.a==='p').length,z=valid.filter(q=>q.b==='z').length
    const gain=valid.filter(q=>q.a==='p'&&q.b==='z').length
    const loss=valid.filter(q=>q.a==='z'&&q.b==='p').length
    const paired=change(valid.map(q=>(Number(q.a==='p')+Number(q.b==='z'))/2))
    const error=valid.reduce((a,v)=>a+v.hidden,0)
    const ending=valid.reduce((a,v)=>a+v.time,0)/(2*m)
    cells.push({i,j,p,z,gain,loss,split:m-gain-loss,paired,sign:signed(gain,loss),
      excluded:rows.length-m,rejectedHidden:error,seconds:ending})
    seats[i][j]=p/m;seats[j][i]=1-z/m
    win[i][j]=paired.mean;win[j][i]=1-paired.mean
    complete[i][j]=complete[j][i]=m
  }
  return {names,seats,win,complete,cells}
}
// Regret matching against the current mixture. Payoffs are shrunk toward
// a split with one neutral pair to avoid a single seed eliminating a model.
export function mixture({names,win,complete},rounds=1024){
  const n=names.length
  const payoff=win.map((r,i)=>r.map((v,j)=>v==null?0:(v-.5)*complete[i][j]/(complete[i][j]+1)))
  const positive=x=>Math.max(x,0),sum=v=>v.reduce((a,b)=>a+b,0)
  const regret=Array(n).fill(0),mass=Array(n).fill(0)
  const expected=prob=>payoff.map(row=>sum(row.map((v,i)=>v*prob[i])))
  for(let t=0;t<rounds;t++){
    const scale=sum(regret.map(positive))
    const q=regret.map(v=>scale?positive(v)/scale:1/n)
    const u=expected(q)
    // A population playing itself in a zero-sum symmetric meta-game
    // has mean payoff zero. Keep signed cumulative regret for each row.
    for(let j=0;j<n;j++){mass[j]+=q[j]/rounds;regret[j]+=u[j]}
  }
  return {probabilities:mass,response:expected(mass),gap:Math.max(...expected(mass))}
}
function indexJobs(n,first,pairs,reference){
  const list=[]
  for(let k=first;k<first+pairs;k++)for(let i=0;i<n;i++)for(let j=i+1;j<n;j++){
    if(!reference||i===0)list.push({i,j,seed:k})
  }
  return list
}
export async function play({tag,names,first,pairs,workers,reference=false}){
  assert(names.length>=2&&new Set(names).size===names.length)
  for(const k of [first,pairs,workers])assert(Number.isSafeInteger(k)&&k>0)
  assert(first+pairs<2147483647)
  const engines=names.map(replica)
  const manifest={tag,first,pairs,engines,reference,version:1}
  fs.mkdirSync(path.join(safe(tag),'duels'),{recursive:true})
  immutable(path.join(safe(tag),'arena.json'),manifest)
  const jobs=indexJobs(names.length,first,pairs,reference)
  const file=({i,j,seed})=>name(tag,i,j,seed)
  await dispatch(new URL(import.meta.url),jobs.filter(q=>!fs.existsSync(file(q))),workers,{tag,names},20)
  const all=jobs.map(q=>{
    const v=read(file(q))
    const {digest,...row}=v
    assert.equal(hash(JSON.stringify(row)),digest,'damaged duel')
    assert(row.i===q.i&&row.j===q.j&&row.seed===q.seed)
    if(row.a&&row.b)assert([row.a,row.b].every(w=>w==='p'||w==='z')&&row.verified)
    return row
  })
  const result=summarize(names,all)
  const plan=reference?null:mixture(result)
  record(path.join(safe(tag),'matrix.json'),{manifest,...result,plan})
  return {...result,plan}
}
async function worker(){
  const {names,tag}=workerData
  const entries=await Promise.all(names.map(engine))
  const tools={...await load(names[0],'solo/features.js'),...await load(names[0],'solo/board.js')}
  serve(({i,j,seed})=>{
    const flip=offerSwap(seed)
    const match=(a,b)=>roll(entries[a],seed,flip,{brief:true,other:entries[b]})
    const a=match(i,j),b=match(j,i)
    assert.deepEqual(a.offers,b.offers)
    const verified=!!a.w&&!!b.w
    let hidden=0
    for(const v of [a,b])if(v.w)hidden+=checkGame(entries[0],v,tools,seed)
    const row={i,j,seed,a:a.w||null,b:b.w||null,verified,hidden,time:a.time+b.time,
      trace:[a,b].map(v=>hash(JSON.stringify(v.moves)))}
    record(name(tag,i,j,seed),{...row,digest:hash(JSON.stringify(row))})
    return [i,j,a.w,b.w].join('/')
  })
}
if(!isMainThread)await worker()
else if(process.argv[1]&&fileURLToPath(import.meta.url)===path.resolve(process.argv[1])){
  const [tag,first,pairs,workers,...names]=process.argv.slice(2)
  const result=await play({tag,first:+first,pairs:+pairs,workers:+workers,names:names.filter(t=>t!=='--reference'),reference:names.includes('--reference')})
  console.log(JSON.stringify(result.win))
}
