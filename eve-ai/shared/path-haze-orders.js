// Paid banners issue independent orders. Officers keep their own clock even
// while waiting to whistle or while the regular whistle is on cooldown.
import {CARDS,COLS,ROWS,TICK_RATE as Hz} from './cards.js'
import {cap,emit,summoned} from './field.js'
import {LINE,RIFLE,PACK,OFFICER,active,locked,command,frames,cue} from './haze-stance.js'
import {hazeRank} from './path-haze.js'

function rush(g,u){
  const h=u.haze
  u.biting=0;u.bite=0
  if(!hazeRank(u))h.volleys=3
  command(g,u,'rush',frames(h.job===PACK?5.25:5.29))
}

export function reinforce(g,u){
  const h=u.haze,level=hazeRank(u)
  if(!level||h.job!==OFFICER||h.recruitAt>g.tick||u.side!=='z'||!active(g,u))return
  const interval=(level===1?8:5)*Hz,due=h.recruitAt??(u.born+(u.line?interval:0))
  if(due>g.tick)return
  // Returning from a rewind never floods the board with missed waves.
  h.recruitAt=due+(Math.floor((g.tick-due)/interval)+1)*interval
  const count=level===4?ROWS:level===3?3:1
  const first=cap(u.y-(count>>1),0,ROWS-count)
  for(let y=first;y<first+count;y++){
    const v=summoned(g,'hazeLine',COLS-.06,y,0,level)
    if(!v)break // Previously paid marches always keep their reserved places.
    v.officer=u.uid
    rush(g,v)
    emit(g,'march',v.x,v.y,{key:v.key,uid:v.uid,side:'z',order:'AID',officer:u.uid})
  }
}

export function charge(g,u,army=false){
  const war=g.haze
  if(!army){
    if(g.tick-war.whistle<10.5*Hz)return
    war.whistle=g.tick
  }
  cue(g,u,'whistle')
  for(const v of g.units){
    if(v.side!=='z'||v.hp<=0||v.born>g.tick||v.warpUntil>g.tick||locked(g,v))continue
    const h=v.haze
    if(h&&!h.injured&&(h.job===LINE||h.job===RIFLE||h.job===PACK)){
      if(h.mode==='rush'||h.mode==='drop'||h.spent&&h.mode!=='down')continue
      // A banner cannot cancel an aiming clip, an active volley or a fire mission.
      if(h.job===RIFLE&&(army||hazeRank(v))&&(h.mode==='aim'||v.action==='shoot'&&v.end>g.tick))continue
      rush(g,v)
    }else if(army){
      const d=CARDS[v.key]
      if(!d?.speed||d.fixed||d.fort||v.commander||v.burrow||v.dropping||v.echo||
          h&&(h.injured||h.mode!=='walk'))continue
      // Non-infantry have no bayonet action. Use their own locomotion
      // without forcing a pose, cancelling a special or changing attack speed.
      if(v.rankBoostEnd>g.tick&&v.rankBoost>2)continue
      v.rankBoost=2
      v.rankBoostEnd=Math.max(v.rankBoostEnd||0,g.tick+frames(5.29))
    }
  }
}
