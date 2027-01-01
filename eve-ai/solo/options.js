import {CARDS as C} from '../shared/cards.js'
import {incomeRate} from '../shared/drops.js'
import {price} from '../shared/tarot.js'
import {supplySpeed,boost} from '../shared/overtime.js'
import {priceError} from '../shared/battle.js'
import {spotError} from './placement.js'
import {plants} from './plants.js'
import {zombies} from './zombies.js'
import {stylePlay} from './temperament.js'
import {stars} from './stars.js'

// Generate legal concrete actions and separately bid for short future purchases.
// Rating a hypothetical card does not spend its cost or bypass a cooldown.
export function options(g,s,o,b,quiet=false){
  const team=g[s],income=incomeRate(g,s)*((g.sudden?50*supplySpeed(g)/10.87:3.1)+(s==='p'?o.farms:o.graves)*.85*boost(g))
  const list=[],available={},seconds={},advanced=b.level>1
  let saving=0
  const jitter=quiet?0:b.level===1?51:b.level===2?19:3
  for(const k of team.deck){
    available[k]=!priceError(g,s,k)
    seconds[k]=Math.max(0,((team.nextPlay||0)-g.tick)/20,((team.cd[k]||0)-g.tick)/20,(price(g,s,k)-team.money)/income)
  }
  function bid(v,cmd){
    if(!Number.isFinite(v)||v<22)return
    const score=v+stylePlay(g,s,o,cmd)+(jitter?(b.roll()-.5)*jitter:0)
    list.push({score,cmd})
  }
  const check=(id,x,y)=>x>=0&&x<=8&&!spotError(g,s,id,x,y)
  function card(value,id,xs,y,extra){
    if(value<30||!xs.length)return
    if(!available[id]&&(!advanced||seconds[id]>9))return
    let x
    for(const a of xs)if(check(id,a,y)){x=a;break}
    if(x==null)return
    if(!available[id]){
      if(!g.sudden||!C[id].producer&&!C[id].economy)saving=Math.max(saving,value-13-seconds[id]*3.8)
      return
    }
    if(b.level===1&&xs.length>1&&b.roll()<.38){
      const n=xs[Math.floor(b.roll()*xs.length)]
      if(check(id,n,y))x=n
    }
    const discount=C[id].cost-price(g,s,id)
    if(discount>0)value+=Math.min(16,discount*.22)
    bid(value,{kind:'play',id,x,y,...extra})
  }
  if(s==='p')plants(g,o,b,card)
  else zombies(g,o,b,card)
  stars(g,s,o,b,bid)
  const limit=g.sudden?31:team.money>310?32:team.money>200?40:49
  for(const a of list)if(a.cmd.kind==='play'&&price(g,s,a.cmd.id)>0){
    const cost=price(g,s,a.cmd.id)
    if(b.level===2&&saving>a.score&&team.money-cost<80&&a.score<135)
      a.score-=Math.min(44,(saving-a.score)*.84)
    if(advanced&&team.money<120&&cost>70&&a.score<70)a.score-=8
  }
  list.sort((a,b)=>b.score-a.score)
  while(list.length&&list[list.length-1].score<limit)list.pop()
  return list
}

export function select(list,n){
  const out=[],seen=new Set()
  for(const a of list){
    const c=a.cmd
    const k=c.kind==='skill'?'s'+(c.follow||c.sign):c.id||c.kind
    if(seen.has(k))continue
    seen.add(k);out.push(a)
    if(out.length===n)break
  }
  for(const a of list)if(out.length<n&&!out.includes(a))out.push(a)
  return out
}
