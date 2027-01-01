// Mine counterfactual preferences from full verified matched games only.
// One training group is a seed pair; mirrored games and all their branches
// stay together. Never use reserved() groups for fitting or parameter search.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {isMainThread,workerData} from 'node:worker_threads'
import {data,reserved} from './eve-audit.mjs'
import {safe,dispatch,serve,engine,record,load,pairName,begin} from './eve-lab.mjs'
import {menu,continueGame,describe} from './eve-forks-core.mjs'
import {axes} from '../solo/action-features.js'
const [name,source,rival,n,cpu]=process.argv.slice(2)
const cfg=isMainThread?{name,source,rival,total:+n,seconds:+(process.argv[7]||36)}:workerData
const lab=safe(cfg.name),read=f=>JSON.parse(fs.readFileSync(f))
const file=i=>path.join(lab,'blocks',i+'.json')
const a=await engine(cfg.source),b=await engine(cfg.rival),H=a.TICK_RATE,C=a.CARDS
assert(a.RULE_VERSION===b.RULE_VERSION)
if(!isMainThread){
  const env={actor:a,sim:a,rival:b}
  for(const field of ['board','rollout','value','placement','options'])Object.assign(env,await load(cfg.source,'solo/'+field+'.js'))
  function choose(d,s,j){
    const turns=[]
    for(const [i,[who,t,...arr]] of d.moves.entries()){
      if(who!==s||t<d.start||t>=d.end-6*H)continue
      const c=a.unpack([t,...arr])
      if(c.kind==='play'||c.kind==='skill')turns.push({i,cmd:c,t,k:C[c.id],dt:t-d.start})
    }
    const moments=[]
    function add(v,why){
      if(v&&!moments.some(x=>Math.abs(x.t-v.t)<6*H))moments.push({...v,why})
    }
    const rush=turns.filter(x=>x.k&&!x.k.economy&&!x.k.enemy&&!x.k.producer&&x.dt<32*H)
    const pick=r=>r[(d.seed+j)%Math.max(1,r.length)]
    add(rush[j%2]||rush[0]||turns[0],'opening')
    const spells=turns.filter(v=>v.cmd.kind==='skill')
    const finish=turns.filter(v=>v.t>d.end-40*H&&v.t<=d.end-10*H)
    const paid=turns.filter(v=>v.k&&v.k.cost>a.START_FUNDS)
    const economy=turns.filter(v=>v.k?.economy&&v.dt>25*H)
    const bank=[spells,finish,paid,economy,turns]
    for(let i=0;i<bank.length&&moments.length<3;i++){
      const q=bank[(i+j)%bank.length]
      add(pick(q),['skill','danger','expensive','growth','mixed'][bank.indexOf(q)])
    }
    return moments.sort((x,y)=>x.i-y.i)
  }
  function learn(d,s){
    const goals=choose(d,s,d.seed+d.flip),g=begin(a,d.seed,d.flip),habits={p:{},z:{}}
    const results=[]
    let i=0
    for(const goal of goals){
      for(;i<goal.i;i++){
        const [side,t,...row]=d.moves[i]
        a.advance(g,t-g.tick)
        const cmd=a.unpack([t,...row])
        a.observe(g,side,cmd,habits[a.others(side)])
        assert.equal(a.act(g,side,cmd),'')
      }
      a.advance(g,goal.t-g.tick)
      const view=a.perception(g,s),o=env.inspect(view)
      const moves=menu(env,view,s,goal.cmd,7,habits[s])
      if(moves.length<2||moves[0].purpose!=='recorded')continue
      const list=moves.map(x=>describe(a,view,s,o,x.cmd))
      assert(list.every(x=>x.every(Number.isFinite)&&x.length===axes.length))
      const obs=[]
      for(let j=0;j<2;j++){
        const seed=(Math.imul(31,d.seed)+d.flip*131+goal.i*41+j)>>>0
        const root=a.samplePosition(view,s,seed)
        const mode=!j?'auto':(d.seed+goal.i)%2?'guard':'rush'
        const simulated=moves.map(row=>continueGame(env,root,s,row.cmd,seed,mode,cfg.seconds*H,{habits}))
        if(simulated.some(v=>v.invalid))continue
        obs.push({mode,values:simulated.map(v=>v.score),ends:simulated.map(v=>v.result)})
      }
      if(obs.length)results.push({s,i:goal.i,why:goal.why,dt:goal.dt,list:list.map(x=>x.map(n=>Math.round(1000*n)/1000)),obs})
    }
    return results
  }
  serve(seed=>{
    const pair=read(pairName(cfg.source,seed))
    assert.equal(pair.length,2)
    const rows=pair.flatMap(d=>learn(d,(d.flip+seed)%2?'p':'z'))
    record(file(seed),{seed,rows,holdout:reserved(seed)})
    return rows.length
  })
}else{
 const seeds=data(cfg.source).slice(0,cfg.total)
 assert(Number.isInteger(cfg.seconds)&&cfg.seconds>=10&&cfg.seconds<=180)
 assert(seeds.length===cfg.total)
 const m={...cfg,rules:a.RULE_VERSION,ai:a.AI_VERSION,opponent:b.AI_VERSION,seeds,axes,
   rev:createHash('sha256').update(fs.readFileSync(new URL(import.meta.url))).update(fs.readFileSync(new URL('eve-forks-core.mjs',import.meta.url))).update(fs.readFileSync(new URL('../solo/action-features.js',import.meta.url))).digest('hex').slice(0,16)}
 fs.mkdirSync(path.join(lab,'blocks'),{recursive:true})
 const dest=path.join(lab,'manifest.json')
 if(fs.existsSync(dest))assert.deepEqual(m,read(dest));else record(dest,m)
 await dispatch(new URL(import.meta.url),seeds.filter(i=>!fs.existsSync(file(i))),Number(cpu)||6,cfg,12)
 let trials=0,terminal=0,positions=0,locked=0
 for(const i of seeds){
   const d=read(file(i))
   if(d.holdout)locked+=d.rows.length
   positions+=d.rows.length
   for(const r of d.rows)for(const q of r.obs){
     trials+=q.values.length;terminal+=q.ends.filter(Boolean).length
   }
 }
 console.log({trials,positions,locked,terminal})
}
