import assert from 'node:assert/strict'
import {act,advance,createMatch} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'

export function lane(seed='career31'){
  const g=createMatch(seed,{fixed:true})
  g.tick=g.start=200
  g.phase='battle'
  setupField(g)
  g.units=[]
  g.z.money=g.p.money=20000
  g.skyCS=1e8
  return g
}
export function play(g,key,level,x=6,y=2,cmd={}){
  if(!g.z.deck.includes(key)){g.z.deck.push(key);g.z.cd[key]=0}
  g.z.levels[key]=level
  const n=g.units.length
  assert.equal(act(g,'z',{kind:'play',id:key,x,y,...cmd}),'',key)
  assert.equal(g.units[n].key,key)
  return g.units[n]
}
export function plant(g,x=4,y=2,key='nut',hp=0){
  const v=summoned(g,key,x,y)
  assert(v,key)
  v.cd=100000
  if(hp)v.hp=v.bodyMax=v.maxHp=hp
  return v
}
export const alive=(g,k)=>g.units.filter(v=>v.key===k&&v.hp>0)
export const close=(a,b,eps=1e-7)=>assert(Math.abs(a-b)<=eps,a+' vs '+b)
export function until(g,predicate,max=400){
  for(let i=0;!predicate()&&i<max&&g.phase==='battle';i++)advance(g,1)
  assert(predicate(),String(predicate)+' at '+g.tick)
}
export function deterministic(g,frames){
  const other=JSON.parse(JSON.stringify(g))
  advance(g,frames)
  for(let n=frames;n>0;n-=7)advance(other,Math.min(n,7))
  assert.equal(JSON.stringify(g),JSON.stringify(other))
}
