import {PICKS,CARDS as C,ROWS,COLS,slots} from '../shared/cards.js'
import {priceError} from '../shared/battle.js'
import {spotError} from './placement.js'
import {pickError} from '../shared/draft.js'
import {perception} from './perception.js'
import {options} from './options.js'
import {inspect} from './board.js'

// Practice commands select one card. Only the normal match arbiter can pay,
// place, alter the deck, start a cooldown or commit an individual BP choice.
export function orderError(g,s,id){
  if(id==='')return ''
  if(typeof id!=='string'||!Object.hasOwn(C,id))return '没有这张牌'
  if(g.phase==='draft'){
    if(!PICKS[s].includes(id)||g[s].deck.length>=slots(g,s))return '没有可用选位'
    if(g.draftAction==='world'&&g[s].tarot!=='world')return pickError({...g,draftAction:'pick'},s,id)
    return pickError(g,s,id)
  }
  if(!['ready','battle'].includes(g.phase))return '请等选牌'
  if(!g[s].deck.includes(id))return '不在手牌中'
  if(g.sudden&&(C[id].economy||C[id].producer))return '决胜时不能新增生产单位'
  return ''
}
function legalSpot(g,s,id,o){
  const d=C[id]
  let best=null,value=-Infinity
  for(let y=0;y<ROWS;y++)for(let x=0;x<COLS;x++){
    if(spotError(g,s,id,x,y))continue
    const r=o.rows[y],v=r.cells[x]
    const score=s==='z'?
      d.enemy?(v?C[v.key].cost:0):d.economy?x*9-r.fire-r.graves.length*12:
        (r.open?22:0)-r.fire-x*2+r.mass/130:
      d.economy||d.producer?-x-r.danger*3:
        (d.wall||d.quick||id==='snap'?x:-x)+r.danger*8-r.fire*.23
    if(!best||score>value){best={kind:'play',id,x,y};value=score}
  }
  return best
}
export function directed(g,b,id){
  const s=b.side,view=perception(g,s),o=inspect(view)
  let key=id
  if(C[id].requires&&!legalSpot(view,s,id,o)){
    const base=C[id].requires
    if(view[s].deck.includes(base))key=base
  }
  if(priceError(view,s,key))return null
  const candidates=options(view,s,o,b,true)
  const best=candidates.find(a=>a.cmd.kind==='play'&&a.cmd.id===key)
  return best?.cmd??legalSpot(view,s,key,o)
}
