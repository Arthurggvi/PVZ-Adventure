import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch} from '../shared/match.js'
import {composition} from '../solo/composition.js'
import {scout} from '../solo/scouting.js'
import {option} from '../solo/host-value.js'
function plan(cards,bans=[],tarot='death'){
 const g=createMatch('host',{tarot:false})
 g.turn='p';g.draftAction='pick'
 g.p.tarot=tarot;g.z.tarot='star'
 g.p.deck.push(...cards);g.z.deck.push('basic','football')
 g.p.bans.push(...bans)
 return composition(g,'p',true)
}
test('value an exposed enabler only after retaining a usable first shot',()=>{
 assert.equal(option(plan([]),scout.repeat),0)
 const next=option(plan(['corn']),scout.repeat)
 assert(next>0&&next<=1)
 assert.equal(option(plan(['corn'],['gatling']),scout.repeat),0)
 assert.equal(option(plan(['corn','cabbage']),scout.repeat),0)
 assert.equal(option(plan(['corn']),scout.gatling),0)
 assert.equal(option(plan(['corn','nut','iceberg','bloom','garlic']),scout.repeat),0)
})
test('a banned upgrade does not erase the first rank benefit on Star',()=>{
 const direct=option(plan(['corn'],['gatling'],'star'),scout.repeat)
 const both=option(plan(['corn'],[],'star'),scout.repeat)
 assert(direct>0&&both>direct)
})
