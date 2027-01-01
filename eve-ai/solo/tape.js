// Closed, positional protocol. No general JSON event object or user metadata
// ever enters the loss corpus. Successful human inputs are the only payload.
import {CARDS as C} from '../shared/cards.js'
import {TAROTS} from '../shared/tarot.js'
import {ROOK,BISHOP,KNIGHT,QUEEN,KING,PAWN,cell} from '../shared/chess.js'
import {RULE_VERSION} from '../shared/version.js'
import {AI_VERSION} from './version.js'
export const maxTicks=30000,maxActions=1300
const actions=['tarot','ban','pick','play','dig','capital','repair','skill','strike','return']
export function pack(t,cmd){
  const {kind,id,x,y,uid,at,wave,sign,partner,key,cores,tx,ty}=cmd
  const k=actions.indexOf(cmd.follow||kind)
  switch(k){
    case 0:case 1:case 2:return [t,k,id]
    case 3:return tx==null?[t,k,id,x,y]:[t,k,id,x,y,tx,ty]
    case 4:return [t,k,x,y]
    case 5:case 6:return [t,k,y]
    case 7:
      if(sign===BISHOP)return [t,k,wave,sign,cores[0].x,cores[0].y,cores[1].x,cores[1].y]
      if(sign===PAWN)return [t,k,wave,sign,key]
      if(sign===KNIGHT||sign===QUEEN)return [t,k,wave,sign,uid,x,y]
      if(sign===KING)return [t,k,wave,sign,uid,partner??uid]
      return [t,k,wave,sign,uid]
    case 8:return [t,k,at,uid]
    case 9:return [t,k,at]
    default:throw Error('Unknown input')
  }
}
const within=(n,max)=>Number.isSafeInteger(n)&&n>=0&&n<=max
const card=k=>typeof k==='string'&&Object.hasOwn(C,k)
// Solo counts the whole session. A room's timed draft precedes its battle
// allowance. Use only the engine's actual start, never a supplied end marker.
// Absolute timestamps (including strike/return origins) remain untouched.
export const roomTickLimit=g=>within(g?.start,maxTicks)?maxTicks+g.start:-1
export function unpackRoom(row,g){
  if(row?.[0]===g?.tick)return decode(row,roomTickLimit(g))
}
export function unpack(row){return decode(row,maxTicks)}
function decode(row,limit){
  if(!Array.isArray(row)||row.length>8||row.length<3)return
  const [t,k,a,b,c,d,e,f]=row
  if(!within(t,limit)||!within(k,9))return
  const kind=actions[k]
  if(k===0?TAROTS.includes(a):k===1||k===2?card(a):false)return {kind,id:a}
  if(k===3&&card(a)&&cell(b,c)){
    if(row.length===5)return {kind,id:a,x:b,y:c}
    if(a==='flyer'&&row.length===7&&cell(d,e))return {kind,id:a,x:b,y:c,tx:d,ty:e}
  }
  if(k===4&&cell(a,b))return {kind,x:a,y:b}
  if((k===5||k===6)&&cell(0,a))return {kind,y:a}
  if(k===7&&within(a,Math.ceil(maxTicks/200))&&within(b,5)){
    const skill={kind,wave:a,sign:b}
    if(b===BISHOP&&cell(c,d)&&cell(e,f))return {...skill,cores:[{x:c,y:d},{x:e,y:f}]}
    if(b===PAWN&&card(c))return {...skill,key:c}
    if(!within(c,100000))return
    if(b===ROOK)return {...skill,uid:c}
    if(b===KING&&within(d,100000))return {...skill,uid:c,partner:d}
    if((b===KNIGHT||b===QUEEN)&&cell(d,e))return {...skill,uid:c,x:d,y:e}
  }
  if(k===8&&within(a,t)&&within(b,100000))return {kind:'skill',follow:'strike',at:a,uid:b}
  if(k===9&&within(a,t))return {kind:'skill',follow:'return',at:a}
}
export function checkTape(v){
  if(!v||typeof v!=='object'||Array.isArray(v)||Object.keys(v).sort().join()!=='ai,book,end,level,log,rules,seed,side'||
    v.ai!==AI_VERSION||v.rules!==RULE_VERSION||v.level!==3||!['p','z'].includes(v.side)||
    !within(v.book,1e12)||!within(v.end,maxTicks)||typeof v.seed!=='string'||!/^[a-f0-9]{32}$/.test(v.seed)||
    !Array.isArray(v.log)||v.log.length>maxActions||!v.log.length)return false
  let t=-1,plays=0
  for(const row of v.log){
    const cmd=unpack(row)
    if(!cmd||row[0]<t||row[0]>=v.end||JSON.stringify(pack(row[0],cmd))!==JSON.stringify(row))return false
    if(cmd.kind==='play')plays++
    t=row[0]
  }
  return plays>0
}
