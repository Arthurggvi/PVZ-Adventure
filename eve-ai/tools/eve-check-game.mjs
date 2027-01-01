// A transiently hidden unit can block either a landing or the global spawn cap.
// Never dismiss a visible error. Require the same rules engine to accept the
// exact command in the public position and reject it in the real one.
import assert from 'node:assert/strict'
import {begin,sideOrder} from './eve-lab.mjs'
import {replay} from './eve-audit.mjs'
export function verifyHidden(e,g,s,reason,tape){
  assert(s==='p'||s==='z')
  assert.equal(g.phase,'battle')
  assert.equal(tape[0],g.tick)
  const cmd=e.unpack(tape)
  assert(cmd&&reason)
  assert.deepEqual(e.pack(g.tick,cmd),tape)
  verifyHiddenCommand(e,g,s,reason,cmd)
}
// Extended simulations can exceed the upload protocol's hard time limit.
// Check their live command without relaxing the protocol for normal replays.
export function verifyHiddenCommand(e,g,s,reason,cmd){
  assert(s==='p'||s==='z')
  assert.equal(g.phase,'battle')
  assert(cmd&&reason)
  assert(cmd.kind==='skill'||(cmd.kind==='play'&&reason==='场上已满'),'unexpected rejected action')
  const view=e.perception(structuredClone(g),s)
  assert(view.units.length<g.units.length,'no missing unit')
  assert.equal(e.act(view,s,cmd),'','illegal on publicly visible board')
  assert.equal(e.act(structuredClone(g),s,cmd),reason)
}
export function checkGame(e,d,tools,seed=d.seed){
  assert.equal(seed,d.seed)
  if(d.err.length){
    const g=begin(e,seed,d.flip)
    let pos=0,last=-1
    for(const [s,reason,tape] of d.err){
      const t=tape[0],order=sideOrder(seed,d.flip,t),index=2*t+order.indexOf(s)
      assert(index>last&&t>=d.start&&t<d.end,'out-of-order rejected command')
      last=index
      while(pos<d.moves.length){
        const [r,when,...a]=d.moves[pos]
        if(when>t||when===t&&order.indexOf(r)>=order.indexOf(s)){
          assert(when!==t||r!==s,'accepted and rejected on the same turn')
          break
        }
        e.advance(g,when-g.tick)
        assert.equal(e.act(g,r,e.unpack([when,...a])),'')
        pos++
      }
      e.advance(g,t-g.tick)
      verifyHidden(e,g,s,reason,tape)
    }
  }
  // Check every accepted command, income checkpoint and terminal result.
  replay(e,begin(e,seed,d.flip),{...d,err:[]},tools)
  return d.err.length
}
