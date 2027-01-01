import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch,act} from '../shared/match.js'
import {banError,pickError} from '../shared/draft.js'
import {PICKS,others} from '../shared/cards.js'
import {TAROTS} from '../shared/tarot.js'
import {perception} from '../solo/perception.js'
import {stream} from '../solo/random.js'
import {opening} from '../solo/opening.js'
import {pressureWeights,responseWeights} from '../solo/draft-response.js'
import {respond} from '../solo/response.js'
import {solar,disrupt} from '../solo/solar.js'
import {commitments} from '../solo/commitments.js'

// Exercise the public menus after legal but uncommon human choices, including
// sleepers, upgrades, unused activation slots and the secret World reserve.
test('all tarot pairs retain finite scores and legal choices after unusual public cards',()=>{
 const draw=stream('unusual draft menus')
 for(const p of TAROTS)for(const z of TAROTS){
   const g=createMatch('fixture',{tarot:false})
   g.p.tarot=p;g.z.tarot=z
   let steps=0
   while(g.phase==='draft'){
    assert(++steps<32)
    const s=g.turn||(p==='world'&&g.p.reserve.length<3?'p':'z')
    const ban=g.draftAction==='ban'
    const legal=(ban?PICKS[others(s)]:PICKS[s]).filter(k=>!(ban?banError:pickError)(g,s,k))
    const view=perception(g,s)
    const list=opening(view,s,3,draw)
    commitments(view,s,list)
    if(s==='p'&&view.p.tarot!=='sun')respond(view,s,list,view.z.tarot==='star'&&view.p.tarot==='star'?pressureWeights:responseWeights)
    if(ban)disrupt(view,s,list)
    else solar(view,s,list)
    assert.deepEqual(list.map(q=>q.id).sort(),legal.slice().sort())
    assert(list.every((q,i)=>Number.isFinite(q.score)&&(!i||q.score<=list[i-1].score)))
    const id=legal[Math.floor(draw()*legal.length)]
    assert.equal(act(g,s,{kind:ban?'ban':'pick',id}),'')
   }
   assert.equal(g.phase,'ready')
 }
})
