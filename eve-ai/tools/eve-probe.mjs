// Matched public-rule lane trial for card and promotion measurements.
import {price} from '../shared/tarot.js'
import {careerPromoted} from '../shared/career-time.js'
import assert from 'node:assert/strict'
import {createMatch,act,advance} from '../shared/match.js'
import {CARDS as C,FRONT,COLS,PICKS,TICK_RATE as HZ,TARGET_HP} from '../shared/cards.js'
import {setupField} from '../shared/battle.js'
import {COFFEE_TICKS} from '../shared/plant-placement.js'
import {clamp} from '../solo/random.js'

export function trial(p,z,j,lp=0,lz=0){
  // Isolated threat, covered push, defended advance and second wave.
  const y=1,covered=j%2,screen=j>=2,pd=C[p],zd=C[z]
  const g=createMatch('lanes-'+j,{tarot:false})
  g.phase='battle';g.start=g.tick=1
  setupField(g)
  if(lp)g.p.levels[p]=lp
  if(lz){g.z.levels[z]=lz;careerPromoted(g,z,lz)}
  function put(s,id,x){
    const a=g[s]
    if(!a.deck.includes(id))a.deck.push(id)
    a.cd[id]=g.tick;a.money+=Math.max(C[id].cost,price(g,s,id))
    const err=act(g,s,{kind:'play',id,x,y})
    assert.equal(err,'',p+'/'+z+'/'+id+' '+err)
  }
  function ticks(t){advance(g,t);g.events.length=0}
  const x=pd.enemy?COLS-1:pd.line||pd.producer&&!pd.quick?2:pd.quick||pd.trap?FRONT-1:FRONT-2
  if(covered)put('p','pea',1)
  if(screen)put('z','grave',FRONT+1)
  const plant=()=>{
    if(pd.requires)put('p',pd.requires,x)
    put('p',p,x)
    if(pd.mushroom&&g.units.some(u=>u.hp>0&&u.x===x&&u.y===y&&u.key===p&&u.asleep))put('p','coffee',x)
  }
  const react=(pd.quick&&!pd.producer||pd.trap&&!screen)&&!pd.enemy
  if(!react)plant()
  if(!react&&pd.mushroom&&covered)ticks(COFFEE_TICKS)
  if(zd.enemy)put('z',z,!react&&!pd.enemy&&!pd.quick?x:covered?1:0)
  else put('z',z,FRONT)
  if(react){
    // Wait for the first eligible intruder, using only the public location.
    for(let t=0;t<18*HZ;t+=4){
      if(g.units.some(u=>u.side==='z'&&u.y===y&&u.hp>0&&u.born<=g.tick&&u.key!=='grave'&&u.x<FRONT+.23))break
      ticks(4)
    }
    plant()
  }
  if(j===3){ticks(4*HZ);put('z','basic',FRONT)}
  let score=0
  for(const sec of [6,9,15]){
    ticks(sec*HZ)
    let defense=0,press=0
    for(const u of g.units){
      if(u.hp<=0||u.y!==y||u.type!=='z'&&u.type!=='p')continue
      const fraction=Math.min(1,(u.hp+(u.shell||0))/Math.max(1,C[u.key].hp))
      if(u.side==='p')defense+=fraction
      else if(!u.retreat&&!u.reverse)press+=fraction*clamp(1.5-u.x/COLS,.3,1.5)
    }
    score+=1-g.targets[y]/TARGET_HP-(g.carts[y]===1?0:1)+.36*Math.tanh((defense-press)*.75)
  }
  return score/3
}
