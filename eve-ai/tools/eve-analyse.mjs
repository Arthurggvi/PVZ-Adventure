// Rebuild a synthetic game, stop on the requested public frame and evaluate
// only the last command already visible from each seat. Never read a player tape.
import assert from 'node:assert/strict'
import {engine,begin,roll} from './eve-lab.mjs'
import {position} from '../evaluation/position.js'
import {rating} from '../evaluation/calibration.js'
import {scoreField,investigate} from '../evaluation/search.js'
import {recordAction} from '../evaluation/action.js'
import {visiblePosition} from '../evaluation/observe.js'
import {review} from '../evaluation/review.js'
const [seed=22700000,seconds=240,flip=0]=process.argv.slice(2).filter(k=>k!=='--lines').map(Number)
assert(Number.isSafeInteger(seed)&&seed>0&&seed<1e9&&Number.isFinite(seconds)&&seconds>=0&&seconds<=1400&&[0,1].includes(flip),'输入开局编号、秒数和镜像标志 0 或 1')
const e=await engine(null),d=roll(e,seed,flip,{brief:true})
assert.equal(e.RULE_VERSION,position.meta.rules)
const g=begin(e,seed,flip),H=e.TICK_RATE,watch={p:[],z:[]},value=scoreField(position)
let j=0
while(g.phase!=='over'&&g.tick<29500){
  while(d.moves[j]?.[1]===g.tick){
    const [s,...op]=d.moves[j++],cmd=e.unpack(op)
    const commit=recordAction(g,s,cmd,sample=>watch[s].push(sample))
    assert.equal(e.act(g,s,cmd),'')
    commit?.()
  }
  if(g.phase==='battle'&&g.tick-g.start>=Math.round(seconds*H))break
  e.advance(g)
}
assert(['over','battle'].includes(g.phase))
const t=g.tick-g.start,labels={normal:'普通',inaccurate:'不准确',good:'好手',brilliant:'妙手',mistake:'错误',miss:'失误',blunder:'臭棋'}
const pct=v=>Math.round(1000*v)/10
const chance=g.phase==='battle'?rating(position.calibration,investigate(visiblePosition(g),value)):
    {p:g.winner==='p'?100:0,z:g.winner==='z'?100:0}
console.log('开局',seed,'镜像',flip,'战斗',t/H,'秒',g.phase==='over'?'已结束':'估计胜率','植物',chance.p+'%','僵尸',chance.z+'%')
for(const s of ['p','z']){
  const a=watch[s].findLast(x=>x.reveal<=t)
  if(!a)continue
  const r=review(a.g,s,a.cmd,value,position.calibration,true)
  const k=a.cmd,cell=Number.isFinite(k.x)&&Number.isFinite(k.y)?String.fromCharCode(65+k.x)+(e.ROWS-k.y):''
  console.log(s==='p'?'植物':'僵尸',a.at/H+' 秒',e.CARDS[k.id]?.name||k.kind,cell,labels[r?.grade]||'无法判断')
  if(r)console.log('  对照',r.lines,'种走法',r.probes,'条分支',r.horizon/H,'秒 · 相对等待收益',pct(r.gain),'点 · 保守损失',pct(r.loss),'点')
  if(r?.consensus)console.log('  极值复核',r.consensus.votes+'/'+r.consensus.total,r.consensus.confirmed?'通过':'保留常规提示')
  if(process.argv.includes('--lines'))for(const [i,line] of (r?.comparison||[]).entries()){
    const m=line.move,id=m?.id,cell=Number.isFinite(m?.x)&&Number.isFinite(m.y)?String.fromCharCode(65+m.x)+(e.ROWS-m.y):''
    const label=i===0?'实战':i===1?'等待':'候选'
    console.log('    '+label,m?e.CARDS[id]?.name||m.kind:'',cell,pct(line.mean)+'%',line.samples.map(v=>pct(v)+'%').join(' / '))
  }
}
