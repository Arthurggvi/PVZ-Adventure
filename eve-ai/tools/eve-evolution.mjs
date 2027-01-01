// Noisy cross-entropy policy search against a fixed league of opponents.
// One block shares the same offered cards, opponents, base random streams
// and actor ordering. Randomness after an action can diverge naturally.
// Evaluation jobs use separate seeds and never feed back into this script.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {workerData,isMainThread} from 'node:worker_threads'
import {safe,load,engine,roll,record,dispatch,serve,begin,agents} from './eve-lab.mjs'
import {frozenRival,opponents} from './eve-opponents.mjs'
import {battleRunner} from './eve-battle-run.mjs'
import {checkGame} from './eve-check-game.mjs'
const adaptive=isMainThread?process.argv.includes('--curriculum'):workerData.adaptive
const battle=isMainThread?process.argv.includes('--battle'):workerData.battle
const reserve=isMainThread?process.argv.includes('--reserve'):workerData.reserve
const [tag,source,first,generations,population,games,extra,cpu,subset,league,init]=process.argv.slice(2).filter(k=>!k.startsWith('--'))
const params=isMainThread?{tag,battle,reserve,adaptive,source,first:+first,generations:+generations,population:+population,
  games:+games,extra:+extra,subset,league:league.split(','),init:init||null}:workerData
const {league:pool}=params,home=safe(params.tag)
const read=f=>JSON.parse(fs.readFileSync(f)),write=(p,d)=>record(p,d)
const gen=i=>path.join(home,'epoch-'+i)
const trial=(i,j,seed)=>path.join(gen(i),j+'-'+seed+'.json')
const mean=a=>a.reduce((x,y)=>x+y,0)/a.length
// Match the persisted JSON representation of signed zero for exact resumption.
const bounded=x=>Math.round(Math.min(250,Math.max(-240,x)))+0
const version=()=>createHash('sha256').update(fs.readFileSync(new URL(import.meta.url)))
  .update(fs.readFileSync(new URL('eve-opponents.mjs',import.meta.url)))
  .update(battle?fs.readFileSync(new URL('eve-battle-run.mjs',import.meta.url)):'')
  .update(fs.readFileSync(new URL('eve-sparring.mjs',import.meta.url)))
  .update(fs.readFileSync(new URL('eve-imitation.mjs',import.meta.url)))
  .update(fs.readFileSync(new URL(battle?'eve-flow.mjs':reserve?'eve-reserve.mjs':'eve-shape.mjs',import.meta.url))).digest('hex')
if(!isMainThread){
  const challenger=await engine(params.tag)
  const rivals=await Promise.all(pool.map(frozenRival))
  const fast=battle?battleRunner(challenger,rivals):null
  const tools={...await load(params.tag,'solo/features.js'),...await load(params.tag,'solo/board.js')}
  for(const e of rivals)assert.equal(e.RULE_VERSION,challenger.RULE_VERSION)
  serve(({i,j,seed,flip,tz,tp,who,w})=>{
    const now=battle?fast.run(who,seed,flip,w):roll(challenger,seed,flip,{other:rivals[who],brief:true,coach(g,b){if(w)b.p.searchWeights=w}})
    assert.equal(now.tp,tp);assert.equal(now.tz,tz)
    // At the simulation horizon remove this deal for every member of
    // the scored group. It cannot train a label, tiebreak or win rate.
    if(!now.w){
      assert.equal(now.end,29500)
      assert.equal(now.err.length,0)
      write(trial(i,j,seed),{seed,flip,i,j,who,tp,tz,unfinished:true,end:now.end,steps:now.moves.length,
        dp:now.dp,dz:now.dz,stats:now.stats})
      return 'unfinished '+seed+' '+j
    }
    const hidden=checkGame(challenger,now,tools,seed)
    const lane=t=>now.cash.find(a=>a[0]===t*20)?.[4]??now.stats[0][3]
    const gates=now.stats[0][3],early=lane(75),win=+(now.w==='p')
    // Tiebreak on flags only. Even all tiebreaks combined in a block weigh
    // less than one additional terminal victory.
    // Multiple lanes can break on the same simulation step. Keep their raw
    // totals but cap the entire tiebreak before comparing completed games.
    const progress=Math.min(1,(2*gates+early)/(3*challenger.GOAL))
    assert(Number.isFinite(progress)&&progress>=0&&progress<=1)
    const v={seed,flip,i,j,who,tp,tz,win,progress,hidden,early,gates,spent:now.stats[0][1],time:now.time,
      dp:now.dp,dz:now.dz,bp:now.bp,bz:now.bz,uses:now.uses[0],steps:now.moves.length}
    write(trial(i,j,seed),v)
    return i+' '+j+' '+win
  })
}else{
  const {first,generations,population:n,games,extra,subset}=params
  assert(n>=8&&n%4===0&&first>0&&generations>=1&&games>=2&&extra>=0&&+cpu>=1)
  assert(['nonSun','all','sun','star','weak','noDeal','meetStar','behind'].includes(subset))
  const active=await engine(source),rivals=await Promise.all(pool.map(frozenRival))
  assert(!(reserve&&battle),'Select one set of search coordinates')
  assert(!battle||!rivals.some(e=>e.drillDigest),'Battle replay cache requires identical unscripted agents')
  const meta={...params,version:version(),rules:active.RULE_VERSION,ai:active.AI_VERSION,
    opponents:rivals.map(e=>e.AI_VERSION),drills:rivals.map(e=>e.drillDigest||null)}
  const manifest=path.join(home,'manifest.json')
  if(!fs.existsSync(manifest)){
    fs.mkdirSync(home,{recursive:true})
    for(const dir of ['solo','shared','package.json'])fs.cpSync(path.join(safe(source),dir),path.join(home,dir),{recursive:true})
    if(battle){
      fs.copyFileSync(new URL('eve-flow.mjs',import.meta.url),path.join(home,'solo','shape.js'))
      const file=path.join(home,'solo','player.js'),code=fs.readFileSync(file,'utf8')
      const hook='    planting(view,board,actions)'
      assert.equal(code.split(hook).length,2)
      fs.writeFileSync(file,"import {shapeAction} from './shape.js'\n"+code.replace(hook,hook+'\n    if(b.searchWeights)shapeAction(view,board,actions,b.searchWeights)'))
    }else if(reserve){
      fs.copyFileSync(new URL('eve-reserve.mjs',import.meta.url),path.join(home,'solo','shape.js'))
      const file=path.join(home,'solo','draft-tree.js'),code=fs.readFileSync(file,'utf8')
      const hook='  moves.length=Math.min(n,moves.length)'
      assert.equal(code.split(hook).length,2)
      const visit='  if(root&&b.searchWeights)researchReserve(g,s,moves,b.searchWeights)'
      fs.writeFileSync(file,"import {reserve as researchReserve} from './shape.js'\n"+code.replace(hook,visit+'\n'+hook))
    }else{
      fs.copyFileSync(new URL('eve-shape.mjs',import.meta.url),path.join(home,'solo','shape.js'))
      const file=path.join(home,'solo','draft-tree.js'),code=fs.readFileSync(file,'utf8')
      const hook='  if(root)commitments(g,s,moves)'
      assert.equal(code.split(hook).length,2)
      // A deployed root may already have a fitted prior. A search vector
      // replaces it at the same point, never stacking both adjustments.
      const old=code.match(/^  if\(root[^\n]*\)respond\(g,s,moves,[^\n]*\)$/m)
      if(code.includes('respond(g,s,moves,'))assert(old,'unknown online hook')
      const visit='  if(root&&b.searchWeights)researchReply(g,s,moves,b.searchWeights)'
      const inject=old?visit+'\n  else '+old[0].trim():hook+'\n'+visit
      fs.writeFileSync(file,"import {respond as researchReply} from './shape.js'\n"+code.replace(old?.[0]||hook,inject))
    }
    write(manifest,meta)
  }else assert.deepEqual(meta,read(manifest))
  const {stream}=await load(tag,'solo/random.js'),shape=await load(tag,'solo/shape.js')
  const draftAxes=battle?shape.moveAxes:shape.draftAxes
  if(init)assert.deepEqual(read(path.join(safe(init),'solution.json')).axes,draftAxes)
  const center=init?read(path.join(safe(init),'solution.json')).coefficients:Array(draftAxes.length).fill(0)
  const prior={quickBody:105,fastHeavy:-46,repeatWave:45,initial:42,cheapGun:19,finish:35,lockHost:22}
  let mu=init||battle?center:reserve?shape.openingPrior.slice():draftAxes.map(k=>prior[k]||0)
  let sigma=draftAxes.map(()=>battle?44:init?46:reserve?59:83)
  assert.equal(mu.length,draftAxes.length)
  let cursor=first
  const curriculum=adaptive?opponents(pool):null
  function match(i,j,who=(i+j)%pool.length){
    const z=rivals[who]
    for(let r=0;r<200;r++){
      const seed=cursor++,flip=(seed>>1)&1
      if(seed%5===0)continue
      const g=begin(active,seed,flip),b=agents(active,seed,flip,z)
      active.decision(g,b.p);z.decision(g,b.z)
      active.advance(g,27)
      const tp=active.decision(g,b.p).id,tz=z.decision(g,b.z).id
      if(subset==='sun'&&tp!=='sun'||subset==='nonSun'&&tp==='sun'||subset==='star'&&tp!=='star'||
        subset==='behind'&&(tp==='sun'||tz!=='sun')||subset==='noDeal'&&['sun','star','death'].includes(tp)||subset==='weak'&&['sun','star'].includes(tp)||subset==='meetStar'&&tz!=='star')continue
      return {seed,flip,who,tp,tz}
    }
    throw Error('not enough natural deals')
  }
  const history=[]
  for(let i=0;i<generations;i++){
    const random=stream(tag+'/weights/'+first+'/'+i)
    const normal=()=>Math.sqrt(-2*Math.log(Math.max(1e-15,random())))*Math.cos(Math.PI*2*random())
    const candidates=[null,mu.map(bounded)]
    for(let k=0;k<n/2;k++){
      const delta=sigma.map(sd=>normal()*sd)
      for(const sign of [-1,1])candidates.push(mu.map((v,j)=>bounded(v+sign*delta[j])))
    }
    const dealers=stream(tag+'/opponents/'+first+'/'+i)
    const order=curriculum?[...curriculum.draw(games,dealers),...curriculum.draw(extra,dealers)]:[]
    const all=Array.from({length:games+extra},(_,j)=>match(i,j,order[j]))
    const cohort=candidates.map((_,j)=>j)
    const state={mu,sigma,candidates,all}
    const loc=path.join(gen(i),'state.json')
    fs.mkdirSync(gen(i),{recursive:true})
    if(fs.existsSync(loc))assert.deepEqual(read(loc),state)
    else write(loc,state)
    const unresolved=new Set()
    async function score(list,m){
      const draws=all.slice(0,m)
      const jobs=draws.flatMap(d=>list.map(j=>({i,j,w:candidates[j],...d}))).filter(x=>!fs.existsSync(trial(i,x.j,x.seed)))
      await dispatch(new URL(import.meta.url),jobs,+cpu,params,160)
      const rows=list.map(j=>draws.map(({seed})=>read(trial(i,j,seed))))
      for(const runs of rows)for(const r of runs)if(r.unfinished)unresolved.add(r.seed)
      assert(unresolved.size<=Math.max(1,Math.floor(m/4))&&unresolved.size<m,'too many incomplete games')
      return list.map((j,index)=>{
        const runs=rows[index].filter(r=>!unresolved.has(r.seed))
        const wins=runs.reduce((n,q)=>n+q.win,0),utility=wins+.75*mean(runs.map(q=>q.progress))
        const hidden=runs.reduce((n,q)=>n+q.hidden,0)
        return {j,wins,utility,hidden}
      }).sort((a,b)=>b.utility-a.utility||a.j-b.j)
    }
    const screen=await score(cohort,games)
    const qualified=[0,1,...screen.filter(q=>q.j>1).slice(0,n/2).map(q=>q.j)]
    const list=extra?await score(qualified,games+extra):screen
    const results=list.filter(q=>q.j>0)
    const best=results.slice(0,n/4).map(q=>candidates[q.j])
    const base=list.find(q=>q.j===0),current=list.find(q=>q.j===1),next=results[0]
    const measured={i,base,current,next,m:games+extra-unresolved.size,unresolved:[...unresolved],
      trials:n*games+games*2+qualified.length*extra,coefficients:candidates[1]}
    if(curriculum){
      const ends=all.filter(d=>!unresolved.has(d.seed)).map(d=>read(trial(i,1,d.seed)))
      const prior=curriculum.weights()
      curriculum.update(ends)
      measured.league=pool.map((rival,who)=>{
        const q=ends.filter(d=>d.who===who)
        return {rival,n:q.length,wins:q.filter(r=>r.win).length,prior:prior[who],rate:curriculum.rates()[who],next:curriculum.weights()[who]}
      })
    }
    history.push(measured)
    write(path.join(gen(i),'result.json'),{...measured,screen,list})
    const smooth=.65
    const target=mu.map((_,j)=>mean(best.map(a=>a[j])))
    const jitter=Math.max(6,21*(1-i/generations))
    sigma=sigma.map((v,j)=>Math.min(105,Math.sqrt((1-smooth)*v*v+smooth*mean(best.map(a=>(a[j]-target[j])**2))+jitter*jitter)))
    mu=mu.map((v,j)=>(1-smooth)*v+smooth*target[j])
    console.log('generation',i+1,'n',measured.m,'base',base.wins,'mean',current.wins,'best',next.wins,'sigma',mean(sigma).toFixed(1))
    write(path.join(home,'solution.json'),{tag,subset,cursor,axes:draftAxes,coefficients:mu.map(bounded),history})
  }
}
