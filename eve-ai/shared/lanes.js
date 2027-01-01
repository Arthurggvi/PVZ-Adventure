// 战场只有一个实体、一个生命池。跨行检测不能通过复制实体实现，否则范围伤会重复结算。
export const secondLane=y=>y===0?1:y-1
export const coversLane=(v,y)=>v.y===y||v.key==='loom'&&secondLane(v.y)===y
export function nearestLane(v,y){
  if(v.key!=='loom')return v.y
  const other=secondLane(v.y)
  return Math.abs(other-y)<Math.abs(v.y-y)?other:v.y
}
export const laneGap=(v,y)=>Math.abs(nearestLane(v,y)-y)
export const centerLane=v=>v.key==='loom'?(v.y+secondLane(v.y))/2:v.y
export const machine=v=>v.key==='loom'
// 石壳在本次命中中破碎也要截停该弹，故不在此重复检查命中后的血量。
export const stopsPiercing=v=>v.key==='statue'&&v.level>=3&&!v.echo&&!v.silenceEnd
export function spanArea(v,sign,x,y,area){
  return area(sign,x,y,v.x,v.y)||v.key==='loom'&&area(sign,x,y,v.x,secondLane(v.y))
}
