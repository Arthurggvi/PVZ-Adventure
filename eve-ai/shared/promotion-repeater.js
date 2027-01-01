import {TICK_RATE as Hz} from './cards.js'
import {roll} from './plant-placement.js'
import {hurtHull} from './promotion-hulls.js'
import {nearestLane} from './lanes.js'

const tau=Math.PI*2
const range=(g,a)=>roll(g,a,0x1000000)/0x1000000

// RepeaterStarFork._angles divides the angle left after a 15° minimum gap.
// A new star skips its birth target and forks only on a fresh impact.
export function forkStar(g,a,skip,spawn){
  const dark=a.variant==='morning',count=dark?5:3
  const gap=tau/24,extra=tau-count*gap,weights=[]
  let total=0
  for(let i=0;i<count;i++){
    const weight=.01+.99*range(g,a)
    total+=weight
    weights.push(weight)
  }
  let angle=tau*range(g,a),hue=roll(g,a,5)
  for(const weight of weights){
    const child=spawn(g,a,angle,300,a.damage*(dark?.4:.45),dark?'morningStar':'lightStar',skip)
    child.hue=hue++%5
    if(dark)child.pulseSeed=roll(g,a,0x100000000)
    if(a.torch){child.torch=a.torch;child.heated=true}
    angle+=gap+extra*weight/total
  }
}

// RepeaterStarPayload.distance_units is an integral, so a sweep uses its
// difference at both ends of the frame. Never compound speed multipliers.
function travel(age){
  const rise=.18,t=Math.max(0,Math.min(1,age/rise))
  return .7*Math.min(age,rise)+.3*rise*(t**3-.5*t**4)+Math.max(0,age-rise)
}
export function accelerateStar(g,a){
  const t=(g.tick-a.t)/Hz
  if(t>=8)return false
  if(t<.18){
    const length=Math.hypot(80*a.dx,100*a.dy)
    if(length>0){
      const step=300*(travel(t+1/Hz)-travel(t))/length
      a.dx*=step;a.dy*=step
    }
  }else if(t<.18+1/Hz){
    const step=300/(Hz*(Math.hypot(80*a.dx,100*a.dy)||1))
    a.dx*=step;a.dy*=step
  }
  return true
}

const smooth=x=>x<=0?0:x>=1?1:x*x*(3-2*x)
// RepeaterGalaxyVisual._position and RepeaterFieldState.center_at. The seed
// alone crosses the wire. Dust and twinkling never participate in collisions.
export function galaxyPositions(seed,seconds,out=new Float32Array(48)){
  const t=Math.max(0,Math.min(3,seconds)),p=t/3
  const burst=1-Math.max(0,1-t/.24)**3,wind=.30*Math.max(0,t-.07)
  const winding=smooth((t-.14)/.52),size=1-smooth((t-2.58)/.42)
  const driftX=-.45*(p-Math.sin(tau*p)/tau),driftY=-.045*Math.sin(Math.PI*p)
  // A deterministic per-field stream leaves the plant's card rolls untouched.
  const random=()=>(seed=(Math.imul(seed,1664525)+1013904223)>>>0)/4294967296
  for(let i=0;i<24;i++){
    const arm=i%3*tau/3,r=.13+Math.floor(i/3)*.78/8+.07*random(),angle=.4*random()-.20
    random();random() // reserve phase and size from the native four-value record
    const start=arm+angle*.7+r*.57,spiral=arm+r*3.35+angle+wind
    const x=(Math.cos(start)*r*.96+.23)*burst,y=Math.sin(start)*r*.96*burst
    out[i*2]=driftX+size*(x*(1-winding)+Math.cos(spiral)*.95*r*winding)
    out[i*2+1]=driftY+size*(y*(1-winding)+Math.sin(spiral)*.78*r*winding)
  }
  return out
}
export function galaxyContact(a,v,points){
  const [ox,oy,r,hx,hy]=hurtHull(v)
  const x=(v.x-a.x)*80+ox,y=(nearestLane(v,a.y)-a.y)*100+oy+50,limit=(r+5)**2
  for(let i=0;i<points.length;i+=2){
    const dx=Math.max(0,Math.abs(points[i]*80-x)-hx)
    const dy=Math.max(0,Math.abs(points[i+1]*100-y)-hy)
    if(dx*dx+dy*dy<=limit)return true
  }
  return false
}
