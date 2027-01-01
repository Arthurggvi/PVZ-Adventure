// Value a closed purchase sequence, including what it crowds out. The
// same role calculation is used on every pick. No saved list of openings.
import {CARDS as C,BASE,START_FUNDS} from '../shared/cards.js'
import {payouts} from './payout.js'
import {scout} from './scouting.js'
import {profile} from './output.js'
import {clamp} from './random.js'
import {reach} from './afford.js'
import {SUN_DISCOUNT} from '../shared/tarot.js'

const sat=v=>clamp(v,0,1),base=C[BASE.p]
const packagePower=(v,packed,fast)=>{
 const f=profile(v.id)
 if(!v.line||!f?.focus)return 0
 const reference=profile('pea').focus
 const fire=Math.max(0,f.focus*(1-packed)+f.pack*packed)
 const effect=fire*(1+.5*f.control)
 const active=sat(1-f.delay/(base.cd*(2-fast)))
 return sat(.55*Math.log1p(effect/reference))*active
}
// One pass over a draft menu. Exposure to the enemy's counters and
// the number of remaining slots can change the answer at the next turn.
export function conversion(x,moves,temp){
 if(!x.plant||x.ban||x.style==='rush'||x.space>4||!x.us.start||x.speed<=0)return
 const {hand,team,foe,us,them,space}=x
 const excluded=k=>hand.includes(k)||team.bans.includes(k)
 const burst=hand.find(k=>C[k].quick&&C[k].producer)
 const funding=burst||moves.find(m=>C[m.id].quick&&C[m.id].producer)?.id
 if(!funding)return
 const rate=sat(them.tempo/(1+us.tempo)),packed=x.finish?.shape.crowd??sat(them.mobile/4)
 const activators=hand.filter(k=>!C[k].economy&&C[k].cost<=base.cost&&C[k].cd<=base.cd)
 const spend=team.tarot==='sun'?SUN_DISCOUNT*sat(activators.length/2)*(hand.length+space):0
 const safety=sat((us.answers+us.tempo)/(1+them.tempo+them.breach))
 const confidence=sat(x.ceiling/(C[funding].cost+START_FUNDS))*x.speed
 // Price the income source and its payload jointly. A covered field can
 // retain its payout; money that must go to the next defence is unavailable.
 const stream=payouts[funding]?.total
 if(!stream)return
 const carry=stream+spend-base.cost*rate*(1-safety)
 const hazard=foe.reduce((m,k)=>Math.max(m,scout[k].direct?scout[k].repeat:0),0)
 const access=confidence*(.52+.48*safety)*(1-.28*hazard)
 const already=hand.some(k=>C[k].line&&!C[k].requires&&C[k].cost>START_FUNDS)
 const funded=hand.some(k=>scout[k].setup>START_FUNDS&&C[k].line)
 let unlock=0
 for(const m of moves){
   const k=m.id,d=C[k],v=scout[k]
   if(!d.line||d.requires||d.cost<=START_FUNDS||excluded(k)||d.mushroom&&!hand.includes('coffee'))continue
   const reserve=sat(1-(d.cost-carry)/base.cost)
   if(!reserve)continue
   const exposed=foe.reduce((n,h)=>Math.max(n,-(v.edge[h]||0)),0)
   const power=packagePower(v,packed,rate)
   const lift=(1-reach(x.table,d,true))*reserve*power*(1-.5*exposed)
   const gain=v.upgrades.filter(z=>!excluded(z)&&C[z].cost<=base.cost)
     .reduce((a,z)=>Math.max(a,(profile(z)?.control||0)*sat((space-1)/2)),0)
   const score=access*lift*(1+.5*gain)
   unlock=Math.max(unlock,score)
   if(!burst||already)continue
   const flexibility=sat((us.core+us.answers)/3)
   const delta=score*flexibility
   m.score+=temp*(2+Math.log1p(Math.max(0,moves[0].score-m.score)/temp))*delta
   m.coverage=(m.coverage||0)+delta
 }
 if(burst||space<=1&&!funded)return
 const purchase=moves.find(m=>m.id===funding)
 if(!purchase)return
 const gain=sat((stream-C[funding].cost)/START_FUNDS)
 const usable=access*Math.max(0,1-C[funding].initial/(2*C[funding].cd))
 const benefit=usable*gain*(.5+Math.max(unlock,Number(funded)*.75))
 const alternate=team.tarot==='sun'?sat(1-spend/START_FUNDS):1
 purchase.score+=temp*3*benefit*alternate
 purchase.coverage=(purchase.coverage||0)+benefit*alternate
}
