// Local self-play only. No community bindings, no room connections, no personal identifiers.
// Use --snapshot once to freeze the live engine before starting workers.
// node tools/eve-lab.mjs --snapshot --tag=mirror --pairs=512 --first=6100000 --workers=8
import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'
import assert from 'node:assert/strict'
import {pathToFileURL} from 'node:url'
import {createHash} from 'node:crypto'
import {Worker,isMainThread,workerData,parentPort} from 'node:worker_threads'

const arg=(key,d)=>process.argv.find(v=>v.startsWith('--'+key+'='))?.split('=').slice(1).join('=')??d
export const root=()=>{
  const folder=process.env.STAR_LAB
  if(!folder||!path.isAbsolute(folder))throw Error('Set STAR_LAB outside public assets')
  return path.join(folder,'mirror')
}
export const safe=id=>{
  if(!/^[\w-]{1,48}$/.test(id))throw Error('Invalid lab tag')
  return path.join(root(),id)
}
export const entry=(id,file)=>pathToFileURL(path.join(safe(id),file)).href
export const load=(id,file)=>import(entry(id,file))
export const pairName=(tag,seed)=>path.join(safe(tag),'pairs',seed+'.json')
export function record(dest,body){
  const tmp=dest+'.'+process.pid+'.new'
  fs.writeFileSync(tmp,JSON.stringify(body))
  fs.renameSync(tmp,dest)
}
export function freeze(tag,overrides={}){
  assert(Object.keys(overrides).every(k=>['solo/position.js','solo/version.js'].includes(k)))
  const dir=safe(tag)
  if(fs.existsSync(path.join(dir,'manifest.json')))throw Error('Existing snapshot '+tag+' cannot be overwritten')
  fs.mkdirSync(path.join(dir,'pairs'),{recursive:true})
  const digest=createHash('sha256')
  for(const lib of ['shared','solo']){
    fs.mkdirSync(path.join(dir,lib),{recursive:true})
    for(const file of fs.readdirSync(lib).filter(k=>k.endsWith('.js')).sort()){
      const data=(overrides[lib+'/'+file]??fs.readFileSync(lib+'/'+file,'utf8')).replaceAll('\r\n','\n')
      digest.update(lib+'/'+file+'\0'+data);fs.writeFileSync(path.join(dir,lib,file),data)
    }
  }
  fs.writeFileSync(path.join(dir,'package.json'),'{"type":"module","private":true}')
  // Instrument only the private copy. Callbacks copy scalars, never game objects,
  // and never touch the policy's RNG, decision budget, order or rules.
  function tap(file,at,hook){
    const dest=path.join(dir,'solo',file)
    const v=fs.readFileSync(dest,'utf8');assert.equal(v.split(at).length,2)
    fs.writeFileSync(dest,v.replace(at,hook+'\n'+at))
  }
  tap('draft-tree.js','  return best.id','  b.traceDraft?.(g,tree.edges,best.id)')
  tap('rollout.js','  return selected.cmd','  b.traceSearch?.(g,edges,selected,urgent)')
  const pathToPlayer=path.join(dir,'solo','player.js')
  const source=fs.readFileSync(pathToPlayer,'utf8')
  const rank='  if(b.level===3&&!b.plan?.train)prefer(view,s,board,actions)'
  if(source.includes(rank)){
    assert.equal(source.split(rank).length,2)
    fs.writeFileSync(pathToPlayer,source.replace(rank,rank+'\n  b.traceList?.(g,actions)'))
  }else tap('player.js','  if(b.level===3&&!b.plan?.train)return landing','  b.traceList?.(g,actions)')
  return digest.digest('hex')
}
export async function engine(tag){
  const importer=tag===null?(_id,name)=>import('../'+name):load
  const api={}
  for(const name of ['shared/match','shared/cards','shared/tarot','solo/adapt','solo/tape','solo/player','solo/perception','solo/version','shared/version']){
    Object.assign(api,await importer(tag,name+'.js'))
  }
  return api
}
export function begin(e,seed,flip){
  const g=e.createMatch('mirror/'+seed,{privateSeed:'draw/'+seed})
  if(flip)[g.p.offers,g.z.offers]=[g.z.offers,g.p.offers]
  return g
}
export const sideOrder=(seed,flip,t)=>((seed+flip+t)&1)?['p','z']:['z','p']
const round=x=>Math.round(x*100)/100
function traceFor(g,b,data){
  const s=b.side
  const compact=c=>c?c.kind==='play'?c.id:c.follow||c.kind+(c.sign??''):'wait'
  b.traceDraft=(v,edges,id)=>{
    data.trees.push([v.tick,s,v.draftAction,id,edges.map(e=>[e.id,e.n,round(e.total/Math.max(1,e.n)),round(e.score)])])
  }
  b.traceList=(v,actions)=>{
    if(!actions.length)return
    const a=actions[0]
    b.offer=[v.tick,compact(a.cmd),round(a.score)]
  }
  b.traceSearch=(v,edges,selected,urgent)=>{
    const ready=edges.filter(e=>e.n>0&&Number.isFinite(e.rank))
    if(ready.length<2)return
    data.search.push([v.tick,s,+urgent,compact(selected.cmd),ready.map(e=>[
      compact(e.cmd),e.cmd?.x??-1,e.cmd?.y??-1,Math.round(e.rank),Math.round(e.score),e.n,e.won,e.lost])])
  }
}
export function summary(g,s){
  const a=g[s]
  const production=g.units.filter(u=>u.hp>0&&u.side===s&&!u.echo&&!u.dukeGrave&&!u.asleep&&
    ['sun','sunshroom','grave','twin'].includes(u.key))
  return [a.money,a.stat.spent,a.stat.earned,a.stat.broken,a.stat.plays,production.length,
    production.reduce((q,u)=>q+(u.key==='twin'?50:u.key==='sunshroom'&&!u.grown?15:u.level>=2?50:25),0),
    a.stat.kills,a.stat.steps]
}
export function agents(e,seed,flip,other=e){
  return {p:e.player('p',3,'eve/'+seed+'/'+flip),z:other.player('z',3,'eve/'+seed+'/'+(1-flip))}
}
export function roll(e,seed,flip,config={}){
  const started=performance.now()
  const g=begin(e,seed,flip),bot=agents(e,seed,flip,config.other||e)
  if(config.deal)config.deal(g,seed,flip)
  const entries={p:e,z:config.other||e}
  const d={seed,flip,offers:[g.p.offers.slice(),g.z.offers.slice()],trees:[],search:[],moves:[],cash:[],err:[],profile:[]}
  if(!config.brief)for(const a of Object.values(bot))traceFor(g,a,d)
  let elapsed=0,battle=false,full=0,gap={p:0,z:0},fullAt={}
  for(;g.phase!=='over'&&g.tick<29500;){
    if(g.phase==='draft'&&config.coach&&!d.coached){
      config.coach(g,bot)
      d.coached=true
    }
    if(g.phase==='battle'&&!battle){
      assert.equal(g.start,g.tick)
      assert(g.p.money===100&&g.z.money===100)
      battle=true;d.start=g.start
      for(const s of ['p','z']){
        const a=g[s]
        d['d'+s]=a.deck.slice();d['t'+s]=a.tarot;d['b'+s]=a.bans.slice()
        assert.equal(a.deck.length,e.slots(g,s))
        assert.equal(a.bans.length,4)
        assert.equal(new Set(a.deck).size,a.deck.length)
      }
    }
    const fight=g.phase==='battle'
    if(fight){
      if(config.onBattle)config.onBattle(g)
      elapsed=g.tick-g.start
      if(elapsed%100===0)d.cash.push([elapsed,...summary(g,'p'),...summary(g,'z')])
      if(g.units.length>full)full=g.units.length
      for(const s of ['p','z'])if(g[s].money>=150)fullAt[s]=(fullAt[s]||0)+1
    }
    for(const s of sideOrder(seed,flip,g.tick)){
      if(g.phase==='over')break
      const ai=bot[s],op=e.others(s),current=entries[s]
      let cmd=current.decision(g,ai)
      if(!cmd)continue
      // Offline matched interventions. A candidate only replaces a legal
      // pick before the normal act(), observation, money and replay paths.
      if(config.pick&&g.phase==='draft'&&cmd.kind==='pick'){
        const replacement=config.pick(g,s,cmd.id)
        if(replacement&&replacement!==cmd.id)cmd={...cmd,id:replacement}
      }
      if(config.tarot?.[s]&&cmd.kind==='tarot')cmd.id=config.tarot[s]
      const old=g.phase,charge=cmd.kind==='play'?e.price(g,s,cmd.id):0
      const money=g[s].money
      const sample=old==='draft'?{...g,p:{...g.p,deck:[...g.p.deck],bans:[...g.p.bans]},z:{...g.z,deck:[...g.z.deck],bans:[...g.z.bans]}}:null
      const tape=e.pack(g.tick,cmd)
      const reason=e.act(g,s,cmd)
      if(reason){d.err.push([s,reason,tape]);continue}
      if(fight||old==='draft')e.observe(sample||g,s,cmd,bot[op].habit)
      if(fight&&cmd.kind==='play'){
        d.profile.push([g.tick,s,cmd.id,charge,money,g[s].money,ai.script||'',ai.offer?.[0]===g.tick?ai.offer[1]:''])
        gap[s]=Math.max(gap[s],g.tick-(ai.lastSpend||g.start))
        ai.lastSpend=g.tick
      }
      d.moves.push([s,...tape])
      if(g.phase==='ready'&&old==='draft'&&config.ready)config.ready(g,d,bot)
    }
    e.advance(g,1)
  }
  d.end=g.tick
  d.w=g.winner;d.time=(g.tick-g.start)/e.TICK_RATE;d.reason=g.reason
  d.stats=[summary(g,'p'),summary(g,'z')]
  d.full=full;d.maxIdle=gap;d.bank=fullAt;d.uses=[g.p.stat.byCard,g.z.stat.byCard]
  d.visits=[bot.p.visits,bot.z.visits];d.ms=Math.round(performance.now()-started)
  return d
}

export async function dispatch(file,jobs,workers,init,step=25){
  if(!jobs.length)return
  // Default to a background job. On a dedicated host the caller can
  // keep the process's inherited priority and set an explicit worker cap.
  if(process.env.STAR_FOREGROUND!=='1')try{os.setPriority(0,os.constants.priority.PRIORITY_BELOW_NORMAL)}catch{}
  const slots=Math.min(workers,jobs.length)
  let done=0,pointer=0
  const clock=performance.now()
  const active=[]
  try{
    await Promise.all(Array.from({length:slots},()=>new Promise((resolve,reject)=>{
      const w=new Worker(file,{workerData:init,execArgv:[]})
      active.push(w)
      w.on('message',msg=>{
        if(msg.error){reject(Error(msg.error));return}
        if(msg.ok){
          done++
          if(done===1||done%step===0||done===jobs.length)
            console.log(done+'/'+jobs.length,'jobs',Math.round((performance.now()-clock)/1000)+'s',msg.note||'')
        }
        if(pointer<jobs.length)w.postMessage(jobs[pointer++])
        else w.postMessage(null)
      })
      w.once('error',reject)
      w.once('exit',code=>code?reject(Error('worker '+code)):resolve())
    })))
  }catch(e){await Promise.allSettled(active.map(w=>w.terminate()));throw e}
}
export function serve(task){
  parentPort.on('message',async data=>{
    if(data===null){parentPort.close();return}
    try{const note=await task(data);parentPort.postMessage({ok:true,note})}
    catch(e){parentPort.postMessage({error:String(e.stack||e).slice(0,1200)})}
  })
  parentPort.postMessage({ready:true})
}

async function main(){
  if(!isMainThread){
    const {tag}=workerData,e=await engine(tag)
    serve(seed=>{
      const matches=[0,1].map(f=>roll(e,seed,f))
      record(pairName(tag,seed),matches)
      return matches.map(m=>m.w+Math.round(m.time)+'s/'+m.err.length+'r').join(' ')
    })
    return
  }
  const tag=arg('tag','release'),first=+arg('first',6100000),pairs=+arg('pairs',512),workers=+arg('workers',8)
  const file=path.join(safe(tag),'manifest.json')
  if(process.argv.includes('--snapshot')){
    const copy=arg('baseline',null)
    let hash
    if(copy){
      assert(!fs.existsSync(file))
      const basis=JSON.parse(fs.readFileSync(path.join(safe(copy),'manifest.json')))
      hash=basis.hash
      fs.mkdirSync(path.join(safe(tag),'pairs'),{recursive:true})
      for(const k of ['shared','solo','package.json'])fs.cpSync(path.join(safe(copy),k),path.join(safe(tag),k),{recursive:true})
    }else hash=freeze(tag)
    const e=await engine(tag)
    record(file,{tag,first,pairs,workers,hash,rules:e.RULE_VERSION,ai:e.AI_VERSION,mode:'full-3v3',version:1})
  }
  const config=JSON.parse(fs.readFileSync(file))
  const jobs=[]
  for(let seed=config.first;seed<config.first+config.pairs;seed++){
    if(!fs.existsSync(pairName(tag,seed)))jobs.push(seed)
  }
  console.log(tag,config.ai,config.rules,jobs.length+' pairs left',workers+' workers')
  await dispatch(new URL(import.meta.url),jobs,workers,{tag},10)
}
if(process.argv[1]&&pathToFileURL(path.resolve(process.argv[1])).href===import.meta.url)await main()
// Imported workers never start a parallel simulation on the same message port.
