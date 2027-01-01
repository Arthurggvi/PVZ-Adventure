import {CARDS as C, START_FUNDS} from '../shared/cards.js'
import {scout} from './scouting.js'
// Styles describe objectives, so a ban or release of a similarly capable
// card never forces a preset back to a list of favourites.
const pacing={
  rush:{sun:22,death:30,chariot:65,strength:48},
  guard:{justice:80,emperor:62,star:21,world:46}
}
export const styleDraw=(style,k)=>pacing[style]?.[k]||0
export function stylePick(g,s,id,ban,hand){
  if(g.spar?.bot!==s||!['rush','guard'].includes(g.spar.style))return 0
  const rush=(g.spar.style==='rush')!==ban,v=scout[id]
  const tempo=v.tempo+v.firstCast*.35+v.siege*.2-v.setup/(4*START_FUNDS)
  const hold=.65*v.stop+.33*v.capacity+.38*v.shield+.62*v.farm+.2*v.air
  const emphasis=hand.length<=4?1:.55
  return emphasis*(rush?67*tempo-35*hold:58*hold-31*tempo)
}
export function stylePlay(g,s,o,cmd){
  if(cmd.kind!=='play'||g.spar?.bot!==s||!['rush','guard'].includes(g.spar.style))return 0
  const rush=g.spar.style==='rush',v=scout[cmd.id],n=s==='p'?o.farms:o.graves
  if(v.farm)return rush?(n<2?0:o.age<45?-45:-12):n<5?25:7
  if(rush)return 29*v.tempo+12*v.siege-10*v.wall+Number(C[cmd.id].cost<=75&&o.age<=60)*9
  return v.stop*19+7*v.shield+6*v.capacity
}
