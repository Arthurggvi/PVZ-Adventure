// A seed (two orientations, all strategies) is one experimental unit.
// Regress the CHANGE in terminal wins, not the score of subsequent moves.
// Jackknife by seed group. If uncertainty covers the gain, retain tactics.
import assert from 'node:assert/strict'
import {objectives,vote} from '../solo/campaign-vote.js'
export {objectives,vote}
const units=(n,f)=>Array.from({length:n},(_,i)=>f(i))
const rounded=x=>Math.round(x*1e6)/1e6
// Positive-definite ridge with a separately regularized intercept.
// Columns are bounded match ratios. One prior is shared across objectives.
function regression(rows){
  const n=rows[0].x.length+1,m=objectives.length
  const M=units(n,i=>units(n+m,j=>i===j?Math.sqrt(rows.length)*(i?1:.25):0))
  for(const {x,y} of rows){
    const a=[1,...x],b=[...a,...y]
    for(let i=0;i<n;i++)for(let j=0;j<n+m;j++)M[i][j]+=a[i]*b[j]
  }
  for(let i=0;i<n;i++){
    const d=M[i][i]
    assert(d>0)
    for(let j=i;j<n+m;j++)M[i][j]/=d
    for(let k=0;k<n;k++)if(i!==k){
      const f=M[k][i]
      for(let j=i;j<n+m;j++)M[k][j]-=M[i][j]*f
    }
  }
  return M.map(v=>v.slice(n).map(rounded))
}
function cohort(v,k){
  return ((v.seed%104729)*2654435761%2147483647)%k
}
export function learn(rows){
  if(new Set(rows.map(q=>q.seed)).size<20)return []
  const m=8
  const all=units(m,i=>rows.filter(q=>cohort(q,m)!==i))
  if(!all.every(x=>x.length&&x.length<rows.length))return []
  return all.map(regression)
}
export function validate(rows){
  let up=0,down=0,n=0,changed=0,wins=0
  const tally={},paired=new Map()
  for(let i=0;i<5;i++){
    const fit=learn(rows.filter(x=>cohort(x,5)!==i))
    for(const q of rows.filter(x=>cohort(x,5)===i)){
      wins+=q.win
      n++
      const strategy=vote(fit,q.x)?.choice
      if(!strategy)continue
      const d=q.y[objectives.indexOf(strategy)]
      tally[strategy]=(tally[strategy]||0)+1
      up+=+(d===1);down+=+(d===-1)
      changed++
      paired.set(q.seed,(paired.get(q.seed)||0)+d)
    }
  }
  const gain=[...paired.values()].filter(v=>v>0).length,loss=[...paired.values()].filter(v=>v<0).length
  return {n,changed,wins,up,down,gain,loss,tally}
}
