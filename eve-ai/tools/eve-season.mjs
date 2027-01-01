// Reproducible, pair-clustered Eve experiments. No network, user data, room
// endpoints or changes to DC. Data and frozen rules live only under STAR_LAB.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import os from 'node:os'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {gzipSync,gunzipSync} from 'node:zlib'
import {createHash,randomUUID} from 'node:crypto'
import {isMainThread,workerData,threadId} from 'node:worker_threads'
import {safe,freeze,engine,load,dispatch,serve,roll,record,root} from './eve-lab.mjs'

const sha=v=>createHash('sha256').update(v).digest('hex')
const get=(k,def)=>process.argv.find(v=>v.startsWith('--'+k+'='))?.slice(k.length+3)??def
const flag=k=>process.argv.includes('--'+k)
const read=f=>JSON.parse(fs.readFileSync(f,'utf8'))
const hash=v=>sha(JSON.stringify(v))
const sides=['p','z'],spends=[150,175,200,300,500]
const schema=2
const fileFor=(tag,i)=>path.join(safe(tag),'shards','c'+i.toString().padStart(7,'0')+'.json.gz')
const info=t=>path.join(safe(t),'manifest.json')
const runner=()=>sha(fs.readFileSync(fileURLToPath(import.meta.url),'utf8').replaceAll('\r\n','\n')+'\n'+
 fs.readFileSync(fileURLToPath(new URL('eve-lab.mjs',import.meta.url)),'utf8').replaceAll('\r\n','\n'))
function fingerprint(tag){
 const h=createHash('sha256')
 for(const dir of ['shared','solo']){
  const d=path.join(safe(tag),dir)
  for(const name of fs.readdirSync(d).filter(k=>k.endsWith('.js')).sort()){
   h.update(dir+'/'+name+'\0'+fs.readFileSync(path.join(d,name),'utf8').replaceAll('\r\n','\n'))
  }
 }
 return h.digest('hex')
}
function copy(tag,src){
 assert(fs.existsSync(info(src)),'missing frozen version '+src)
 assert.notEqual(read(info(src)).mode,'lab-variant','start from an unmodified snapshot')
 const from=safe(src),to=safe(tag)
 for(const name of ['solo','shared','package.json'])fs.cpSync(path.join(from,name),path.join(to,name),{recursive:true})
 return fingerprint(tag)
}
export function interval(n,mean,sum2){
 if(n<2)return {n,mean:n?mean:null,lo:null,hi:null}
 const d=1.96*Math.sqrt(Math.max(0,sum2-n*mean*mean)/(n*(n-1)))
 return {n,mean,lo:mean-d,hi:mean+d}
}
export function signedWins(a,b){
 // Exact two-sided matched sign test. Starting at 2^-n would underflow.
 const n=a+b,k=Math.min(a,b)
 if(!n||2*k>=n-1)return 1
 if(!k)return 2**(1-n)
 let log=-n*Math.LN2
 for(let j=1;j<=k;j++)log+=Math.log((n-j+1)/j)
 let term=1,total=1
 for(let j=k;j>0;j--){
  term*=j/(n+1-j)
  total+=term
  if(term<total*1e-16)break
 }
 return Math.min(1,Math.exp(log+Math.log(total)+Math.LN2))
}
function configOK(meta){
 assert.equal(meta.mode,'season')
 assert.equal(meta.schema,schema)
 assert.ok(Number.isSafeInteger(meta.first)&&meta.first>=1&&meta.first+meta.pairs<0x7fffffff)
 assert.ok(Number.isSafeInteger(meta.pairs)&&meta.pairs>0&&meta.pairs<=5e6)
 assert.ok(Number.isInteger(meta.chunk)&&meta.chunk>=1&&meta.chunk<=1024)
 assert.ok(Number.isInteger(meta.keep)&&meta.keep>=0)
 assert.ok(Number.isInteger(meta.step)&&meta.step>=1&&meta.step<=20)
 if(meta.anchor)assert(meta.tune&&!meta.change&&!meta.compare)
 if(meta.change){
  assert(['p','z'].includes(meta.change.side)&&/^\w+$/.test(meta.change.id))
  assert(Number.isInteger(meta.change.slot)&&meta.change.slot>=1&&meta.change.slot<=6)
 }
 const {uid,...cfg}=meta
 if(uid)assert.equal(uid,hash(cfg),'manifest altered')
 return meta
}
// A controlled price or reuse-CD experiment lives only in a sibling lab
// snapshot. The catalogue is patched before any agent imports/scans it.
// Keep the same learned weights, rules prior, initial delay and random deal.
// The variant has a separate fingerprint and is not eligible for --from.
export function editSpec(value,e){
  if(!value)return null
  const [id,field,amount,...extra]=value.split(':')
  assert(!extra.length&&/^\w+$/.test(id)&&['cost','cd'].includes(field),'use --tune=card:cost:amount or card:cd:seconds')
  const d=e.CARDS[id],to=Number(amount)
  assert(d&&e.PICKS[d.side]?.includes(id),'only selectable cards can be varied')
  assert(/^\d+(\.\d+)?$/.test(amount)&&Number.isFinite(to)&&to!==d[field],'supply a new finite amount')
  if(field==='cost')assert(Number.isInteger(to)&&to>=0&&to<=10000)
  else assert(Number.isInteger(to*e.TICK_RATE)&&to>0&&to<=600,'duration must be a whole number of ticks')
  return {id,field,side:d.side,from:d[field],to}
}
// Rare cards can be absent on both sides of a pure price experiment.
// Opt in to a separate estimand: secure the requested package by a legal
// pick number on both arms. Never undo a ban or grant a free extra card.
export function packageFor(e,spec,slot){
  assert(spec&&Number.isInteger(slot)&&slot>=1&&slot<=6,'--anchor=1..6 requires --tune')
  const {id,side}=spec
  const cards=[],seen=new Set()
  function include(k){
    if(seen.has(k))return
    assert(e.PICKS[side].includes(k),'invalid requirement')
    seen.add(k)
    const d=e.CARDS[k]
    if(d.requires)include(d.requires)
    if(d.mushroom)include('coffee')
    cards.push(k)
  }
  include(id)
  assert(slot>=cards.length,'anchor has no room for its full package')
  return {slot,side,cards}
}
export function legalAnchor(spec,pickError){
  let count=0
  return (g,s)=>{
    if(g.draftAction!=='pick'||s!==spec.side||++count>spec.slot)return
    const missing=spec.cards.filter(k=>!g[s].deck.includes(k))
    if(!missing.length||missing.length<spec.slot-count+1)return
    if(missing.some(k=>g[s].bans.includes(k))||pickError(g,s,missing[0]))return
    return missing[0]
  }
}
function checkStamps(){
 const digest=(lib,head)=>{const h=createHash('sha256').update(head)
   for(const f of fs.readdirSync(lib).filter(f=>f.endsWith('.js')&&f!=='version.js').sort())
     h.update(f+'\0'+fs.readFileSync(path.join(lib,f),'utf8').replaceAll('\r\n','\n'))
   if(lib==='solo')h.update(fs.readFileSync('client/opponent.js','utf8').replaceAll('\r\n','\n'))
   const digest=h.digest('hex').slice(0,16)
   assert.ok(fs.readFileSync(lib+'/version.js','utf8').includes("'"+digest+"'"),lib+' is unstamped; build before freezing')
   return digest
 }
 digest('solo',digest('shared',''))
}
async function variant(cfg,e){
 const spec=editSpec(cfg.tune,e),name=cfg.tag+'-ab',dir=safe(name)
 const {id,field,to}=spec
 fs.mkdirSync(dir)
 for(const part of ['shared','solo','package.json'])fs.cpSync(path.join(safe(cfg.tag),part),path.join(dir,part),{recursive:true})
 fs.appendFileSync(path.join(dir,'shared','cards.js'),'\n// Isolated lab only\nObject.assign(CARDS['+JSON.stringify(id)+'],'+JSON.stringify({[field]:to})+')\n')
 const v=await engine(name)
 assert.equal(v.CARDS[id][field],to)
 assert.equal(v.CARDS[id].initial,e.CARDS[id].initial)
 assert.equal(e.CARDS[id][field],spec.from)
 assert.equal(v.START_FUNDS,e.START_FUNDS)
 const fingerprintId=fingerprint(name)
 record(info(name),{tag:name,mode:'lab-variant',parent:cfg.tag,sha:fingerprintId,spec})
 return {name,fingerprint:fingerprintId,spec}
}
async function snapshot(tag){
 const dst=safe(tag)
 assert(!fs.existsSync(dst),'use a new tag; the current snapshot cannot be overwritten')
 const rel=path.relative(path.resolve('public'),root())
 assert(path.isAbsolute(rel)||rel.startsWith('..'+path.sep),'STAR_LAB must be private')
 const id=get('pick',''),change=id?{side:get('side','p'),id,slot:+get('slot','6')}:null
 const anchor=+get('anchor','0')
 if(get('anchor',''))assert(get('tune','')&&Number.isInteger(anchor)&&anchor>0&&anchor<=6,'use --anchor=1..6 with --tune')
 const cfg={tag,mode:'season',schema,first:+get('first','10000000'),pairs:+get('games','256')/2,
   chunk:+get('chunk','24'),keep:+get('keep','0'),step:+get('sample-ticks','20'),
   source:get('from',''),compare:get('compare',''),tune:get('tune',''),change,runner:runner()}
 configOK(cfg)
 assert([cfg.compare,cfg.change,cfg.tune].filter(Boolean).length<=1,'one intervention per experiment')
 if(!cfg.source)checkStamps()
 if(cfg.tune)assert(!fs.existsSync(safe(tag+'-ab')),'use a fresh tag for comparison')
 const stage=path.join(dst,'shards')
 fs.mkdirSync(stage,{recursive:true})
 cfg.srcHash=cfg.source?copy(tag,cfg.source):freeze(tag)
 cfg.fingerprint=fingerprint(tag)
 cfg.opponent=cfg.compare?fingerprint(cfg.compare):null
 const e=await engine(tag)
 cfg.ai=e.AI_VERSION;cfg.rules=e.RULE_VERSION
 if(anchor)cfg.anchor=packageFor(e,editSpec(cfg.tune,e),anchor)
 if(cfg.tune)cfg.variant=await variant(cfg,e)
 if(id)assert(e.PICKS[change.side].includes(id),'unknown card on requested side')
 if(cfg.compare)assert.equal((await engine(cfg.compare)).RULE_VERSION,cfg.rules)
 cfg.uid=hash(cfg)
 const runnerDir=path.join(dst,'runner')
 fs.mkdirSync(runnerDir,{recursive:true})
 for(const script of ['eve-season.mjs','eve-lab.mjs'])fs.copyFileSync(fileURLToPath(new URL(script,import.meta.url)),path.join(runnerDir,script))
 record(info(tag),cfg)
 return cfg
}
const check=meta=>{
 configOK(meta)
 assert.equal(fingerprint(meta.tag),meta.fingerprint,'frozen code differs')
 if(meta.compare)assert.equal(fingerprint(meta.compare),meta.opponent,'reference differs')
 if(meta.variant)assert.equal(fingerprint(meta.variant.name),meta.variant.fingerprint,'lab variant differs')
 assert.equal(runner(),meta.runner,'runner changed; finish with the same runner')
}
function bounds(m,i){
 const start=i*m.chunk
 assert(Number.isInteger(i)&&i>=0&&start<m.pairs)
 return [m.first+start,Math.min(m.pairs-start,m.chunk)]
}
export function sliceOf(n,shard,total){
 assert(Number.isSafeInteger(n)&&n>=0&&Number.isInteger(shard)&&Number.isInteger(total)&&total>=1&&shard>=0&&shard<total)
 const a=[]
 for(let i=shard;i<n;i+=total)a.push(i)
 return a
}

// Probe only once per configured step, not once per candidate per engine tick.
// The actual spend and first deployment come from the command stream. A short
// legal opening can fall between samples; preserve 'observed' as a lower bound.
function tracker(e,probe,step){
 const log=[{},{}],C=e.CARDS
 function onBattle(g){
   if((g.tick-g.start)%step)return
   for(let j=0;j<2;j++){
     const s=sides[j],a=g[s]
     for(const k of a.deck){
       if(C[k].economy||a.stat.byCard[k])continue
       const slot=log[j][k]??=[0,0,0]
       if((a.cd[k]||0)>g.tick||(a.nextPlay||0)>g.tick)continue
       slot[0]++
       if(a.money<e.price(g,s,k))continue
       slot[1]++
       if(probe.priceError(g,s,k))continue
       if(g.units.length>=110&&probe.roomLeft(g)<=0)continue
       let found=false
       for(let x=0;x<e.COLS&&!found;x++)for(let y=0;y<e.ROWS;y++){
         if(!probe.spotError(g,s,k,s==='p'?x:e.COLS-1-x,y)){found=true;break}
       }
       if(found)slot[2]++
     }
   }
 }
 return {onBattle,log}
}
async function context(m){
 const e=await engine(m.tag),other=m.compare?await engine(m.compare):m.variant?await engine(m.variant.name):e
 assert.equal(e.RULE_VERSION,other.RULE_VERSION)
 assert(e.ROWS===5&&e.COLS===9)
 const [{spotError,priceError},{roomLeft},{pickError}]=await Promise.all(
   ['shared/battle.js','shared/field.js','shared/draft.js'].map(f=>load(m.tag,f)))
 const changed=m.variant?{...await load(m.variant.name,'shared/battle.js'),...await load(m.variant.name,'shared/field.js')}:null
 return {e,other,probe:{spotError,priceError,roomLeft},changed,pickError}
}
function condense(d,log,keep){
 const stats=[]
 for(let j=0;j<2;j++){
   const s=sides[j],used={},deck=d['d'+s]
   for(const [tick,who,k,charge] of d.profile)if(who===s){
     const slot=used[k]??=[tick-d.start,0,0,0]
     slot[1]++;slot[2]+=charge;slot[3]=Math.max(charge,slot[3])
   }
   stats.push({tarot:d['t'+s],deck,bans:d['b'+s],used,log:log[j],stat:d.stats[j]})
 }
 const diag=d.err.length||!d.w
 return {w:d.w||null,flip:d.flip,duration:d.end-d.start,reason:d.reason,errs:d.err.length,stats,hash:hash(d.moves).slice(0,24),
   ...(diag||keep?{moves:d.moves,err:d.err}:{})}
}
function runPair(m,ctx,seed,verbose=false){
 const {e,other,probe,pickError}=ctx,change=m.change
 let branch=null,which=0
 const pick=(g,s,id)=>{
   if(!change||s!==change.side||g.draftAction!=='pick'||++which!==change.slot)return
   const blocked=id===change.id?'same':pickError(g,s,change.id)?'illegal':''
   branch={tick:g.tick,id,blocked}
   if(!blocked)return change.id
 }
 const keep=m.keep>0&&(seed-m.first)%m.keep===0,base=seed%2
 const a=tracker(e,probe,m.step),b=tracker(m.variant?other:e,ctx.changed||probe,m.step)
 const anchor=()=>m.anchor?{pick:legalAnchor(m.anchor,pickError)}:{}
 const first=roll(e,seed,base,{brief:!verbose,other:m.variant?e:other,onBattle:a.onBattle,...anchor()})
 const second=roll(other,seed,m.compare||change||m.variant?base:1-base,
   {brief:!verbose,other:m.variant?other:e,onBattle:b.onBattle,...(change?{pick}:anchor())})
 assert.deepEqual(first.offers,m.compare||change||m.variant?second.offers:second.offers.slice().reverse())
 if(change){
   if(!branch)branch={tick:-1,id:'',blocked:'absent'}
   const prefix=d=>branch.blocked?d.moves:d.moves.filter(q=>q[1]<branch.tick)
   assert.deepEqual(prefix(first),prefix(second),'mismatched pre-intervention')
 }
 if(m.anchor){
   const {side,cards}=m.anchor
   const eligible=d=>cards.every(id=>d['d'+side].includes(id))
   branch={blocked:eligible(first)&&eligible(second)?'':'unavailable'}
 }
 const row={seed,branch,games:[condense(first,a.log,keep),condense(second,b.log,keep)]}
 if(verbose)return {row,tapes:[first,second]}
 return row
}
function inspect(m,i,file=fileFor(m.tag,i)){
 const data=JSON.parse(gunzipSync(fs.readFileSync(file)))
 const [start,count]=bounds(m,i)
 assert.equal(data.uid,m.uid,'a shard belongs to another run')
 assert.equal(data.i,i)
 assert.equal(data.rows.length,count)
 assert.equal(data.hash,hash(data.rows),'shard content mismatch')
 for(let j=0;j<count;j++){
   assert.equal(data.rows[j].seed,start+j)
   assert.equal(data.rows[j].games.length,2)
 }
 return data.rows
}
function atom(m,i,rows){
 const dst=fileFor(m.tag,i),tmp=dst+'.'+process.pid+'-'+threadId+'.tmp'
 const body={uid:m.uid,i,rows,hash:hash(rows)}
 fs.writeFileSync(tmp,gzipSync(JSON.stringify(body),{level:5}))
 inspect(m,i,tmp)
 if(fs.existsSync(dst)){
   assert.equal(hash(inspect(m,i)),body.hash,'conflicting shard')
   fs.unlinkSync(tmp)
 }else fs.renameSync(tmp,dst)
}
// A claim belongs to a chunk, not a particular partition. Changing the
// number of workers or redistributing the unfinished work is safe. Publish
// a complete PID record atomically so readers never parse a half-written lock.
export function claimChunk(lock){
 const note={host:os.hostname(),pid:process.pid,threadId,token:randomUUID()}
 const tmp=lock+'.'+note.token+'.new'
 fs.writeFileSync(tmp,JSON.stringify(note),{flag:'wx'})
 try{
   for(let tries=0;tries<3;tries++){
     try{
       fs.linkSync(tmp,lock)
       return ()=>{
         if(fs.existsSync(lock)&&read(lock).token===note.token)fs.unlinkSync(lock)
       }
     }catch(err){
       if(err.code!=='EEXIST')throw err
       try{
         const old=read(lock)
         if(old.host!==note.host||old.pid===process.pid)return null
         try{process.kill(old.pid,0);return null}
         catch(e){if(e.code!=='ESRCH')return null}
         if(read(lock).token!==old.token)continue
         fs.unlinkSync(lock)
       }catch(e){if(e.code!=='ENOENT')throw e}
     }
   }
   return null
 }finally{fs.unlinkSync(tmp)}
}
async function chunk(m,ctx,i){
 const file=fileFor(m.tag,i)
 const release=claimChunk(file+'.lease')
 if(!release)return 'busy '+i
 try{return await simulateChunk(m,ctx,i)}
 finally{release()}
}
async function simulateChunk(m,ctx,i){
 const [start,n]=bounds(m,i),dest=fileFor(m.tag,i)
 if(fs.existsSync(dest)){inspect(m,i);return 'verified'}
 const dir=dest+'.parts'
 fs.mkdirSync(dir,{recursive:true})
 const rows=[]
 for(let off=0;off<n;off++){
   const seed=start+off,f=path.join(dir,seed+'.json')
   if(!fs.existsSync(f)){
     const row=runPair(m,ctx,seed)
     record(f,{uid:m.uid,row,hash:hash(row)})
   }
   const part=read(f)
   assert.equal(part.uid,m.uid)
   assert.equal(part.row.seed,seed)
   assert.equal(part.hash,hash(part.row))
   rows.push(part.row)
 }
 atom(m,i,rows)
 for(const {seed} of rows)fs.unlinkSync(path.join(dir,seed+'.json'))
 if(!fs.readdirSync(dir).length)fs.rmdirSync(dir)
 return 'pairs '+start+'..'+(start+n-1)
}

function seats(e){
 const a={p:{},z:{},seatCount:0,seatWins:0,seatSeconds:0}
 for(const s of sides){
   const cards={},fees={}
   for(const k of e.PICKS[s])cards[k]={cost:e.CARDS[k].cost,banned:0,chosen:0,won:0,played:0,
     casts:0,spent:0,first:0,blocked:0,cold:0,poor:0,declined:0,changed:0}
   for(const t of spends)fees[t]={picked:0,played:0,paid:0}
   a[s]={n:0,wins:0,cards,fees}
 }
 return a
}
function add(e,t,g,j){
 const s=sides[j],a=g.stats[j],seat=t[s],win=+(g.w===s)
 t.seatCount++;t.seatWins+=win;t.seatSeconds+=g.duration/e.TICK_RATE
 seat.n++;seat.wins+=win
 for(const k of a.bans)if(seat.cards[k])seat.cards[k].banned++
 let chosen=0,played=0,paid=0
 for(const k of a.deck){
  const card=seat.cards[k]
  if(!card)continue
  card.chosen++;card.won+=win
  chosen=Math.max(chosen,card.cost)
  const data=a.used[k]
  if(data){
   card.played++;card.first+=data[0];card.casts+=data[1];card.spent+=data[2]
   played=Math.max(played,card.cost);paid=Math.max(paid,data[3])
  }else{
   const [ready,met,open]=a.log[k]||[]
   card[!ready?'cold':!met?'poor':!open?'blocked':'declined']++
  }
 }
 for(const k in a.used)if(!a.deck.includes(k)&&seat.cards[k])seat.cards[k].changed++
 for(const t of spends){
   const b=seat.fees[t]
   b.picked+=+(chosen>=t);b.played+=+(played>=t);b.paid+=+(paid>=t)
 }
}
async function merge(m,{partial=false}={}){
 const e=await engine(m.tag)
 const swapped=m.variant?await engine(m.variant.name):e,intervention=m.change||m.variant?.spec
 const tallies=m.compare?{test:seats(e),reference:seats(e)}:intervention?{original:seats(e),swap:seats(swapped)}:{mirror:seats(e)}
 const result={tag:m.tag,ai:m.ai,rules:m.rules,uid:m.uid,planned:2*m.pairs,complete:true,
   chunks:0,missing:[],invalid:0,unavailable:0,matched:0,wins:0,loss:0,seconds:0,tallies,
   intervention,anchor:m.anchor,exposed:0,seenInBoth:0,playedInBoth:0,playedInEither:0,sampleTicks:m.step}
 let sum=0,sum2=0
 for(let i=0;i<Math.ceil(m.pairs/m.chunk);i++){
   const file=fileFor(m.tag,i)
   if(!fs.existsSync(file)){
     result.missing.push(i);result.complete=false;continue
   }
   result.chunks++
   for(const {branch,games:[a,b]} of inspect(m,i)){
     if(a.errs||b.errs||!a.w||!b.w){result.invalid++;continue}
     if(branch?.blocked){result.unavailable++;continue}
     let diff
     if(m.compare){
       add(e,tallies.test,a,0);add(e,tallies.reference,a,1)
       add(e,tallies.reference,b,0);add(e,tallies.test,b,1)
       diff=+(a.w==='p') + +(b.w==='z')-1
     }else{
       for(let j=0;j<2;j++){
         add(e,intervention?tallies.original:tallies.mirror,a,j)
         add(swapped,intervention?tallies.swap:tallies.mirror,b,j)
       }
       if(intervention){
         const {side,id}=intervention,index=sides.indexOf(side)
         const saw=v=>v.stats[index].deck.includes(id)||!!v.stats[index].used[id]
         const used=v=>!!v.stats[index].used[id]
         result.playedInEither+=+(used(a)||used(b));result.playedInBoth+=+(used(a)&&used(b))
         result.exposed+=+(saw(a)||saw(b));result.seenInBoth+=+(saw(a)&&saw(b))
       }
       diff=intervention?Number(b.w===intervention.side)-Number(a.w===intervention.side):
         +(a.w==='p') + +(b.w==='p')-1
     }
     result.matched++
     result.wins+=+(diff>0);result.loss+=+(diff<0)
     result.seconds+=(a.duration+b.duration)/e.TICK_RATE
     const val=intervention?diff:(diff+1)*.5
     sum+=val;sum2+=val*val
   }
 }
 result.measure=intervention?'matched win-rate change for '+intervention.side:m.compare?'candidate win rate':'plant win rate'
 const iv=interval(result.matched,sum/Math.max(1,result.matched),sum2)
 result.interval={...iv,lo:iv.lo===null?null:Math.max(intervention?-1:0,iv.lo),hi:iv.hi===null?null:Math.min(1,iv.hi)}
 if(m.anchor)result.measure='matched win-rate change with both decks including '+m.anchor.cards.join('+')
 if(intervention&&!result.playedInEither)result.noCastEvidence=true
 result.p=result.matched?signedWins(result.wins,result.loss):null
 if(!partial)assert(result.complete,'missing '+result.missing.length+' chunks')
 if(result.complete)record(path.join(safe(m.tag),'season.json'),result)
 const {tallies:_a,missing,...brief}=result
 console.log(JSON.stringify({...brief,missing:missing.length}))
 return result
}
// Selective regeneration verifies that a compact row reproduces the exact
// command stream. It can then supply actual search alternatives for training.
async function replay(m,seed){
 assert(Number.isInteger(seed)&&seed>=m.first&&seed<m.first+m.pairs)
 const row=inspect(m,Math.floor((seed-m.first)/m.chunk)).find(r=>r.seed===seed)
 const {row:test,tapes}=runPair(m,await context(m),seed,true)
 assert.deepEqual(test,row,'replay diverged')
 const dest=path.join(safe(m.tag),'recovered')
 fs.mkdirSync(dest,{recursive:true})
 record(path.join(dest,seed+'.json'),tapes)
 console.log('reproduced',seed,row.games.map(v=>v.hash),tapes.map(t=>t.trees.length+t.search.length))
}

async function main(){
 if(!isMainThread){
   const m=workerData,ctx=await context(m)
   serve(i=>chunk(m,ctx,i));return
 }
 const tag=get('tag','')
 if(!tag)throw Error('Set --tag=... and use --create once to freeze a new season')
 const m=flag('create')?await snapshot(tag):read(info(tag))
 check(m)
 assert.equal(m.tag,tag)
 for(const [k,v] of Object.entries({first:m.first,games:m.pairs*2,chunk:m.chunk,keep:m.keep,
   'sample-ticks':m.step,from:m.source,compare:m.compare,tune:m.tune,pick:m.change?.id??'',
   side:m.change?.side??'p',slot:m.change?.slot??6,anchor:m.anchor?.slot??0}))
    assert.equal(String(get(k,v)),String(v),'frozen parameter differs: '+k)
 if(flag('init-only')){console.log('initialised',tag,m.uid);return}
 if(flag('merge')||flag('status'))return merge(m,{partial:flag('status')})
 const seed=get('replay','')
 if(seed)return replay(m,Number(seed))
 const [index,total]=get('shard','0/1').split('/').map(Number)
 const workers=+get('workers',Math.min(8,Math.max(1,os.availableParallelism()-2)))
 assert(Number.isInteger(workers)&&workers>=1&&workers<=os.availableParallelism())
 const all=sliceOf(Math.ceil(m.pairs/m.chunk),index,total)
 const jobs=all.filter(i=>{
   if(!fs.existsSync(fileFor(tag,i)))return true
   inspect(m,i);return false
 })
 console.log('chunks',jobs.length,'pending,',all.length-jobs.length,'already sealed')
 if(jobs.length)await dispatch(new URL(import.meta.url),jobs,workers,m,10)
 if(total===1){
   const summary=await merge(m,{partial:true})
   if(!summary.complete)process.exitCode=2
 }
}
if(process.argv[1]&&pathToFileURL(path.resolve(process.argv[1])).href===import.meta.url)await main()
