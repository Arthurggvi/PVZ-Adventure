// Touch's Sun Bean stores possible sunlight on the eater. It never starts a
// production timer. The remainder belongs to the zombie, including on a second gulp.
import {CARDS} from './cards.js'
import {deathHP} from './promotions.js'
import {drop} from './drops.js'

export function swallowBean(v){
  v.beanLeft=(v.beanLeft||0)+200
}
export function beanCapacity(v,kind){
  const armor=v.armor||0,shield=CARDS[v.key].screen
  // Piercing damage hitting a screen and a body in one pass only counts once.
  const skip=kind==='bypass'||shield&&(kind==='under'||kind==='pierce')
  return Math.max(0,v.hp-armor-deathHP(v))+(skip?0:armor)
}
function pay(g,v,n){
  const points=(v.beanCarry||0)+Math.trunc(n)
  let value=Math.min(v.beanLeft,Math.floor(points/20)*5)
  v.beanLeft-=value
  v.beanCarry=v.beanLeft?points-value*4:0
  for(const coin of [50,25,15,5])while(value>=coin){
    drop(g,'p',coin,v.x,v.y,v.uid)
    value-=coin
  }
}
export function beanHit(g,v,n,kind){
  if(!v.beanLeft||n<=0||kind==='mower'||v.bomb)return
  pay(g,v,Math.min(n,beanCapacity(v,kind)))
}
// A swallow/instant removal or a mind-control transfer can bypass ordinary
// damage. Settle once, before the eater disappears. A lost head has no credit.
export function settleBean(g,v){
  if(!v.beanLeft)return
  pay(g,v,beanCapacity(v))
  delete v.beanLeft
  delete v.beanCarry
}
