import assert from 'node:assert/strict'
import {conflicts} from '../tools/eve-budget.mjs'
import {CARDS} from '../shared/cards.js'
const missed=(at,id,why='short')=>({why,displaced:{at,id}})
const d={budget:{p:{
  magic:missed(100,'repeat'),snow:missed(100,'repeat','open'),
  corn:missed(105,'sun'),dandelion:missed(105,'sun','played'),
  pea:{why:'poor',displaced:null}
}}}
const stats=conflicts([d,d],{CARDS},'p',[0,75,125,200])
assert.deepEqual(stats[0],{slots:6,bills:4,choices:{'双发射手':2,'向日葵':2}})
assert.deepEqual(stats[125],{slots:4,bills:2,choices:{'双发射手':2}})
assert.deepEqual(stats[75],stats[125])
assert.deepEqual(stats[200],{slots:0,bills:0,choices:{}})
console.log('Each purchase counted once within a game, including simultaneous missed cards')
