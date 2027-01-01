// Inputs for the pairwise move ranker. Use price(), not the catalogue price,
// and the public approximation of pressure, not the next private event.
import {skillArea,skillPrice,bishopHits,knightRing,canBind,TALENTS,KING,PAWN,KNIGHT,ROOK,BISHOP,QUEEN} from '../shared/chess.js'
const norm=x=>Math.max(0,Math.min(1,x))
export const axes=[
 'wait','skill','weapon','block','burst','farm','cost','left','recharge','body','affordableReply',
 'threat','due','breach','fire','traffic','graves','crops','wing','split','earlyHold','finish','save',
 'clear','shield','blockNow','flash','threatWait','cashRisk','ranged','fast','skip','uncovered',
 'distant','alone','pierce','bodyguard','timeToKill','cart','first','support','charge','cover',
 'vulnerable','localRisk','enemyCash','freedom','waitSafe','king','pawn','knight','rook','bishop','queen',
 'lowLife','ready','wardCount','wardPressure','wardHealth','wardCritical','beforePayday'
]
export function describe(e,g,s,o,c){
 const p=s==='p',a=g[s],foe=g[e.others(s)],d=e.CARDS[c?.id]
 const ability=c?.kind==='skill',u=ability&&c.uid?g.units.find(v=>v.uid===c.uid):null
 const r=o.rows[c?.y??u?.y]
 const price=d?e.price(g,s,c.id):ability&&!c.follow?skillPrice(a):0
 const danger=norm(1-(p?o.threat:o.finish)/20),win=norm(1-(p?o.finish:o.threat)/20)
 const ready=d?norm((foe.money+25)/(d.cost+50)):0
 const early=norm(1-o.age/60)
 const attack=+(p?!!d?.line:!!d?.speed&&!d.enemy)
 const hold=+(!!d?.wall||!!d?.economy||!!d?.trap),burst=+(!!d?.quick||!!d?.enemy)
 const live=r?norm((p?r.mass:r.fire*8)/240):0
 const gap=r?norm(1-(p?r.eta:r.finish)/15):0
 const edge=r?Math.abs(2*r.y/(e.ROWS-1)-1):0
 const flank=r&&o.rows.some(x=>x.mobs.length&&Math.abs(x.y-r.y)>2)?1:0
 const direct=Number(!!d?.enemy||!!d?.leap||!!d?.air)
 const distant=r?norm((r.first-1)/6):0
 const alone=r?Number(r.mobs.length===0&&r.cart===1):0
 const fresh=+(r?.flag>0&&!r?.graves.length)
 const hurt=r?norm((e.TARGET_HP-r.flag)/e.TARGET_HP)*Number(r.flag>0):0
 const speed=norm((d?.speed||0)/.45)
 const pace=r&&d?.speed?Math.max(.1,c.x-Math.max(0,r.reach))/d.speed:0
 const pierce=pace?norm(1-r.fire*pace/Math.max(1,d.hp)):0
 const prep=norm((a.money-price)/e.START_FUNDS)
 const charges=Number(!!d?.requires)
 const skill=k=>Number(!!ability&&c.sign===k)
 let count=0,pressure=0,wounds=0,critical=0
 if(u&&skill(KING))for(const v of g.units){
   if(v.hp<=0||v.born>g.tick||v.side!==s||!skillArea(KING,u.x,u.y,v.x,v.y))continue
   const q=o.rows[v.y],exposed=norm(p?q.danger:q.fire/25)
   count++;pressure+=exposed
   wounds+=exposed*norm(1-v.hp/Math.max(1,e.CARDS[v.key].hp))
   critical+=norm(1-(p?q.eta:q.finish)/12)
 }
 // Keep the learned feature width. Area control values the opposing
 // units in the actual footprint, measured from this specific caster.
 if(u&&(skill(BISHOP)||skill(KNIGHT))){
   const at=g.tick+TALENTS[c.sign].wind
   for(const v of g.units){
     if(v.hp<=0||v.born>at||v.side===s||!canBind(g,v,at))continue
     if(!(c.sign===BISHOP?bishopHits(u.x,u.y,c.x,c.y,v.x,v.y):knightRing(c.x,c.y,v.x,v.y)))continue
     const q=o.rows[v.y],exposed=norm(p?q.danger:q.fire/25)
     count++;pressure+=exposed
     wounds+=exposed*norm(1-v.hp/Math.max(1,e.CARDS[v.key].hp))
     critical+=norm(1-(p?q.eta:q.finish)/12)
   }
 }
 const active=u?norm(1-u.hp/Math.max(1,e.CARDS[u.key].hp)):0
 return [Number(!c),Number(!!ability),attack,hold,burst,Number(!!d?.producer||!!d?.economy),
   norm(price/(e.START_FUNDS*2)),prep,norm((d?.cd||0)/60),norm((d?.hp||0)/1250),ready,
   live,gap,Number(!!r?.open),norm((r?.fire||0)/30),norm((r?.mobs.length||0)/3),
   norm((r?.graves.length||0)/2),norm((r?.farms||0)/2),edge*early*attack,early*flank*attack,
   early*hold,attack*win,hold*danger,burst*danger,live*hold,gap*burst,gap*attack,Number(!c)*danger,
   norm(price/(a.money+1))*danger,Number(!!d?.line),speed,direct,fresh*attack,distant*attack,
   alone*attack,pierce,attack*live,pace?norm(1-pace/35):0,alone,early*attack,hurt*hold,charges,
   Number(!!r&&!!r.shield),hurt,hurt*live,norm(foe.money/100)*attack,attack*edge*alone,Number(!c)*(1-danger),
   skill(KING),skill(PAWN),skill(KNIGHT),skill(ROOK),skill(BISHOP),skill(QUEEN),
   active,Number(!!u&&u.stun>g.tick),norm(count/4),norm(pressure/3),norm(wounds/2),norm(critical/3),
   norm((a.money+g.drops.reduce((v,item)=>v+(item.side===s&&!item.collecting?item.amount:0),0)-price)/e.START_FUNDS)]
}
