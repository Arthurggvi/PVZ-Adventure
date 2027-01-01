// Paired intervention on a frozen crossover. One changed public pick, then
// the same two agents may change their plans. It is valid for this draft
// window only. Neither alternative is appended to the training set.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {isMainThread,workerData} from 'node:worker_threads'
import {safe,load,engine,pairName,record,dispatch,serve,roll} from './eve-lab.mjs'
import {signed} from './eve-crossover.mjs'
const read=f=>JSON.parse(fs.readFileSync(f))
const [run,side,card,atStr,amount,threads,banned='',except='']=process.argv.slice(2)
// Alternative to an ordinal position. Trigger only when the original agent
// actually locks that card. Public conditions are checked at the decision,
// so a future ban never affects the intervention.
const atNumber=Number(atStr)
const opts=isMainThread?{run,side,card,at:atNumber||0,...(atNumber?{}:{replace:atStr,banned,except})}:workerData
const {at}=opts
assert.ok(['p','z'].includes(opts.side)&&/^\w+$/.test(opts.card)&&(Number.isInteger(at)&&at>=1&&at<=6||!at&&/^\w+$/.test(opts.replace)&&/^\w*$/.test(opts.banned+opts.except)))
const index=Number(opts.side==='z'),src=safe(opts.run),meta=read(path.join(src,'manifest.json'))
assert.equal(meta.mode,'cross')
const dir=path.join(src,'branches',opts.side+'-'+opts.card+'-'+(at||[opts.replace,opts.banned,opts.except].join('-')))
const file=i=>path.join(dir,i+'.json')
if(!isMainThread){
  const eve=await engine(opts.run),other=await engine(meta.baseline)
  const {pickError}=await load(opts.run,'shared/draft.js')
  assert.ok(eve.PICKS[opts.side].includes(opts.card))
  serve(seed=>{
    const a=read(pairName(opts.run,seed))[index],s=opts.side
    let branch=null,steps=0
    const l=roll(index?other:eve,seed,a.flip,{other:index?eve:other,brief:true,pick:(g,t,id)=>{
      if(t!==s||branch)return
      ++steps
      if(at?steps!==at:id!==opts.replace)return
      const quiet=!at&&(opts.banned&&!g[s].bans.includes(opts.banned)||g[s].tarot===opts.except)
      branch={tick:g.tick,slot:steps,old:id,id:opts.card,reason:quiet?'prior':id===opts.card?'same':pickError(g,s,opts.card)}
      if(!branch.reason)return opts.card
    }})
    assert(branch)
    const pre=d=>d.moves.filter(m=>m[1]<branch.tick)
    assert.deepEqual(pre(a),pre(l))
    const get=d=>{
      const b=d.profile.filter(row=>row[1]===s&&row[2]===opts.card)
      return {w:d.w===s,valid:!!d.w&&!d.err.length,spent:d.stats[index][1],plays:b.length,first:b.length?b[0][0]-d.start:null,
        paid:b.reduce((q,v)=>q+v[3],0),tempo:d.time,deck:d['d'+s]}
    }
    if(branch.reason)assert.deepEqual(a.moves,l.moves)
    record(file(seed),{seed,branch,a:get(a),b:get(l)})
    return branch.old+'>'+opts.card
  })
}else{
  const size=+amount||meta.pairs
  assert(size<=meta.pairs&&size>0&&Number.isInteger(size))
  fs.mkdirSync(dir,{recursive:true})
  const pool=Array.from({length:size},(_,i)=>meta.first+i)
  assert(pool.every(i=>fs.existsSync(pairName(run,i))))
  const seeds=at?pool:pool.filter(i=>{
    const d=read(pairName(run,i))[index]
    return d['t'+side]!==except&&d['d'+side].includes(opts.replace)&&(!banned||d['b'+side].includes(banned))
  })
  await dispatch(new URL(import.meta.url),seeds.filter(i=>!fs.existsSync(file(i))),+threads||4,opts,16)
  const cases=seeds.map(i=>read(file(i))),v=cases.filter(d=>!d.branch.reason&&d.a.valid&&d.b.valid)
  const sum=f=>v.reduce((s,d)=>s+Number(f(d)),0)
  const wins=sum(d=>d.b.w&&!d.a.w),loss=sum(d=>d.a.w&&!d.b.w)
  const result={...opts,pool:size,total:cases.length,n:v.length,unavailable:cases.filter(d=>d.branch.reason).length,
    old:sum(d=>d.a.w),next:sum(d=>d.b.w),spendPer:Math.round(sum(d=>d.b.spent-d.a.spent)/Math.max(1,v.length)),wins,loss,p:signed(wins,loss),
    played:sum(d=>d.b.plays>0),meanSpend:sum(d=>d.b.paid)/Math.max(1,v.length)}
  record(path.join(dir,'report.json'),result)
  console.log(JSON.stringify(result))
}
