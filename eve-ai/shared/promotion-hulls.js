import {nearestLane,secondLane} from './lanes.js'

// PvP capsules in pixel coordinates, measured relative to the foot of each unit.
// [center x, center y, radius, half corridor x, half corridor y]
const regularSeedHull=[0,-50,20,0,30]
const rocketSeedHull=[-9,-72,23,0,20]
export const seedHulls={
  basic:regularSeedHull,cone:regularSeedHull,bucket:regularSeedHull,paper:regularSeedHull,
  door:regularSeedHull,football:regularSeedHull,explorer:regularSeedHull,sledmate:regularSeedHull,
  ladder:regularSeedHull,jack:regularSeedHull,yeti:regularSeedHull,
  rocket:rocketSeedHull,rocketimp:rocketSeedHull,
  frostimp:[0,-38,18,0,20],hunter:[-8,-50,20,0,30],giant:[0,-75,30,0,45],
  icecar:[20,-50,50,25,0],bobsled:[40,-50,50,50,0]
}
export const hurtHull=v=>seedHulls[v.key]||regularSeedHull
// CombatExplosion's 1.6-cell cold-extract query intersects hurt capsules,
// including a neighboring lane when its body overlaps the rectangle.
export function coldReach(a,v){
  const [ox,oy,r,hx,hy]=hurtHull(v)
  const dx=Math.max(0,Math.abs((v.x-a.x)*80+ox)-hx-64)
  const dy=Math.max(0,Math.abs((nearestLane(v,a.y)-a.y)*100+oy+50)-hy-80)
  return dx*dx+dy*dy<=r*r
}

// A pepper seed borrows the native fire pea's 100 x 40 splash shape.
// Detonation charges use a separate, one-pitch rectangle on the same row.
export function heatReach(a,v,seed){
  if(nearestLane(v,a.y)!==a.y)return false
  const [ox,oy,r,hx,hy]=hurtHull(v)
  const [cx,cy]=seed?hurtHull(a):[0,-50]
  const dx=Math.max(0,Math.abs((v.x-a.x)*80+ox-cx)-hx-(seed?50:40))
  const dy=Math.max(0,Math.abs(oy-cy)-hy-(seed?20:50))
  return dx*dx+dy*dy<=r*r
}

// applemortar_shot.gd tests the closest point of the hurt rectangle.
export function appleReach(a,v){
  const [ox,oy,r,hx,hy]=hurtHull(v)
  const dx=Math.max(0,Math.abs((v.x-a.x)*80+ox)-r-hx)
  const dy=Math.max(0,Math.abs((nearestLane(v,a.y)-a.y)*100+oy+50)-r-hy)
  return (dx/80)**2+(dy/100)**2<=1
}

// electric_pea_field_resolver.gd casts a 2 px rectangle between actual balls,
// including oblique connections after the parent moves to a different row.
export function matrixContact(a,b,v){
  const [ox,oy,r,hx,hy]=hurtHull(v)
  const x=(v.x-(a.x+b.x)*.5)*80+ox,y=(v.y-(a.y+b.y)*.5)*100+oy+50
  const dx=(b.x-a.x)*40,dy=(b.y-a.y)*50
  return probe(x,y,dx,dy,hx,hy,r)||v.key==='loom'&&probe(x,y+100*(secondLane(v.y)-v.y),dx,dy,hx,hy,r)
}
function probe(x,y,dx,dy,hx,hy,r){
  if(!dy)return Math.max(0,Math.abs(x)-Math.abs(dx)-hx)**2+Math.max(0,Math.abs(y)-1-hy)**2<=r*r
  const length=Math.hypot(dx,dy),c=dx/length,s=dy/length
  const px=x*c+y*s,py=y*c-x*s
  if(Math.abs(px)>length+Math.abs(hx*c)+Math.abs(hy*s)+r||Math.abs(py)>1+Math.abs(hy*c)+Math.abs(hx*s)+r)return false
  // When the spine crosses the probe, no endpoint need lie inside it.
  if(Math.abs(x)<=Math.abs(dx)+Math.abs(s)+hx&&Math.abs(y)<=Math.abs(dy)+Math.abs(c)+hy&&
    Math.abs(px)<=length+Math.abs(hx*c+hy*s)&&Math.abs(py)<=1+Math.abs(hy*c-hx*s))return true
  for(let sign=-1;sign<=1;sign+=2){
    const ax=px+sign*(hx*c+hy*s),ay=py+sign*(hy*c-hx*s)
    if(Math.max(0,Math.abs(ax)-length)**2+Math.max(0,Math.abs(ay)-1)**2<=r*r)return true
    for(let edge=-1;edge<=1;edge+=2){
      const bx=x-sign*dx+edge*s,by=y-sign*dy-edge*c
      if(Math.max(0,Math.abs(bx)-hx)**2+Math.max(0,Math.abs(by)-hy)**2<=r*r)return true
    }
  }
  return false
}
