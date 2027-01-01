// Independent policy stream. Never read the deal, combat or drop generator.
export function stream(key) {
  let x=2166136261
  for(const c of String(key))x=Math.imul(x^c.charCodeAt(0),16777619)
  return ()=>{
    x^=x<<13;x^=x>>>17;x^=x<<5
    return (x>>>0)/4294967296
  }
}
export const clamp=(x,lo,hi)=>Math.max(lo,Math.min(x,hi))
export const oneOf=(cards,list)=>list.some(k=>cards.includes(k))
export const sum=(a,fn)=>a.reduce((v,x)=>v+fn(x),0)
