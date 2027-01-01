// Each column represents the same possible future for ALL first moves.
// Lower confidence in a margin when two plausible enemy plans disagree.
// Never treat the change in the live gauge as the value of a command.
const average=a=>a.reduce((n,v)=>n+v,0)/a.length
const compare=(a,b)=>{
  const diffs=a.map((r,i)=>r.chance-b[i].chance)
  const mean=average(diffs)
  const low=Math.min(...diffs),high=Math.max(...diffs)
  return {mean,low,high,edge:Math.max(0,mean-(high-low)*.25)}
}
const forced=(line,w)=>line.every(q=>q.end===w)
export function classify(lines,before){
  // The executed move and waiting are both evaluated, even when neither
  // appears in the tactical generator. No markup for unobservable moves.
  if(lines.length<2||!lines[0].length||!Number.isFinite(before)||
    lines.some(l=>l.length!==lines[0].length||
      l.some(q=>!(q.chance>=0&&q.chance<=1)||!Number.isFinite(q.chance))))return null
  const [actual,wait]=lines
  const means=lines.map(line=>average(line.map(g=>g.chance)))
  const wins=lines.map(line=>forced(line,1)),losses=lines.map(line=>forced(line,-1))
  const alternatives=lines.slice(1)
  const others=alternatives.map(l=>compare(l,actual))
  const loss=Math.max(...others.map(a=>a.edge))
  const tempo=compare(actual,wait)
  const next=compare(actual,lines[1+means.slice(1).indexOf(Math.max(...means.slice(1)))])
  // Use the very same survival test in both directions. A branch that
  // happens to fall just outside the search horizon at 1% is no rescue.
  const escape=i=>means[i]>=.21&&lines[i].every(q=>q.end!==-1)
  const save=losses[1]&&escape(0)
  const only=lines.length>2&&losses.slice(1).every(Boolean)&&save
  const cash=actual.every(q=>q.sacrifice)
  const decisive=wins[0]&&!wins[1]
  const soleWin=decisive&&!wins.slice(1).some(Boolean)
  const miss=!wins[0]&&!wins[1]&&wins.slice(2).some(Boolean)
  const lost=losses[0]&&alternatives.some((_,i)=>escape(i+1))
  const objective=actual.every((q,i)=>q.end!==-1&&q.objectives>wait[i].objectives)
  const swing=means[0]-before
  // A low-value deployment and a forced win are not equally informative
  // sacrifices. Praise needs stable tactical evidence or a clear turn.
  let grade='normal'
  if(lost)grade='blunder'
  else if(miss&&loss>=.08)grade='miss'
  else if(loss>=.2)grade='blunder'
  else if(loss>=.1&&means[0]<.59&&
    others.some((v,i)=>i>0&&v.low>.08&&means[i+1]>=.65&&means[i+1]-means[1]>.075))grade='miss'
  else if(loss>=.1)grade='mistake'
  else if(loss>=.05)grade='inaccurate'
  else if(loss<=.02&&before<.86&&(
    only||soleWin&&next.edge>=.11&&lines.length>=3||
    cash&&next.edge>=.055&&tempo.edge>=.085&&swing>=.04&&means[0]>.38||
    next.edge>=.11&&tempo.edge>=.12&&before<.48&&means[0]>.55))grade='brilliant'
  else if(loss<=.035&&(decisive||save||objective&&tempo.mean>=0||tempo.edge>=.04||
    next.edge>=.02&&swing>=.025))grade='good'
  return {grade,loss,gain:tempo.edge,chosen:means[0],best:Math.max(...means),waiting:means[1],
    direct:decisive,save,miss,objective,sacrifice:cash,lines:lines.length}
}

// The four folds share training examples. This is a consistency gate,
// not a confidence interval. Reuse the predictions already evaluated on
// each leaf. Never spend another rollout merely to draw a larger badge.
export function confirm(lines,before,opinions=[]){
  const result=classify(lines,before)
  if(!result||!['brilliant','blunder'].includes(result.grade))return result
  const label=result.grade
  let votes=0
  const witness=label==='blunder'?lines.slice(1).map(row=>compare(row,lines[0]).edge):null
  const alt=witness?1+witness.indexOf(Math.max(...witness)):0
  for(const [i,prior] of opinions.entries()){
    const own=lines.map(row=>row.map(q=>({...q,chance:q.end?q.chance:q.opinions?.[i]})))
    if(classify(own,prior)?.grade!==label)continue
    // Require agreement on a single credible alternative, not different
    // ways of attributing a mistake to the same action.
    if(alt&&compare(own[alt],own[0]).edge<.2&&!(forced(own[0],-1)&&
      own[alt].every(q=>q.end!==-1)&&average(own[alt].map(q=>q.chance))>=.21))continue
    votes++
  }
  const confirmed=votes>=Math.max(3,Math.ceil(opinions.length*.75))
  const grade=confirmed?label:label==='brilliant'?'good':'mistake'
  return {...result,grade,consensus:{votes,total:opinions.length,confirmed}}
}

