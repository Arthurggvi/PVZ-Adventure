import {spotError as checkCell} from '../shared/battle.js'
import {roomLeft} from '../shared/field.js'

// Mirror summoned() on the public position. Flag reinforcements already
// reserve capacity before they become units. Keep all board rules in battle.
export function spotError(g,side,key,x,y){
  if(g.units.length>=110&&roomLeft(g)<=0)return '场上已满'
  return checkCell(g,side,key,x,y)
}
