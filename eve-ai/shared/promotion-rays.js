import {CARDS,TICK_RATE as Hz} from './cards.js'

// SnowPeaStatue._release_prisms and CactusBattleEffects._bloom use distinct
// bullets. Each ray owns its hit list and travels through the normal sweep.
export function launchRays(g,a){
  const ice=a.effect==='prism',count=ice?16:12
  const speed=ice?360:300*1.28,offset=ice?0:8
  for(let i=0;i<count;i++){
    const angle=i*Math.PI*2/count,x=Math.cos(angle)/80,y=Math.sin(angle)/100
    const shot={
      key:ice?'snow':'cactus',side:'p',radial:a.effect,volley:i,
      x:a.x+x*offset,y:a.y+y*offset,t:g.tick,dx:x*speed/Hz,dy:y*speed/Hz,
      owner:a.owner,source:a.owner.uid,damage:ice?CARDS.snow.damage:20,
      range:ice?Math.min(600,1.5*speed):265,focus:true
    }
    if(ice)shot.through=[]
    else{shot.wounds=a.wounds||0;if(a.sky)shot.sky=true}
    g.shots.push(shot)
  }
}
