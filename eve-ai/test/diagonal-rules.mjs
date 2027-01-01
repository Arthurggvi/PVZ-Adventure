import test from 'node:test'
import A from 'node:assert/strict'
import {createMatch,act,advance} from '../shared/match.js'
import {setupField} from '../shared/battle.js'
import {summoned} from '../shared/field.js'
import {ROWS,COLS,TICK_RATE as H} from '../shared/cards.js'
import {BISHOP,KNIGHT,TALENTS,bishopRay,bishopHits,knightRing,canBind,movesFor,useStar} from '../shared/chess.js'
import {pack,unpack,unpackRoom} from '../solo/tape.js'

function arena(){
 const g=createMatch('reflection-14',{tarot:false})
 g.p.deck.push('pea','nut','tall')
 g.z.deck.push('basic','cone','bucket')
 setupField(g);g.phase='battle';g.units=[];g.tick=g.star.next
 useStar(g);g.star.face=[BISHOP,KNIGHT,4]
 return g
}
const cast=(g,u,x,y,sign=BISHOP)=>act(g,u.side,{kind:'skill',wave:g.star.wave,sign,uid:u.uid,x,y})
const settle=g=>{g.tick+=TALENTS[BISHOP].wind;useStar(g)}

test('全部 45 格 · 每条合法落点射线与逐格命中相同，不回头、不反弹第二次',()=>{
 const board=Array.from({length:ROWS*COLS},(_,i)=>({x:i%COLS,y:Math.floor(i/COLS)}))
 let paths=0
 for(const a of board)for(const b of board){
  const dx=b.x-a.x,dy=b.y-a.y
  const beam=bishopRay(a.x,a.y,b.x,b.y)
  if(!dx||Math.abs(dx)!==Math.abs(dy)){A.deepEqual(beam,[]);continue}
  paths++
  const expected=board.filter(p=> (p.x-b.x)*dx>0 && (p.x-b.x)*dy===-(p.y-b.y)*dx)
    .sort((v,w)=>Math.sign(dx)*(v.x-w.x))
  A.deepEqual(beam,expected)
  for(const v of board){
   for(const shift of [-.46,0,.46]){
    A.equal(bishopHits(a.x+.3,a.y,b.x,b.y,v.x+shift,v.y),expected.includes(v))
   }
  }
 }
 A.equal(paths,280)
})
test('同帧交叉 · 互相射中对方的新落点，指令先后不影响结果',()=>{
 for(const order of [0,1]){
  const g=arena(),p=summoned(g,'pea',1,3),z=summoned(g,'bucket',6,0)
  const ops=[()=>cast(g,p,3,1),()=>cast(g,z,4,2)]
  A.equal(ops[order](),'');A.equal(ops[1-order](),'')
  const again=JSON.parse(JSON.stringify(g))
  settle(g);settle(again)
  A.deepEqual([p.x,p.y,z.x,z.y],[3,1,4,2])
  A.equal(p.stun,g.tick+H*8);A.equal(z.stun,p.stun)
  A.equal(JSON.stringify(again),JSON.stringify(g))
 }
})
test('同帧争点、起手后被堵、施法中失去单位都不凭空触发命中',()=>{
 const g=arena(),p=summoned(g,'pea',1,1),z=summoned(g,'bucket',5,1)
 A.equal(cast(g,z,3,3),'');A.equal(cast(g,p,3,3),'')
 settle(g)
 A.deepEqual([p.x,p.y,z.x,z.y],[1,1,5,1])
 A.ok(!g.prism?.length);A.ok(g.events.some(e=>e.kind==='contest'))
 for(const mode of ['between','destination','death','stun']){
  const q=arena(),a=summoned(q,'pea',1,2),v=summoned(q,'cone',4,1)
  A.equal(cast(q,a,3,0),'')
  if(mode==='between')summoned(q,'nut',2,1)
  if(mode==='destination')summoned(q,'basic',3,0)
  if(mode==='death')a.hp=0
  if(mode==='stun')a.stun=q.tick+H*2
  settle(q)
  A.equal(a.x,1);A.ok(!(v.stun>q.tick));A.ok(!q.prism?.length)
  A.ok(q.events.some(e=>e.kind==='denied'))
 }
})
test('走斜线时遵守棋路和阵线，抵达水平尽头只能移动，不能反向补射',()=>{
 const g=arena(),z=summoned(g,'bucket',6.1,0),p=summoned(g,'pea',2,4)
 A.ok(!movesFor(g,'z',z,BISHOP).some(v=>v.x===2&&v.y===4))
 A.ok(cast(g,z,5,0));A.ok(cast(g,z,9,3))
 A.equal(cast(g,z,8,2),'');settle(g)
 A.deepEqual(g.prism.at(-1).ray,[]);A.deepEqual(g.prism.at(-1).spots,[])
 A.deepEqual([z.x,z.y],[8,2]);A.ok(!(p.stun>g.tick))
 const h=arena(),far=summoned(h,'cone',6.41,4)
 A.equal(cast(h,far,2,0),'');settle(h)
 A.deepEqual(h.prism.at(-1).ray,[[1,1],[0,2]])
})
test('马 · 两阵营一圈八格精确 20 帧，友军、免疫、已有较长控制不受累加影响',()=>{
 for(const side of ['p','z']){
  const g=arena(),plant=side==='p',foe=plant?'bucket':'nut',own=plant?'pea':'basic'
  const u=summoned(g,own,plant?2:6,1),targets=[]
  for(let y=1;y<=3;y++)for(let x=3;x<=5;x++){
    if(x===4&&y===2)continue
    targets.push(summoned(g,foe,x,y))
  }
  const ally=summoned(g,own,4,3),immune=summoned(g,foe,4,1),long=summoned(g,foe,3,2)
  const drained=summoned(g,foe,4,1)
  immune.inv=g.tick+200;long.stun=g.tick+200;drained.hardLeft=.5
  A.ok(!canBind(g,drained));A.ok(knightRing(4,2,4.49,1));A.ok(!knightRing(4,2,4.1,2))
  A.equal(cast(g,u,4,2,KNIGHT),'');settle(g)
  for(const v of targets)A.equal(v.stun,g.tick+H)
  A.equal(long.stun,g.tick+200-TALENTS[KNIGHT].wind)
  for(const v of [ally,immune,drained,u])A.ok(!(v.stun>g.tick))
  A.equal(g.prism.at(-1).stunned.length,9)
  A.ok(!g[side].strike);A.ok(!g[side].bindMarks)
 }
})
test('帧指令 · 人机、房间与休眠恢复共用单位和目标格，拒绝旧两点格式',()=>{
 const g=arena(),u=summoned(g,'pea',1,2)
 const cmd={kind:'skill',wave:g.star.wave,sign:BISHOP,uid:u.uid,x:3,y:0}
 const row=pack(g.tick,cmd)
 A.equal(row.length,7)
 A.deepEqual(unpack(row),cmd);A.deepEqual(unpackRoom(row,g),cmd)
 for(const bad of [[...row,1],[g.tick,7,1,1,0,0,4,3],row.slice(0,-1),[...row.slice(0,-1),5]]){
  A.ok(!unpack(bad));A.ok(!unpackRoom(bad,g))
 }
 A.equal(act(g,'p',unpack(row)),'')
 advance(g,4)
 const s={game:JSON.parse(JSON.stringify(g))}
 advance(s.game,TALENTS[BISHOP].wind-4)
 A.deepEqual(s.game.prism.at(-1).ray,[[4,1],[5,2],[6,3],[7,4]])
})
