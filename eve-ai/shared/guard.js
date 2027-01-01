// 旗靶后备沿受击路线从右向左反击。每一格都按生效当帧的
// 位置结算，留出换位或护盾的反应时间。已经受击的单位不会再中一次。
import {CARDS,COLS,TARGET_HP} from './cards.js'
import {COUNTER_WIND,COUNTER_STEP,COUNTER_HIT,GUARD_WAVE,spendGuard} from './pace.js'
import {emit,wound} from './field.js'

export function rally(g,y){
 if(!spendGuard(g,'z'))return false
 g.targets[y]=TARGET_HP
 const wave={y,t:g.tick,hit:[]}
 ;(g.replies??=[]).push(wave)
 emit(g,'relief',COLS,y,{side:'z'})
 return true
}
export function counterfire(g){
 const list=g.replies
 if(!list)return
 for(let i=list.length-1;i>=0;i--){
   const a=list[i],dt=g.tick-a.t
   if(dt>=GUARD_WAVE){list.splice(i,1);continue}
   if(dt<COUNTER_WIND||(dt-COUNTER_WIND)%COUNTER_STEP)continue
   const x=COLS-1-(dt-COUNTER_WIND)/COUNTER_STEP
   for(let j=0,n=g.units.length;j<n;j++){
     const u=g.units[j]
     if(u.hp<=0||u.side!=='p'||u.y!==a.y||Math.round(u.x)!==x||
       u.born>g.tick||u.travel>g.tick||u.underground||CARDS[u.key].economy||CARDS[u.key].producer||a.hit.includes(u.uid))continue
     a.hit.push(u.uid)
     wound(g,u,COUNTER_HIT,'z','guard')
   }
 }
 if(!list.length)delete g.replies
}
