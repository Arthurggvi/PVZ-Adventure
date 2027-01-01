// A damaged target can become lethal before a fresh grave recharges,
// even if no gun is aiming down that lane yet. Compare the public attacker's
// cheapest legal build paths on each file over this one deployment window.
import {CARDS as C,GOAL,BASE,TICK_RATE as HZ} from '../shared/cards.js'
import {cooldown,priceError} from '../shared/battle.js'
import {front} from '../shared/tarot.js'
import {spotError} from './placement.js'
import {playWindow} from './window.js'
import {funds} from './finance.js'
import {timeToBreak} from './output.js'
import {clamp} from './random.js'

const block=BASE.z
function fits(g,r,k,path){
  if(path.host)return path.host.y===r.y
  const start=path.steps[0]?.id||k
  const last=front(g,'p',r.y,start)
  for(let x=0;x<last;x++)if(x<r.first-.5&&!spotError(g,'p',start,x,r.y))return true
  return false
}
export function lastTarget(g,o,list){
  if(g.p.stat.broken!==GOAL-1||g.sudden||priceError(g,'z',block))return
  const options=list.filter(v=>v.cmd.id===block&&o.rows[v.cmd.y]?.flag)
  if(!options.length)return
  const horizon=cooldown(g,block)/HZ
  const w=playWindow(g,'p',horizon),weapons=[]
  let income
  for(const k of g.p.deck){
    if(!C[k].line)continue
    for(const path of w.options(k)){
      if(path.due>=horizon)continue
      let delay=path.due
      if(path.fee>g.p.money){
        income??=funds(g,'p',horizon).mean-g.p.money
        if(income<=0||income<path.fee-g.p.money)continue
        delay=Math.max(delay,horizon*(path.fee-g.p.money)/income)
      }
      weapons.push({k,path,delay,level:g.p.levels[k]||0})
    }
  }
  for(const move of options){
    const r=o.rows[move.cmd.y]
    if(r.fire>0&&r.finish<horizon)continue
    let saved=0
    for(const {k,path,level,delay} of weapons){
      const rest=r.flag+r.load-r.fire*delay
      if(rest<=0)continue
      const lethal=delay+timeToBreak(k,rest,!!r.solid,level)
      if(lethal>=horizon||!fits(g,r,k,path))continue
      const blocked=delay+timeToBreak(k,rest+C[block].hp,true,level)
      const share=clamp((Math.min(blocked,horizon)-lethal)/horizon,0,1)
      saved=Math.max(saved,share)
    }
    // A free action can still have a full cycle of opportunity cost.
    move.score+=C[block].cost*saved*3
  }
}
