// Public room prior. A locked draft and the battle always use board odds
// alone. A technical rating is not assigned to a bot or an unranked seat.
export const openingRate=typeof __STAR_DRAFT_BASE__==='number'?__STAR_DRAFT_BASE__:.5
export function ratingGap(room){
  const p=room.p?.elo,z=room.z?.elo
  if(room.solo||!Number.isFinite(p)||!Number.isFinite(z))return 0
  return p-z
}
export function openingPercent(chance,gap,progress=0){
  const p=Math.max(.001,Math.min(.999,chance))
  const prior=(1-Math.max(0,Math.min(1,progress)))*gap/400
  return Math.max(1,Math.min(99,Math.round(100/(1+(1-p)/p*10**-prior))))
}
