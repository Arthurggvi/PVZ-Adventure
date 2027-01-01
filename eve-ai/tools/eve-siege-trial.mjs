// A legal pressure test for a family of threats, not an AI win-rate sample.
// Both sides see natural offers. The challenger must pass the real draft
// and use ordinary money and cooldowns, including when its first pick is banned.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import {isMainThread,workerData} from 'node:worker_threads'
import {safe,dispatch,serve,record,load} from './eve-lab.mjs'
import {sampleId,practiceSeat,userSeat} from './eve-practice-core.mjs'

const [tag,candidate,opponent,first='27000000',length='48',threads='4',verify='0']=process.argv.slice(2)
const c=isMainThread?{tag,candidate,opponent,first:+first,length:+length,threads:+threads,verify:verify==='1'}:workerData
const a=await practiceSeat(c.candidate),z=await userSeat(c.opponent)
const {e}=z
assert.equal(e.RULE_VERSION,a.e.RULE_VERSION)
const {priceError,spotError}=await load(c.opponent,'shared/battle.js')
const core=['hazeFlame','hazeLine','ski']
const outfits=[
  {name:'flank',order:[1,2,0],extra:['paper','cone','bobsled'],ban:[],lane:'side'},
  {name:'file',order:[2,1,0],extra:['frostimp','icecar','explorer'],ban:['squash','mine','pepper','snow'],lane:'file'},
  {name:'mix',order:[0,1,2],extra:[],ban:[]},
  {name:'counter',order:[1,0,2],extra:['icecar','neonpaper','football'],ban:['mine','squash','magic','pepper','blover']}
]
function pilot(plan,key,limit){
  const result=z.create(plan,key,limit),{bot,move}=result
  const stats={used:{},first:{},bans:[],other:[]}
  let opening
  function play(g){
    const c=move(g)
    if(g.phase!=='battle')return c
    const u=g.z,age=g.tick-g.start
    if(!opening){
      opening=true
      stats.bans=u.bans.slice()
      stats.other=g.p.bans.slice()
    }
    if(c?.kind==='play'&&plan.lane&&c.id!=='grave'&&age>=0){
      const view=e.perception(g,'z')
      const weak=view.carts.map((v,y)=>({y,s:(v===1?1:0)+view.units.reduce((n,p)=>n+ +(p.side==='p'&&p.y===y&&!e.CARDS[p.key]?.producer&&p.hp>0),0)}))
      weak.sort((a,b)=>a.s-b.s||Math.abs(b.y-2)-Math.abs(a.y-2))
      const edge=plan.edge?0:4
      const y=plan.lane==='file'?weak[0].y:stats.last===edge?4-edge:edge
      for(const id of [...core,c.id]){
        if(priceError(view,'z',id))continue
        const x=e.front(view,'z',y,id)
        if(spotError(view,'z',id,x,y))continue
        Object.assign(c,{id,x,y});stats.last=y;break
      }
    }
    if(c?.kind==='play'){
      stats.used[c.id]=(stats.used[c.id]||0)+1
      stats.first[c.id]??=age
    }
    return c
  }
  return {...result,side:'z',move:play,stats}
}
const folder=path.join(safe(c.tag),'trials'),dest=i=>path.join(folder,i+'.json')
function run({i,idx}){
  const mode=outfits[idx],seed=sampleId(i),g=e.createMatch('practice/'+seed,{privateSeed:'private/'+seed})
  const user=e.player('z',3,'proxy/'+seed)
  const tarot=e.think(g,user).id
  const plan={side:'p',tarot,ban:mode.ban,pick:[...mode.order.map(n=>core[n]),...mode.extra],lane:mode.lane,edge:!!(i&4)}
  const y=a.play({e,create:pilot},plan,i,0,c.verify)
  record(dest(i),{i,idx,y})
  return mode.name+' '+i+' '+(y.won?'P':y.unfinished?'?':'Z')
}
if(!isMainThread)serve(run)
else{
 assert(Number.isSafeInteger(c.length)&&c.length>=4&&Number.isSafeInteger(c.first))
 fs.mkdirSync(folder,{recursive:true})
 const read=x=>JSON.parse(fs.readFileSync(x))
 const file=path.join(safe(c.tag),'manifest.json')
 const jobs=Array.from({length:c.length},(_,k)=>({i:c.first+k,idx:k%outfits.length}))
 const meta={jobs,rules:a.e.RULE_VERSION,ai:a.e.AI_VERSION,opponent:e.AI_VERSION,verify:c.verify,core,outfits}
 if(fs.existsSync(file))assert.deepEqual(read(file),meta)
 else record(file,meta)
 await dispatch(new URL(import.meta.url),jobs.filter(t=>!fs.existsSync(dest(t.i))),c.threads,c,8)
 const data=jobs.map(t=>read(dest(t.i)))
 const stat=arr=>[arr.length,arr.filter(r=>r.y.won).length,arr.filter(r=>r.y.unfinished).length,arr.filter(r=>core.every(k=>r.y.stats.used[k])).length]
 const report={all:stat(data)}
 for(const [idx,o] of outfits.entries())report[o.name]=stat(data.filter(t=>t.idx===idx))
 record(path.join(safe(c.tag),'report.json'),report)
 console.log('games, plant wins, unfinished, all three deployed')
 console.log(report)
}
