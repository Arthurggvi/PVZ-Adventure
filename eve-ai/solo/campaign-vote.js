export const objectives=['spread','drive','cover','grow']
const dot=(a,b)=>a.reduce((v,q,i)=>v+q*b[i],0)
export function vote(model,x){
  if(!model?.length||model[0].length!==x.length+1||!x.every(Number.isFinite))return
  const input=[1,...x],each=objectives.map((_,m)=>model.map(values=>dot(input,values.map(row=>row[m]))))
  let best=0,choice=''
  const read=each.map((raw,i)=>{
    const n=raw.length
    const mean=raw.reduce((a,b)=>a+b,0)/n
    const se=Math.sqrt((n-1)/n*raw.reduce((s,x)=>s+(x-mean)**2,0))
    const lower=mean-se
    if(lower>best){best=lower;choice=objectives[i]}
    return [mean,se]
  })
  return {choice,read}
}
