import {PICKS,others} from '../shared/cards.js'
import {banError,pickError} from '../shared/draft.js'
import {RULE_VERSION} from '../shared/version.js'
import {stylePick,styleDraw} from './temperament.js'
import {draftShift} from './guidance.js'
import {scout} from './scouting.js'
import {composition,marginal} from './composition.js'
import {draftKeys,policyChannel} from './context.js'
import {policy} from './policy.js'

const matched=policy.rules===RULE_VERSION
const upcoming={"sun":105,"death":60,"emperor":-11,"chariot":3,"strength":-71,"tower":-48,"justice":-24,"star":28,"world":-41}
export function draw(side,offers,level,roll,style){
  let best=-Infinity,id
  for(const k of offers){
    const prior=matched?side==='p'&&level===3&&(!style||style==='auto')?upcoming[k]:policy.deal[side][k]||0:0
    const q=prior+styleDraw(style,k)+(level===3?3:level===2?47:87)*roll()
    if(q>best){best=q;id=k}
  }
  return id
}
// Compile once per application, not once per simulation. A new entry with
// no learned examples gets zero residual; the mechanics model still ranks it.
const compiled=Object.create(null)
for(const s of ['p','z'])for(const ban of [false,true]){
  const key=policyChannel(s,ban),ids=PICKS[ban?others(s):s]
  const rows=compiled[key]=Object.create(null)
  if(matched)for(const [k,row] of Object.entries(policy.heads[key])){
    const scores=[]
    for(let i=0;i<ids.length;i++)if(row[ids[i]])scores.push(i,row[ids[i]])
    rows[k]=scores
  }
}
export function opening(g,s,level,roll,plan,depth=7,bias=null,limit=0){
  const ban=g.draftAction==='ban',x=composition(g,s,depth>=5)
  const legal=ban?banError:pickError,pool=PICKS[x.s],list=[]
  const rows=compiled[policyChannel(s,ban)],q=new Float32Array(pool.length)
  for(const k of draftKeys(g,s)){
    const a=rows[k]
    if(a)for(let j=0;j<a.length;j+=2)q[a[j]]+=a[j+1]
  }
  const scale=level===3?1:level===2?.68:.4
  const noise=level===3?4:level===2?35:72
  for(let i=0;i<pool.length;i++){
    const id=pool[i]
    if(legal(g,s,id))continue
    const mechanics=marginal(x,scout[id])
    // Mix the measured response with the learned conditional log odds.
    // Neither the teacher nor the prior can change a legal card or its price.
    const prior=scale*(ban?1.22:1.06)*q[i]
    const adjust=level===3&&plan?.policy?draftShift(s,id,ban,plan):0
    const raw=mechanics+prior+adjust+stylePick(g,s,id,ban,x.hand)+roll()*noise
    const mid=raw+(bias?.rival?.[i]||0),score=mid+(bias?.instructor?.[i]||0)
    if(!limit){list.push({id,score});continue}
    // The tree consumes at most seven candidates. Inserting into this short
    // stable list avoids allocating and sorting a full move list at each leaf.
    let j=list.length
    while(j>0){
      const a=list[j-1]
      if(a.score>score||a.score===score&&(a.mid>mid||a.mid===mid&&a.raw>=raw))break
      j--
    }
    if(j>=limit)continue
    for(let k=Math.min(list.length,limit-1);k>j;k--)list[k]=list[k-1]
    list[j]={id,score,mid,raw}
  }
  if(!limit)list.sort((a,b)=>b.score-a.score)
  return list
}
