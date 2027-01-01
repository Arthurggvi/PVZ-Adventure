import test from 'node:test'
import assert from 'node:assert/strict'
import {createMatch} from '../shared/match.js'
import {composition} from '../solo/composition.js'
import {coldCover} from '../solo/cold-cover.js'
const rate=(foe,hand=['corn'],tarot='death')=>{
 const g=createMatch('trap',{tarot:false})
 g.turn='p';g.draftAction='pick'
 g.p.tarot=tarot;g.z.tarot='star'
 g.p.deck.push(...hand);g.z.deck.push(...foe)
 return coldCover(composition(g,'p',true))
}
test('a free stop is worth more when the revealed wave can be frozen',()=>{
 const open=rate(['paper','basic'])
 assert(open>rate(['bobsled','icecar']))
 assert(open>rate(['rocketimp','balloon']))
 assert(open>rate(['paper','basic'],['corn','nut']))
 assert.equal(rate(['paper','basic'],[]),0)
 assert.equal(rate(['paper','basic'],['corn'],'sun'),0)
})
test('unrevealed opponents retain uncertainty and an all-immune wave removes the extra bonus',()=>{
 assert(rate([])>0)
 assert.equal(rate(['icecar','bobsled']),0)
 assert.equal(rate(['rocketimp','balloon']),0)
 assert(rate(['rocketimp','football'])>0)
})
