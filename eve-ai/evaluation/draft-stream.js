// A fixed sample i uses only the public prefix, the same seed per remaining
// slot and the same policy. If the next ban/pick matches its continuation,
// its final value remains exact. Discard all paths on rewind or rule change.
import {complete,draftTree,draftEstimate,draftSignals,DRAFT_SAMPLES} from './draft.js'
import {draftView} from './draft-view.js'

function prefix(a,b){
  return a.length<=b.length&&a.every((c,i)=>c===b[i])
}
function extendsHands(a,b){
  return prefix(a.p.deck,b.p.deck)&&prefix(a.p.bans,b.p.bans)&&
    prefix(a.z.deck,b.z.deck)&&prefix(a.z.bans,b.z.bans)
}
function family(v){
  return JSON.stringify([v.handSize,v.bansPerRound,v.p.tarot,v.z.tarot,v.spar])
}
function hands(v){
  return v.p.deck.join(',')+'|'+v.z.deck.join(',')+'|'+v.p.bans.join(',')+'|'+v.z.bans.join(',')
}
export function draftStream(score,cal){
  let paths=[],previous=null,key=''
  function reset(){
    paths=[];previous=null;key=''
  }
  function start(input){
    const v=draftView(input),stamp=family(v),tree=draftTree(v,score,0)
    if(!previous||stamp!==key||!extendsHands(previous,v))paths=[]
    previous=v;key=stamp
    const values=new Map()
    let reused=0,scored=0
    function step(){
      if(tree.stage==='sealed')return true
      const i=tree.leaves.length
      let row=paths[i]
      if(!row||!extendsHands(v,row)){
        const g=complete(v,i),id=hands(g)
        let q=values.get(id)
        if(q===undefined){q=score(g);values.set(id,q);scored++}
        row=paths[i]={p:{deck:g.p.deck,bans:g.p.bans},z:{deck:g.z.deck,bans:g.z.bans},q}
      }else reused++
      tree.leaves.push(row.q)
      return tree.leaves.length===DRAFT_SAMPLES
    }
    function finish(){
      const chance=draftEstimate(draftSignals(tree,score),cal)
      const p=Math.max(1,Math.min(99,Math.round(100*chance)))
      if(!Number.isFinite(p))throw Error('invalid draft estimate')
      return {chance,p,z:100-p,progress:tree.progress,stage:tree.stage,reused,scored}
    }
    return {step,finish}
  }
  return {start,reset}
}

// The channel permits a new input between bounded slices. Only one callback
// is queued even during a burst or a jump from the draft into the battle.
export function latestDraft(score,cal,queue,post,now=()=>performance.now()){
  const stream=draftStream(score,cal)
  let current=null,scheduled=false
  function schedule(){
    if(!scheduled){scheduled=true;queue(run)}
  }
  function run(){
    scheduled=false
    if(!current)return
    const {id,draft}=current
    try{
      const until=now()+4
      const plan=current.plan??=stream.start(draft)
      do{
        if(plan.step()){
          const result=plan.finish()
          current=null
          post({id,...result})
          return
        }
      }while(now()<until)
      schedule()
    }catch{
      current=null
      stream.reset()
      post({id,unavailable:true})
    }
  }
  return data=>{
    if(!data){current=null;stream.reset();return}
    current={id:data.id,draft:data.draft}
    schedule()
  }
}
