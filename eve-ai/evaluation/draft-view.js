// Only information available to BOTH seats. Neither hidden World choices nor
// the identity of a player who has privately locked first may affect this row.
export function draftView(g){
  if(!g||!['tarot','draft','ready'].includes(g.phase))return null
  const shown=g.phase!=='tarot'||!!(g.p.tarot&&g.z.tarot)
  const seat=a=>({deck:a.deck.slice(),bans:a.bans.slice(),tarot:shown?a.tarot:''})
  const v={phase:g.phase,turn:g.turn,draftAction:g.draftAction,handSize:g.handSize??6,
    bansPerRound:g.bansPerRound??1,p:seat(g.p),z:seat(g.z)}
  if(g.spar){
    const {bot,bans,aiBans,income,delay,style}=g.spar
    v.spar={bot,bans,aiBans,income,delay,style}
  }
  return v
}
