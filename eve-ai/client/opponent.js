// The browser runs the same 20 Hz match as StarRoom, with zero room seats.
// All tree expansion, policy evaluation and turn arbitration stay off the UI thread.
import {session} from '../solo/session.js'
import {AI_VERSION} from '../solo/version.js'
import {others,TICK_RATE as HZ} from '../shared/cards.js'
import {publicGame} from '../shared/tarot.js'
import {result} from '../shared/battle.js'

const step=1000/HZ
let run,me,hold=false,waiting=false,timer=0,next=0,sent=-1
function publish(force=false){
  const g=run.g,changed=run.changed()
  if(!force&&!changed&&g.phase!=='battle'&&g.phase!=='ready'&&g.tick-sent<4)return
  if(g.phase==='ready'&&sent<0)waiting=true
  sent=g.tick
  const message={g:publicGame(g,me),changed:force||changed,waiting,pending:run.pending,custom:run.custom}
  if(g.phase==='over'){
    clearTimeout(timer)
    message.loss=run.loss()
    if(!message.loss)message.result=run.finished()
  }
  postMessage(message)
}
// Human thinking time is entirely outside the simulation. This also means
// a break during BP costs no replay ticks, even for a simultaneous World pick.
const thinking=()=>run.waitingForPlayer()
function loop(){
  clearTimeout(timer)
  if(!run||hold||waiting||run.g.phase==='over'||thinking())return
  const now=performance.now()
  if(now-next>step*3)next=now
  let n=0
  while(now>=next&&n++<3){
    const phase=run.g.phase
    run.step()
    next+=step
    if(phase!==run.g.phase&&run.g.phase==='ready')waiting=true
    publish()
    if(waiting||run.g.phase==='over'||thinking())return
  }
  timer=setTimeout(loop,Math.max(1,next-performance.now()))
}
function resume(){
  next=performance.now()+step
  loop()
}
self.onmessage=event=>{
  const m=event.data
  if(m.init){
    if(m.init.version!==AI_VERSION){postMessage({obsolete:true});return}
    me=m.init.side
    run=session(m.init);hold=m.hidden;waiting=false;sent=-1
    publish(true);resume()
    return
  }
  if(!run||run.g.phase==='over')return
  if('order' in m){
    const why=run.order(m.order)
    if(why){postMessage({error:why});return}
    publish(true)
  }else if(m.action){
    if(hold||waiting){postMessage({error:'请稍候'});return}
    const idle=thinking(),before=run.g.phase,err=run.human(m.action)
    if(err){postMessage({error:err});return}
    if(before!=='ready'&&run.g.phase==='ready')waiting=true
    publish()
    if(idle&&!thinking()&&!waiting)resume()
  }else if(m.painted&&waiting){
    waiting=false;publish(true);resume()
  }else if('pause' in m){
    hold=m.pause
    if(hold)clearTimeout(timer)
    else resume()
  }else if(m.resign){
    result(run.g,others(me),'我方认输')
    publish(true)
  }
}
