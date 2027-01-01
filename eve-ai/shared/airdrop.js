// operations.gd::_descend。命中层在落地前保持空中，画面按原伞绳高度和侧风连续下降。
export function descent(y,left,duration,style){
  const p=Math.min(1,Math.max(0,1-left/duration))
  const room=Math.max(68,Math.min(251,185+70*(y+1)-9-221))
  const sm=(lo,hi)=>{const f=Math.max(0,Math.min(1,(p-lo)/(hi-lo)));return f*f*(3-2*f)}
  const lift=(1-p)*room+(337-room)*(1-sm(0,.264))
  const swing=(1-sm(.72,1))*Math.sin(p*9.1+style*8.4)
  return {ox:(138+76*style)*(1-p)**1.37+29*swing,oy:-lift,rotation:swing*.118}
}
