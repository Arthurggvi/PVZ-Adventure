// Offline opponent allocation for matched experiments. Estimate the chance
// that the current mean player wins, from one anchor per independent deal.
// Variance weighting is useful when an entire cohort rarely ever wins.
// Keep a hard pool and a uniform floor for regressions. This does not change
// any card, game resource, private information or live difficulty setting.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {engine,safe} from './eve-lab.mjs'
export function splitRival(value){
 const result=/^([\w-]{1,48})(?::([123]))?(?:@([\w-]{1,48})\/(\d{1,5})\/(\d{1,2})(r)?)?$/.exec(value)
 assert(result,'Expected frozen tag with optional level and rehearsal reference')
 const [_,tag,level,source,i,t,flip]=result
 const q={tag,level:Number(level||3)}
 if(source){
   assert(Number(t)<=60&&Number(t)>=1)
   q.drill={source,index:Number(i),limit:Number(t),reverse:!!flip}
 }
 return q
}
// One private scripted prefix per opponent brain, even across worker
// reuse. A request blocked by BP or depleted funds still fails normally.
// The trainee never receives the script or any derived private metadata.
export async function drillSeat(tag,e,plan,length,reverse=false){
 assert(plan.side==='p'&&e.TAROTS.includes(plan.tarot))
 assert(Number.isInteger(length)&&length>=1&&length<=60)
 const entries=plan.sequence.filter(v=>v[0]<length*2)
 const sequence=entries.map(([t,id,x,y])=>{
   assert(e.CARDS[id]?.side==='z'&&Number.isSafeInteger(t)&&t>=0)
   assert(y>=0&&y<e.ROWS)
   return [t,id,x,reverse?e.ROWS-1-y:y]
 })
 const {sparring}=await import('./eve-sparring.mjs')
 const prepare=await sparring(tag,e),cache=new WeakMap()
 const opening={ban:plan.ban,pick:plan.pick,tarot:plan.tarot,sequence}
 const digest=createHash('sha256').update(JSON.stringify(opening)).digest('hex')
 return {...e,drillDigest:digest,decision(g,brain){
   if(brain.side!=='z')return e.decision(g,brain)
   if(!cache.has(brain))cache.set(brain,prepare('z',opening,length).player)
   const cmd=cache.get(brain).decision(g,brain)
   if(cmd?.kind==='tarot'&&g.z.offers.includes(opening.tarot))return {...cmd,id:opening.tarot}
   return cmd
 }}
}
export async function frozenRival(value){
 const {tag,level,drill}=splitRival(value)
 const e=await engine(tag)
 const opp=level===3?e:{...e,player:(s,l,...args)=>e.player(s,s==='z'?level:l,...args)}
 if(!drill)return opp
 const brief=JSON.parse(fs.readFileSync(path.join(safe(drill.source),'manifest.json')))
 assert(brief.rules===opp.RULE_VERSION&&brief.opening>=drill.limit&&brief.plans?.[drill.index])
 return drillSeat(tag,opp,brief.plans[drill.index],drill.limit,drill.reverse)
}
function proportions(scores){
 const sum=scores.reduce((a,b)=>a+b,0)
 return scores.map(q=>sum?q/sum:1/scores.length)
}
export function opponents(pool){
 const n=pool.length,tiers=pool.map(k=>splitRival(k).level)
 assert(n>0&&new Set(pool).size===n&&tiers.includes(3))
 const memo=pool.map(()=>[0,0])
 const rates=()=>memo.map(([w,total])=>(w+1)/(total+2))
 function weights(){
   const odds=rates(),close=proportions(odds.map(x=>x*(1-x)))
   const hard=proportions(odds.map((x,j)=>tiers[j]===3?(1-x)**2:0))
   const prior=odds.reduce((s,x,i)=>s+(tiers[i]===3?x:0),0)/tiers.filter(t=>t===3).length
   const about=.5+.25*Math.min(1,Math.max(0,1-prior/.35))
   return odds.map((_,i)=>.15/n+about*close[i]+(.85-about)*hard[i])
 }
 // Stratify each screening and follow-up block separately, then shuffle.
 // Whichever policies qualify will receive identical new opponents.
 function draw(c,random){
   if(!c)return []
   const p=weights(),out=[]
   let j=0,cdf=p[j]
   const head=random()
   for(let i=0;i<c;i++){
     while(j+1<n&&(head+i)/c>=cdf)cdf+=p[++j]
     out.push(j)
   }
   for(let i=out.length-1;i>0;i--){
     const k=Math.floor(random()*(i+1)),v=out[k]
     out[k]=out[i];out[i]=v
   }
   return out
 }
 function update(ends){
   const seen=new Set(),delta=pool.map(()=>[0,0])
   for(const {seed,who,win,j} of ends){
     assert(j===1&&Number.isSafeInteger(seed)&&seed>0&&!seen.has(seed)&&Number.isInteger(who)&&memo[who]&&(win===0||win===1))
     seen.add(seed)
     delta[who][0]+=win
     delta[who][1]++
   }
   for(let i=0;i<n;i++)for(let j=0;j<2;j++)memo[i][j]=memo[i][j]*.83+delta[i][j]
 }
 return {weights,rates,draw,update}
}