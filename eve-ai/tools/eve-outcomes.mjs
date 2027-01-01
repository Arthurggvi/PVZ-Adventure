// Aggregates only. The server counter contains verified standard completions
// in both directions. Never use the older single-outcome archive as denominator.
import assert from 'node:assert/strict'

export function interval(w,n){
  assert(Number.isSafeInteger(w)&&Number.isSafeInteger(n)&&w>=0&&n>=w)
  if(!n)return {n,w,rate:null,lo:null,hi:null}
  const z=1.959963984540054,p=w/n,delta=z*z/n,scale=1+delta
  const a=(p+delta/2)/scale,b=z*Math.sqrt((p*(1-p)+delta/4)/n)/scale
  const pct=x=>Math.round(Math.min(1,Math.max(0,x))*1000)/10
  return {n,w,rate:pct(p),lo:pct(a-b),hi:pct(a+b)}
}

export function population(rows,version,at){
  const {ai,rules}=version
  assert(typeof at==='string'&&Number.isFinite(Date.parse(at)))
  assert([ai,rules].every(k=>/^[0-9a-f]{16}$/.test(k)))
  let p=interval(0,0),z=interval(0,0),duels=0
  for(const r of rows){
    if(r.rules!==rules)continue
    if(r.mode==='pvp'){duels+=r.n;continue}
    if(r.ai!==ai||r.mode!=='eve')continue
    assert(r.player==='p'||r.player==='z')
    const target=r.player==='z'?p:z
    Object.assign(target,interval(r.wins+target.w,r.n+target.n))
  }
  return {ai,rules,at,p,z,duels,all:interval(p.w+z.w,p.n+z.n)}
}
