/** Deterministic playback / integrity gate for the synthetic research corpus.
 * Nothing from practice rooms is imported. Both orientations stay in one split.
 */
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {pathToFileURL} from 'node:url'
import {isMainThread,workerData} from 'node:worker_threads'
import {engine,begin,pairName,safe,record,dispatch,serve,load,summary} from './eve-lab.mjs'

export const reserved=seed=>seed%5===0
export const fileFor=(tag,seed)=>path.join(safe(tag),'verified',seed+'.json')
export function data(tag){
  const cfg=JSON.parse(fs.readFileSync(path.join(safe(tag),'audit.json')))
  return cfg.accepted
}
export function* verified(tag,split='train'){
  for(const seed of data(tag)){
    if(split!=='all'&&reserved(seed)!==(split==='validation'))continue
    yield* JSON.parse(fs.readFileSync(pairName(tag,seed)))
  }
}
export function replay(e,g,d,tools){
  const x=[],events=[],income=[],hands=[]
  assert(!d.err.length,'rejected command')
  assert(d.w==='p'||d.w==='z','right censored')
  assert(Number.isInteger(d.end)&&d.end>0&&d.end<=29500)
  assert.deepEqual([g.p.offers,g.z.offers],d.offers)
  let j=0,profile=0,hand
  let tick=0
  for(;tick<=d.end;tick++){
    if(g.tick!==tick)throw Error('ended early')
    if(g.phase==='battle'){
      if(tick===g.start){
        assert.equal(d.start,g.start)
        for(const s of ['p','z']){
          const a=g[s]
          assert(a.money===100&&a.deck.length===e.slots(g,s)&&a.bans.length===4)
          assert.equal(new Set(a.deck.concat(a.bans)).size,a.deck.length+4)
          assert.deepEqual(a.deck,d['d'+s])
          assert.deepEqual(a.bans,d['b'+s])
          assert.equal(a.tarot,d['t'+s])
          assert(a.deck.every(k=>e.CARDS[k].side===s))
        }
        hand=tools.lineup(g.p,g.z)
        assert(hand.every(Number.isInteger))
      }
      const dt=tick-g.start
      if(dt%100===0)income.push([dt,...summary(g,'p'),...summary(g,'z')])
      if(dt%155===0){
        const obs=tools.fields(g,tools.inspect(g))
        assert(obs.every(Number.isFinite))
        x.push(obs.map(v=>+v.toFixed(5)))
      }
    }
    while(j<d.moves.length&&d.moves[j][1]===tick){
      const [s,...tape]=d.moves[j++],cmd=e.unpack(tape)
      assert(cmd,'invalid input')
      assert.deepEqual(e.pack(tick,cmd),tape)
      const price=cmd.kind==='play'?e.price(g,s,cmd.id):null,was=g[s].money
      if(g.phase==='draft')hands.push([tick,s,g.draftAction,g.p.deck.length,g.z.deck.length,g.p.bans.length,g.z.bans.length])
      assert(!e.act(g,s,cmd),'illegal replay at '+tick)
      if(price!==null)assert.deepEqual([tick,s,cmd.id,price,was,g[s].money],d.profile[profile++].slice(0,6))
    }
    if(tick!==d.end)e.advance(g,1)
  }
  assert(hand&&x.length)
  assert.equal(j,d.moves.length);assert.equal(profile,d.profile.length)
  assert.equal(g.phase,'over');assert.equal(g.winner,d.w);assert.equal(g.reason,d.reason)
  assert.deepEqual([summary(g,'p'),summary(g,'z')],d.stats)
  assert.deepEqual(income,d.cash)
  assert.deepEqual([g.p.stat.byCard,g.z.stat.byCard],d.uses)
  return {seed:30000000+2*d.seed+d.flip,pair:d.seed,locked:reserved(d.seed),hand,y:+(g.winner==='p'),x}
}
async function entry(){
  if(!isMainThread){
    const {tag}=workerData,e=await engine(tag)
    const tools={...await load(tag,'solo/features.js'),...await load(tag,'solo/board.js')}
    serve(seed=>{
      try{
        const a=JSON.parse(fs.readFileSync(pairName(tag,seed)))
        assert.equal(a.length,2)
        assert.deepEqual(a[0].offers,[a[1].offers[1],a[1].offers[0]])
        const hashes=[]
        const samples=a.map((d,i)=>{
          assert(d.seed===seed&&d.flip===i)
          hashes.push(createHash('sha256').update(JSON.stringify(d.moves)).digest('hex'))
          return replay(e,begin(e,seed,i),d,tools)
        })
        record(fileFor(tag,seed),{hashes,samples})
        return 'ok'
      }catch(err){
        const reason=String(err.stack||err).slice(0,450)
        record(fileFor(tag,seed),{reason});return 'excluded '+seed+' '+reason.slice(0,80)
      }
    })
    return
  }
  const tag=process.argv[2],dir=safe(tag)
  const cfg=JSON.parse(fs.readFileSync(path.join(dir,'manifest.json')))
  const jobs=Array.from({length:cfg.pairs},(_,i)=>cfg.first+i)
  fs.mkdirSync(path.join(dir,'verified'),{recursive:true})
  const jobsLeft=jobs.filter(s=>!fs.existsSync(fileFor(tag,s))||process.argv.includes('--force'))
  await dispatch(new URL(import.meta.url),jobsLeft,Number(process.argv[3])||7,{task:'audit',tag},100)
  const hashes=new Set(),accepted=[],excluded=[],files=[]
  let train=0,val=0,states=0
  const prefix='audit-'+tag
  const rows=[]
  for(const seed of jobs){
    const result=JSON.parse(fs.readFileSync(fileFor(tag,seed)))
    if(result.reason||result.hashes.some(h=>hashes.has(h))||new Set(result.hashes).size!==2){
      excluded.push([seed,result.reason||'duplicate']);continue
    }
    accepted.push(seed);for(const hash of result.hashes)hashes.add(hash)
    if(reserved(seed))val+=2;else train+=2
    for(const m of result.samples){rows.push(JSON.stringify(m));states+=m.x.length}
  }
  record(path.join(dir,'audit.json'),{...cfg,accepted,excluded,train,val,states})
  if(excluded.length)console.log(excluded.length+' excluded pairs',excluded.slice(0,1))
  assert(train&&val&&accepted.length>=cfg.pairs*.95,'insufficient replay coverage')
  const dest=path.join(dir,'value.jsonl')
  fs.writeFileSync(dest,rows.join('\n')+'\n');files.push(dest)
  record(path.join(process.env.STAR_LAB,prefix+'.json'),{source:'mirror',version:cfg.rules,hash:cfg.hash,files})
  console.log(tag,{pairs:accepted.length,train,val,states})
}
if(process.argv[1]&&pathToFileURL(path.resolve(process.argv[1])).href===import.meta.url)await entry()
