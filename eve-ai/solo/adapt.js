// Contextual categorical policy. A human victory contributes at most one vote
// per context/action, so a long match cannot flood a small evidence pool.
import {CARDS as C,others,TARGET_HP} from '../shared/cards.js'
import {scout} from './scouting.js'
import {clamp} from './random.js'

const category=id=>{
  if(!C[id])return id
  const c=C[id]
  if(c.producer||c.economy)return 'farm'
  if(c.wall)return 'wall'
  if(c.quick||c.enemy)return 'answer'
  if(scout[id]?.tempo>.38||c.speed>=.36)return 'tempo'
  return c.cost>=125?'big':'core'
}
function phase(g,s){
  if(g.phase==='draft')return g.draftAction==='ban'?'b'+g[others(s)].bans.length:'p'+(g[s].deck.length-1)
  return g.p.stat.broken>1?'race':g.carts.some(n=>n===0)?'breach':g.tick-g.start<700?'first':'build'
}
const code=cmd=>cmd.kind==='skill'?'s'+cmd.sign:cmd.id
const followWindow=100 // five seconds at the shared logic rate
const gap=(g,h)=>h?.lastId&&g.tick>=h.when&&g.tick-h.when<=followWindow
const file=cmd=>cmd.y??cmd.cores?.[0]?.y
function relative(h,y){
  return y==null||h?.y==null?'':y===h.y?'same':Math.abs(y-h.y)===1?'near':'far'
}
function location(g,cmd){
  if(cmd.y==null)return ''
  if(!g.carts[cmd.y])return 'hole'
  if(!g.targets[cmd.y])return 'gone'
  if(g.targets[cmd.y]<TARGET_HP)return 'hit'
  return cmd.y===2?'middle':cmd.y%2?'inside':'wing'
}
export function observe(g,side,cmd,h){
  if(!h||!['draft','battle'].includes(g.phase)||g.draftAction==='world'||cmd.follow)return
  const id=code(cmd)
  if(!id)return
  const bag=h.tally??={},stage=phase(g,side),loc=location(g,cmd)
  const write=(name,key)=>{const bucket=bag[side+'.'+name]??={};bucket[key]=(bucket[key]||0)+1}
  write(stage,id)
  write(stage+'.'+g[side].tarot,id)
  if(g.phase==='battle'){
    const t=category(id)
    write('type',t)
    if(h.last)write('after.'+h.last,t)
    if(loc)write('lane.'+t,loc)
    const y=file(cmd)
    if(gap(g,h)){
      // Distinguish orders such as launcher -> knight and trick -> runner.
      // Only coarse relative lanes and short combinations leave the session.
      const lane=relative(h,y)
      write('pair.'+h.lastId,id)
      if(lane)write('route.'+h.last,t+'-'+lane)
      write('tempo.'+h.last,g.tick-h.when<25?'snap':'delay')
    }
    h.last=t;h.lastId=id;h.y=y;h.when=g.tick
  }
}
export function distill(h){
  return Object.fromEntries(Object.entries(h.tally||{}).map(([key,c])=>[key,Object.keys(c).sort()]))
}
export function merge(votes){
  const counters={}
  for(const vote of votes)for(const [bucket,ids] of Object.entries(vote)){
    const c=counters[bucket]??={}
    for(const id of ids)c[id]=(c[id]||0)+1
    c.n=(c.n||0)+1
  }
  const table={}
  for(const [bucket,c] of Object.entries(counters)){
    if(c.n<3)continue
    const row={}
    for(const [k,v] of Object.entries(c))if(k!=='n'&&v>=2){
      // Empirical Bayes shrinkage: eight neutral pseudo-games.
      row[k]=Math.round(100*v/(8+c.n))
    }
    if(Object.keys(row).length)table[bucket]=row
  }
  return table
}
import {RULE_VERSION} from '../shared/version.js'
import {historyPrior} from './rival-prior.js'

// D1 observations are replay-versioned. Prior-only sessions also use the
// same table on both engines when offline or during cold start.
export function rivalBook(book){
  if(historyPrior.rules!==RULE_VERSION)return book
  if(!book?.table||!Object.keys(book.table).length)return {rev:book?.rev||0,table:historyPrior.table}
  const table={...historyPrior.table}
  for(const [key,row] of Object.entries(book.table))table[key]={...table[key],...row}
  return {...book,table}
}
export function tendency(g,s,cmd,b){
  const table=b.book?.table,h=b.habit,id=code(cmd)
  if(!id)return 0
  const stage=phase(g,s)
  const prior=(k,v)=>table?.[s+'.'+k]?.[v]||0
  const session=(k,v)=>h?.tally?.[s+'.'+k]?.[v]||0
  const shared=prior(stage,id)*.17+prior(stage+'.'+g[s].tarot,id)*.15
  if(g.phase==='draft')return shared
  const t=category(id),loc=location(g,cmd)
  const transition='after.'+h?.last,lane='lane.'+t
  let bias=prior('type',t)*.06+prior(transition,t)*.09+prior(lane,loc)*.09
  bias+=Math.min(12,session('type',t)*1.9)+Math.min(16,session(transition,t)*4.5)+Math.min(14,session(lane,loc)*4)
  if(gap(g,h)){
    const pair='pair.'+h.lastId,route='route.'+h.last
    const row=relative(h,file(cmd))
    const load=(k,key)=>Math.min(12,session(k,key)*6)+prior(k,key)*.16
    const pace=g.tick-h.when<25?'snap':'delay'
    bias+=load(pair,id)+(row?load(route,t+'-'+row)*.58:0)+load('tempo.'+h.last,pace)*.13
  }
  return clamp(shared+bias,0,48)
}
