// Compare fully played alternatives in one legal draw, keeping seat,
// opponent, initiative and battle seed fixed. This is a training statistic
// for a frozen simulator, not an estimate of outcomes against people.
import {TAROTS} from '../shared/tarot.js'
import {RULE_VERSION} from '../shared/version.js'
import {policy} from '../solo/policy.js'
import assert from 'node:assert/strict'

export function fitChoices(games,side){
  assert(side==='p'||side==='z')
  for(const item of games){
    assert(item.side==='p'||item.side==='z')
    assert(Number.isInteger(item.fold)&&item.fold>=0&&item.fold<5)
    assert(Object.hasOwn(item.y,item.base))
    assert(Object.values(item.y).every(n=>n===0||n===1))
  }
  const rows=games.filter(x=>x.side===side),n=TAROTS.length
  const prior=policy.deal[side]
  const fit=sample=>{
    // Three legal interventions share one scenario. Give the whole set one
    // unit of weight, and let draws with no winner change contribute zero.
    const score=new Float64Array(n),support=new Uint32Array(n)
    const pairs=[]
    for(const r of sample){
      const keys=Object.keys(r.y)
      assert.equal(keys.length,3)
      const idx=keys.map(id=>TAROTS.indexOf(id))
      assert(idx.every(i=>i>=0))
      for(const i of idx)support[i]++
      for(const a of keys)for(const b of keys)if(r.y[a]>r.y[b])
        pairs.push([TAROTS.indexOf(a),TAROTS.indexOf(b)])
    }
    for(let step=0;step<160;step++){
      const grad=score.map((v,j)=>1.5*(prior[TAROTS[j]]/100-v))
      for(const [winner,loser] of pairs){
        const err=.5/(1+Math.exp(score[winner]-score[loser]))
        grad[winner]+=err;grad[loser]-=err
      }
      for(let i=0;i<n;i++)score[i]+=grad[i]/(3+support[i]/4)
    }
    return Object.fromEntries(TAROTS.map((id,j)=>[id,Math.round(50*score[j])]))
  }
  const evaluate=(fold)=>{
    const scores=fit(rows.filter(x=>x.fold!==fold))
    let n=0,kept=0,won=0,up=0,down=0,ceiling=0
    for(const row of rows)if(row.fold===fold){
      const options=Object.keys(row.y)
      const id=options.sort((a,b)=>scores[b]-scores[a]||prior[b]-prior[a])[0]
      const past=row.y[row.base],v=row.y[id]
      n++;kept+=past;won+=v;up+=+(v>past);down+=+(v<past)
      ceiling+=Math.max(...Object.values(row.y))
    }
    return [n,kept,won,up,down,ceiling]
  }
  const out=Array.from({length:5},(_,j)=>evaluate(j)).reduce((a,b)=>a.map((v,i)=>v+b[i]))
  return {value:fit(rows),out}
}
export function choices(rows){
  assert.equal(policy.rules,RULE_VERSION)
  const p=fitChoices(rows,'p'),z=fitChoices(rows,'z')
  return {rules:RULE_VERSION,groups:rows.length,p,z}
}
