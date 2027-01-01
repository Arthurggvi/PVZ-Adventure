import {CARDS as C, PICKS,TARGET_HP,SUDDEN,TICK_RATE} from '../shared/cards.js'
import {starsFor} from '../shared/chess.js'
import {price,TAROTS} from '../shared/tarot.js'
import {life,pace,fire} from './board.js'
import {portfolio} from './harvest.js'
import {funds} from './finance.js'
import {clamp,sum} from './random.js'
export const features=[...PICKS.p,...PICKS.z,...TAROTS.map(k=>'p:'+k),...TAROTS.map(k=>'z:'+k)]
const index=Object.fromEntries(features.map((k,i)=>[k,i]))
export function lineup(p,z){
  const x=[]
  for(const v of [p,z])for(const k of v.deck)if(index[k]!=null)x.push(index[k])
  x.push(index['p:'+p.tarot],index['z:'+z.tarot])
  return x
}
export function stock(g,u){
  const d=C[u.key],cost=d.cost+(d.requires?C[d.requires].cost:0)
  const hp=life(g,u)
  const ratio=clamp(hp/Math.max(1,d.hp),0,1.2)
  let value=(cost*.66+22)*(.4+.6*ratio)
  if(u.side==='z'){
    if(u.key==='grave')value=42+hp*.055
    else value+=Math.min(115,hp*.034)
    if(u.retreat||u.reverse)value*=.22
  }else{
    if(u.asleep&&!u.waking)value*=.3
    if(d.line)value+=14
    if(u.shell)value+=60
  }
  if(u.echo)value*=.32
  return value
}
// All economic inputs are reconstructed from the public board. Estimate
// the current collection and at least one subsequent production cycle.
// Schema 1 stores the reference yield before discretionary control.
// Preserve the same columns for archived and new training records.
export const revenue=(g,o)=>({p:portfolio(g,'p',o,52,false),z:portfolio(g,'z',o,52,false)})
export function fields(g,o,payouts=revenue(g,o)){
  const x=[],f=v=>x.push(Math.min(2,Math.max(-2,v)))
  const goal=o.rows.filter(a=>a.flag),clear=goal.filter(a=>a.fire&&a.load<240)
  const {rows}=o
  f(o.age/(SUDDEN/TICK_RATE/2));f(g.p.stat.broken*.5);f(o.holes*.5);f(sum(rows,r=>200*(1-r.flag/TARGET_HP))/500)
  f((60-Math.min(o.threat,60))/40);f((50-Math.min(o.finish,50))/35)
  f(o.threat<8?1:0);f(o.finish<9?1:0);f(g.p.stat.broken>=2?1:0)
  f(clear.length/2);f(sum(goal,r=>r.fire)/80);f(sum(rows,r=>r.fire)/120)
  f(sum(rows,r=>r.shield)/15000);f(sum(rows,r=>r.mass)/3600);f(sum(rows,r=>r.solid)/3600)
  f(o.pressure/2);f(o.danger/3);f(sum(rows,r=>r.danger)/5);f(sum(rows,r=>r.pressure)/4)
  f(rows.filter(r=>r.open&&r.mobs.length).length*.5);f(sum(rows,r=>Math.max(0,6-r.first))*.084)
  f(rows.filter(r=>r.flag&&r.fire>0).length/3);f(rows.filter(r=>r.flag&&r.finish<17).length/2)
  f(sum(rows,r=>r.open?r.fire:0)/32);f(sum(rows,r=>r.open?r.mass:0)/1400)
  f(sum(rows,r=>r.open?r.shield:0)/6000)
  f(o.farms/6);f(o.graves/6);f((o.farms-o.graves)/4)
  f(o.plants.length/11);f(o.horde.length/13)
  const material=sum(o.plants,u=>stock(g,u))-sum(o.horde,u=>stock(g,u))
  f(material/550)
  f(sum(o.horde,u=>pace(g,u))/3);f(sum(o.plants,u=>fire(g,u))/85)
  for(const s of ['p','z']){
    const a=g[s],t=starsFor(g,s)
    f(Math.min(a.money,300)/140);f(a.money/500);f(a.stat.spent/2000)
    f(a.deck.filter(k=>a.cd[k]<=g.tick&&price(g,s,k)<=a.money).length/5)
    f(sum(a.deck,k=>clamp(C[k].cost-price(g,s,k),0,160))/350)
    f(sum(a.deck,k=>a.levels[k]||0)/5)
    f(a.ability<=g.tick&&t.face.length?1:0)
    f(a.cast?1:0)
  }
  f((g.p.money-g.z.money)/300)
  f((g.p.stat.earned-g.z.stat.earned)/500)
  f((g.p.stat.steps-g.z.stat.steps)/4)
  f((g.p.stat.plays-g.z.stat.plays)/12)
  for(const s of ['p','z']){
    const a=g[s],e=payouts[s],cash=funds(g,s,9,e.value,false)
    f(e.gross/300);f(e.incoming/150)
    f((cash.guaranteed-a.money)/75);f((cash.mean-a.money)/100)
    // Expected losses to the approaching attack, plus how much of the
    // next hand is genuinely affordable inside that same response window.
    f(sum([...e.value.values()],v=>v.alive<15?1:0)/3)
    const available=a.deck.filter(k=>a.cd[k]<=g.tick+180&&!C[k].economy&&!C[k].producer)
    const prices=available.map(k=>price(g,s,k))
    f(prices.filter(cost=>cost<=cash.mean).length/5)
    f(prices.filter(cost=>cost>cash.guaranteed&&cost<=cash.mean).length/3)
  }
  f((payouts.p.gross-payouts.z.gross)/160)
  f((payouts.p.incoming-payouts.z.incoming)/75)
  return x
}
