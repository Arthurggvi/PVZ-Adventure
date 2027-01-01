// 1.3 orders.gd 458–583 与 operations.gd 133–148、282–287。
// 画面和实际碰撞共享整数格落点。炮弹脱手后不再读取射手，也不随其受控延期。
import {CARDS,COLS, FRONT, ROWS, TICK_RATE as Hz} from './cards.js'
import {attackable, cap, emit, job, wound} from './field.js'
import {origin} from './promotion-damage.js'
import {hazeRank,lineSupply} from './path-haze.js'
import {deathHP,bodyMax} from './promotions.js'
import {umbrellaBlock} from './plant-effects.js'
import {LINE,RIFLE,MG,PACK,OFFICER,ARMOR,FLAME,active,locked,distance,frames,cue,cover,release,burn,line}
  from './haze-stance.js'

const POWER={field:[740,93],pack:[870,68],fuel:[206,71],air:[1680,178],airFire:[460,86]}
const ready=(g,v)=>active(g,v)&&v.haze.mode!=='drop'
const onCell=(g,v)=>v.type==='p'&&attackable(g,v)&&!(v.travel>g.tick)

// 1.3 orders._alarm 和 Plan.IMPACT。对战只抽三路，首枚尽量找前沿，
// 后机每次修正一列。下令时决定航线，标记后不跟踪被搬走的目标。
export function orderRaid(g,u,roll){
  const lanes=Array.from({length:ROWS},(_,y)=>({y,x:line(g,y)}))
  const guarded=lanes.filter(v=>v.x>=2)
  let lead
  for(let i=0;i<3;i++){
    const pool=i===0&&guarded.length?guarded:lanes
    const lane=pool[roll(g,pool.length)]
    lanes.splice(lanes.indexOf(lane),1)
    const goal=lane.x>=2?Math.min(FRONT-1,lane.x):2+roll(g,FRONT-2)
    lead=i?lead+cap(goal-lead,-1,1):goal
    job(g,'hazeRaid',frames(5.68+1.06+i*.468)-frames(.39),{
      uid:u.uid,key:u.key,x:lead,y:lane.y,round:i===1?'airFire':'air',
      impact:g.tick+frames(10.33+i*.63)
    })
  }
}
const warned=(g,x,y)=>g.zones.some(a=>a.kind==='hWarn'&&a.x===x&&a.y===y&&a.end>g.tick)
function reserved(g,x,y){
  return warned(g,x,y)||g.units.some(v=>{
    const h=v.haze
    if(h?.targets)return v.hp>0&&v.side==='z'&&h.targets.some(a=>a.x===x&&a.y===y)
    return h?.corrections>0&&h.markY===y&&v.hp>0&&v.side==='z'&&x<=h.markX&&x>h.markX-h.corrections
  })
}
export function queue(g,u,x,y,correction=false,raid=null){
  // 独立架台允许集中火力。每枚都有单独的预告和落地帧，旗帜空袭仍会避开预告中的落点。
  if(!raid&&!u.haze?.battery&&warned(g,x,y))return
  const end=raid?raid.impact:g.tick+frames(correction?1.981:2.52)
  const marker=g.tick+frames(correction ? .18 : .39)
  const data={uid:u.uid,key:u.key,end,marker}
  g.zones.push({kind:'hWarn',x,y,...data})
  emit(g,'hWarn',x,y,correction?{...data,correction:true,style:u.haze.style}:data)
  job(g,'hazeShell',end-g.tick,{x,y,owner:origin(u),...(raid?{round:raid.round}:{})})
}
function brace(g,a){
  for(const v of g.units){
    if(!ready(g,v)||v.side!=='z'||locked(g,v)||v.biting)continue
    const h=v.haze
    if(h.injured||h.job>MG||h.mode==='rush'||h.mode==='down')continue
    if(distance(v,a.x,a.y)<(h.job===MG?139:71+61*h.style))
      cover(g,v,a.end-g.tick+frames(.38))
  }
}
function shock(g,x,y,radius,seconds,skip){
  for(const v of g.units){
    if(v.uid===skip||!ready(g,v)||v.side!=='z'||locked(g,v))continue
    const h=v.haze
    if(h.injured||h.job===ARMOR)continue
    const d=distance(v,x,y)
    if(d<radius&&(d<radius*.71||h.style<.58||h.job===MG))
      cover(g,v,frames(seconds*(.84+h.style*.5)))
  }
}
function scorch(g,a){
  for(const v of g.units){
    if(onCell(g,v)&&v.x===a.x&&v.y===a.y)burn(g,v,36,a.owner)
    else if(ready(g,v)&&v.haze.job!==FLAME&&distance(v,a.x,a.y)<60)
      wound(g,v,14,null,'fire')
  }
}
function site(g,x,y,round,owner){
  let sites=0,crater=null
  for(const a of g.zones){
    if(a.end<=g.tick)continue
    if(a.kind==='hFire'||a.haze===a.end){
      if(a.x===x&&a.y===y)return
      sites++
    }
    if(a.kind==='crater'&&a.x===x&&a.y===y)crater=a
  }
  if(round==='fuel'||round==='airFire'){
    g.zones.push({kind:'hFire',x,y,owner,at:g.tick,end:g.tick+frames(round==='fuel'?3.8:7.6),next:g.tick+frames(.39),pulses:0})
    return
  }
  // 不覆盖毁灭菇的长坑，重复命中原炮坑也不续期。左三列保留重建区。
  const level=owner?.key==='hazeRadio'?hazeRank(owner):0
  const end=g.tick+frames(level===1?15:level>1?(level-1)*30:5.25)
  if(x<3||sites>=5||crater&&(level||crater.end>=end))return
  if(crater){crater.haze=crater.end=end}
  else g.zones.push({kind:'crater',x,y,end,haze:end})
}
export function stepSites(g){
  for(const a of g.zones){
    if(a.end<=g.tick)continue
    if(a.kind==='hWarn'&&!a.braced&&a.end-g.tick<.438*Hz){
      a.braced=true
      brace(g,a)
    }else if(a.kind==='hFire'&&a.next<=g.tick){
      scorch(g,a)
      a.next=a.at+frames(.39+.56*++a.pulses)
    }
  }
}
export function explode(g,x,y,round,owner){
  const air=round==='air'||round==='airFire'
  if(air&&umbrellaBlock(g,x,y))return
  const [main,fringe]=POWER[round],shell=air||round==='field'
  const pack=round==='pack',large=pack&&hazeRank(owner)>=2
  emit(g,'hBoom',x,y,large?{round,large:true}:{round})
  // 十字五格内所有占格植物都受击，含平时被枪口越过的地雷和地刺。
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(!onCell(g,v))continue
    const dx=Math.abs(v.x-x),dy=Math.abs(v.y-y)
    const d=large?Math.max(dx,dy):dx+dy
    if(d>1)continue
    let amount=d===0?main:large?435:fringe
    if(round==='pack'&&d===0){
      // 破障只穿一层。残壳不会向宿主溢伤，棋子盾、冰壳、路灯花仍正常结算。
      if(v.shell>0)amount=v.shell
      else if(v.key==='nut'||v.key==='guardnut'||v.key==='tall'||v.key==='pumpkin')amount=CARDS.nut.hp
    }
    wound(g,v,amount,'z','blast',owner)
  }
  for(let i=0,n=g.units.length;i<n;i++){
    const v=g.units[i]
    if(!ready(g,v)||pack&&v.uid===owner?.uid)continue
    const h=v.haze,d=distance(v,x,y)
    // 误伤只查询本战役受训士兵，双方都算。普通僵尸不会凭空转成军队成员。
    if(d<(air?104:81))wound(g,v,air?(d<65?207:87):112,null,'blast')
    if(v.hp<=0||v.side!=='z'||h.injured||h.job!==LINE&&h.job!==RIFLE)continue
    const floor=deathHP(v)
    if(d<69||d<(shell?149:105)&&v.hp-floor<.46*(bodyMax(v)-floor)){
      release(g,v,0);h.injured=true
    }
  }
  shock(g,x,y,shell?184:119,1.98,pack?owner?.uid:undefined)
  if(round!=='pack')site(g,x,y,round,owner)
}
export function hazeDeath(g,v,kind){
  const h=v.haze
  if(!h||v.side!=='z'||v.echo)return
  if(h.job===LINE)lineSupply(g,v)
  if(h.job===PACK&&hazeRank(v)===4&&!h.fuse&&!v.line){
    // Resolve through the existing queue to avoid recursive chain explosions.
    h.fuse=true
    job(g,'hazePackDeath',1,{x:cap(Math.round(v.x),0,COLS-1),y:v.y,owner:origin(v)})
  }
  if(kind==='hazeRoll')return
  if(h.mode==='drop')emit(g,'hSignal',v.x,v.y,{key:v.key,uid:v.uid,cue:'fold',left:h.left,duration:h.duration,style:h.style})
  if(h.job===OFFICER&&h.mode==='call'){
    cue(g,v,'shock')
    shock(g,v.x,v.y,170,1.3)
  }
  // 冻结中的油罐、被履带卷入的伤员和已被策反的喷火兵不会殉爆。
  // 破裂后滞留 .384 秒引信，不能沿当前 units 的遍历深度递归爆炸。
  if(h.job===FLAME&&!(v.stun>g.tick&&v.frozenUntil>g.tick)&&v.x<COLS+.1)
    job(g,'hazeFuel',frames(.384),{x:cap(Math.round(v.x),0,COLS-1),y:v.y,owner:origin(v)})
}
export function hazeJob(g,a){
  if(a.kind==='hazeRaid'){
    // 电台已报过此格时，信号筒落在同路最近的空闲航点。不要重叠两个预告。
    for(let dx=0;dx<FRONT-2;dx++){
      const left=a.x-dx,right=a.x+dx
      if(left>=2&&!reserved(g,left,a.y)){queue(g,a,left,a.y,false,a);break}
      if(dx&&right<FRONT&&!reserved(g,right,a.y)){queue(g,a,right,a.y,false,a);break}
    }
  }
  else if(a.kind==='hazeShell')explode(g,a.x,a.y,a.round||'field',a.owner)
  else if(a.kind==='hazeFuel')explode(g,a.x,a.y,'fuel',a.owner)
  else if(a.kind==='hazePackDeath')explode(g,a.x,a.y,'pack',a.owner)
  else return false
  return true
}
