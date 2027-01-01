// A quote is an ordered set of distinct plays. Times are absolute game
// ticks until the public boundary, seconds in the returned due field.
// No knowledge of a future drop, draw or enemy action is assumed.
import {CARDS as C,TICK_RATE as HZ} from '../shared/cards.js'
import {price,front,SUN_DISCOUNT} from '../shared/tarot.js'
import {promotedAwake} from '../shared/promotions.js'
import {COFFEE_TICKS} from '../shared/plant-placement.js'

export function playWindow(g,s,seconds){
  const team=g[s],start=g.tick,end=start+Math.max(0,Math.floor(seconds*HZ+1e-8))
  const delay=g.spar?.bot===s?g.spar.delay||0:0
  const first=Math.max(start,team.nextPlay||0),sun=team.tarot==='sun'?SUN_DISCOUNT:0
  const cash=Object.create(null),earliest=Object.create(null),ready=[]
  for(const id of team.deck){
    const d=C[id],at=Math.max(first,team.cd[id]||0)
    if(at>end||g.sudden&&(d.producer||d.economy))continue
    ready.push(id);earliest[id]=at;cash[id]=price(g,s,id)
  }
  const stock=Object.create(null),paths=Object.create(null)
  function hosts(k){
    return stock[k]??=g.units.filter(u=>u.side===s&&u.key===k&&u.hp>0&&!u.echo&&
      !(u.iceShell>0)&&u.x<front(g,s,u.y,k))
  }
  function quote(ids,wait=0,at=start,host=null){
    let fee=0,steps=[],tick=at
    for(let i=0;i<ids.length;i++){
      const id=ids[i]
      if(cash[id]==null||ids.indexOf(id)!==i)return null
      tick=Math.max(earliest[id],tick+(i?delay:0))
      if(tick>end)return null
      fee+=Math.max(0,cash[id]-sun*i)
      steps.push({id,tick,fee})
    }
    return {steps,fee,host,due:(tick+wait-start)/HZ,finish:tick+wait}
  }
  const awake=id=>!C[id].mushroom||promotedAwake(id,team.levels?.[id]||0)
  // An upgrade inherits the *actual* sleep state of its host. It can
  // precede the bean, or follow the host waking, never both at once.
  function options(id){
    if(paths[id])return paths[id]
    const d=C[id],out=paths[id]=[]
    if(!d||d.side!==s)return out
    const add=q=>{if(q)out.push(q)}
    if(d.mushroom){
      for(const u of hosts(id))if(u.asleep){
        const at=Math.max(start,u.travel||0)
        if(u.waking>start)add(quote([],0,Math.max(at,u.waking),u))
        else add(quote(['coffee'],COFFEE_TICKS,at,u))
      }
    }
    if(cash[id]==null)return out
    const place=(ids,wake,host=null,at=start)=>{
      if(!wake){add(quote(ids,0,at,host));return}
      add(quote([...ids,'coffee'],COFFEE_TICKS,at,host))
      if(!d.requires||cash.coffee==null)return
      // Waking a host early can hide a long remaining upgrade cooldown.
      const early=quote([...ids.slice(0,-1),'coffee',id],0,at,host)
      if(!early)return
      const last=early.steps.at(-1),bean=early.steps.at(-2)
      last.gap=Math.max(delay,COFFEE_TICKS)
      last.tick=Math.max(last.tick,bean.tick+last.gap)
      if(last.tick<=end)add({...early,finish:last.tick,due:(last.tick-start)/HZ})
    }
    if(!d.requires)place([id],!awake(id))
    else{
      for(const u of hosts(d.requires)){
        const at=Math.max(start,u.travel||0,u.waking||0)
        place([id],d.mushroom&&u.asleep&&!(u.waking>start),u,at)
      }
      place([d.requires,id],d.mushroom&&!awake(d.requires))
    }
    return out
  }
  function pair(a,k){
    if(cash[a]==null||cash[k]==null||a===k||earliest[a]+delay>end)return Infinity
    const needs=C[a].requires
    if(needs&&!hosts(needs).some(u=>!(u.travel>end||u.waking>end)))return Infinity
    const req=C[k].requires
    if(req&&a!==req&&!hosts(req).some(u=>!(u.travel>end||u.waking>end)))return Infinity
    return cash[a]+Math.max(0,cash[k]-sun)
  }
  return {ready,cash,earliest,quote,options,pair,delay,end}
}
