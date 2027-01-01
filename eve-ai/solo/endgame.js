// Battle plans change as a protected opening gives way to a siege.
// At the final picks compare net coverage after setup, not the price tag.
// Numerical inputs come from the real firing tests, health, lane widths,
// publicly selected threats and the shared deployment discount.
import {CARDS as C,BASE,START_FUNDS as cash,GOAL} from '../shared/cards.js'
import {heavySaving} from '../shared/pace.js'
import {scout} from './scouting.js'
import {output} from './output.js'
import {composition} from './composition.js'

const sat=x=>Math.max(0,Math.min(1,x))
const quick=output.pea.focus
const unit=C[BASE.p].cost
function values(v,x,spread,rush){
 const k=v.id,d=C[k]
 if(d.economy||d.producer||d.requires&&!x.hand.includes(d.requires)||
    d.mushroom&&!x.hand.includes('coffee'))return null
 const saved=heavySaving(d,180)
 const price=Math.max(unit,v.setup-saved)
 const turns=Math.max(1,Math.ceil(price/unit))
 const economy=sat((x.ceiling-cash)/(price+unit))
 const load=sat(1-(turns-1)/12)
 // Price a fixed deployment window. Front-loaded damage alone overstates
 // weapons that miss the first tank or repeatedly overkill small units.
 const damping=(.4+.6*economy)*(.6+.4*load)
 if(x.plant){
   const f=output[k]
   if(!f||!v.line||d.quick)return null
   const exposure=sat(1-(f.delay||0)/(C[BASE.p].cd*GOAL))
   const single=Math.min(f.covered,quick*4)
   const siege=Math.min(f.uncovered,quick*4)
   const hold=single*(1-rush*.56)+Math.min(f.pack,quick*5)*rush*.56
   const battery=hold*(1-spread)+Math.min(f.files,quick*5)*spread
   return [siege*exposure,battery*(1+.3*f.control),Math.min(f.pack,quick*5)*.72,
      Math.min(f.files,quick*5)*.85].map(y=>y*damping/quick)
 }
 if(!v.mobile&&!d.boss)return null
 const bodies=Math.log2(1+Math.max(0,v.hp)/C.basic.hp)
 const shelter=(v.shield||0)+v.capacity
 const entry=v.impact+v.siege+(v.breach?.6:0)
 return [bodies,shelter+entry,Math.sqrt(v.wave||0)+entry,entry*sat(20/Math.max(1,v.crossing))].map(y=>y*damping)
}
export function endgame(g,s,moves){
 if(g.draftAction!=='pick'||moves.length<2)return
 const x=composition(g,s,true)
 if(x.space>2||x.style==='rush'||!x.us.start||x.us.reach<2)return
 const rush=sat((x.them.tempo+x.them.mobile/2)/3)
 const spread=sat((x.them.flank||0)/3+x.them.tempo*.15)
 const score=id=>values(scout[id],x,spread,rush)
 const best=[0,0,0,0]
 for(const id of x.hand){
   const v=score(id)
   if(v)for(let i=0;i<v.length;i++)best[i]=Math.max(best[i],v[i])
 }
 const high=moves[0].score
 const tempo=21
 for(const m of moves){
    const v=score(m.id)
    if(!v)continue
    const gains=v.map((value,i)=>Math.max(0,value-best[i]))
    const gain=sat(.60*Math.max(...gains)+.10*gains.reduce((a,b)=>a+b))
    if(!gain)continue
    const safety=x.us.answers||x.us.wall||x.us.reach>=3?1:.68
    const novelty=gain*safety
    m.score+=novelty*(Math.max(0,high-m.score)*.98+tempo*2.9)
    m.coverage=(m.coverage||0)+novelty*.8
 }
 moves.sort((a,b)=>b.score-a.score)
}
