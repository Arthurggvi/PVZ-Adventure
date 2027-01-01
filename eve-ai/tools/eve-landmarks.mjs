// Public-only strategic landmarks. No seeds, player names, clocks for the
// next crop or individual card IDs enter a predictor. The engine and
// inspector are injected so a legacy replay uses its own rule version.
export const times=[60,180,360,420,480,510,540]
export const columns=['income','wallet','production','reserves','targets','coverage','pressure','open','tempo','pressureChange']
const cap=x=>Math.max(-1,Math.min(1,x))
const sum=(r,f)=>r.reduce((n,q)=>n+f(q),0)
const rel=(a,b,k)=>(a-b)/(a+b+k)
export function observeLandmark(e,inspect,g,prev=null){
  const {p,z}=g,r=inspect(e.perception(g,'p')),other=inspect(e.perception(g,'z'))
  const fire=r.rows.filter(q=>q.flag&&q.fire>0).length
  const attack=other.rows.filter(q=>q.mobs.length>0).length
  const exposed=r.rows.filter(q=>q.open&&!q.fire).length
  const t=(g.tick-g.start)/e.TICK_RATE
  const horizon=Math.max(0,(e.SUDDEN-g.tick+g.start)/e.TICK_RATE)
  const live=(s)=>!g.sudden&&g.guard?g.guard[s]:0
  const arsenal=live('p')-live('z')
  const force=sum(r.rows,q=>Math.min(1,q.fire*45/(e.TARGET_HP+q.load)))
  const wave=sum(other.rows,q=>Math.min(1,q.mass/(q.fire*45+q.shield+e.CARDS.grave.hp)))
  const trend=prev?rel(p.stat.earned-prev.ep,z.stat.earned-prev.ez,e.START_FUNDS):0
  const x=[rel(p.stat.earned,z.stat.earned,e.START_FUNDS),
    rel(p.money,z.money,e.START_FUNDS),
    rel(r.farms,other.graves,1),Math.min(1,horizon/45)*cap(arsenal/10),
    cap((e.ROWS-sum(g.targets,n=>n/e.TARGET_HP))/e.GOAL),
    fire/e.ROWS,attack/e.ROWS,exposed/e.ROWS,
    (force-wave)/e.ROWS,trend]
  if(!x.every(Number.isFinite))throw Error('invalid public board')
  return {t,x,ep:p.stat.earned,ez:z.stat.earned,p:p.money,z:z.money,
    rp:live('p'),rz:live('z'),fire,attack,exposed,goals:p.stat.broken,
    gaps:r.rows.filter(q=>q.open&&!q.fire).map(q=>q.y+1)}
}
