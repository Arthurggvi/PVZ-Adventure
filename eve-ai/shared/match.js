// 同一套固定步进同时在房间、浏览器和离线平衡模拟中运行。所有时间均为整数帧。
import {BASE, TICK_RATE, others, TARGET_HP, ROWS, HAND_SIZE, slots} from './cards.js'
import {reserves} from './pace.js'
import {setupField, play, step, result} from './battle.js'
import {BANS_PER_ROUND, banCount, banRound, banError, pickError, recommend, recommendBan} from './draft.js'
import {dealTarot} from './tarot.js'
export {banError, pickError, recommend, recommendBan}
// TV Touch 启用选牌计时时使用的轮次上限。确认后立即交棒。
export const PICK_SECONDS=45, BAN_SECONDS=30
export const TAROT_SECONDS=20, SHOW_SECONDS=1.8, WORLD_SECONDS=45
const PICK_TIME = PICK_SECONDS*TICK_RATE, BAN_TIME = BAN_SECONDS*TICK_RATE
const COUNTDOWN = 4*TICK_RATE

function participant(side) {
  return {
    deck:[BASE[side]], bans:[], money:0, cd:{}, chosen:-1, ability:0, cast:null,
    tarot:'', offers:[], reserve:[], levels:{},
    stat:{spent:0,earned:0,plays:0,kills:0,steps:0,broken:0,damage:0,byCard:{}}
  }
}

export function createMatch(seed=1,{fixed=false,legacyDraft=false,tarot=true,privateSeed}={}) {
  const raw=typeof seed==='string'?seed:JSON.stringify(seed)
  let rng=0
  for(const letter of raw) rng=(Math.imul(rng,31)+letter.charCodeAt(0))>>>0
  const g={
    seed:rng, rng:rng||1, tick:0, start:0, phase:'draft', turn:'z', until:fixed?PICK_TIME:BAN_TIME,
    handSize:fixed||legacyDraft?6:HAND_SIZE,
    draftAction:fixed?'pick':'ban', bansPerRound:fixed?0:legacyDraft?1:BANS_PER_ROUND,
    winner:null, reason:'', p:participant('p'), z:participant('z'),
    drops:[], dropId:0, units:[], shots:[], zones:[], jobs:[], events:[], uid:0, eid:0,
    targets:Array(ROWS).fill(TARGET_HP), carts:Array(ROWS).fill(1), sudden:false
  }
  if(!fixed&&!legacyDraft)g.guard=reserves()
  if(tarot&&!fixed&&!legacyDraft){
    g.phase='tarot';g.turn='';g.until=TAROT_SECONDS*TICK_RATE
    dealTarot(g,privateSeed??raw)
  }
  return g
}

function draw(g,side,id){
  if(g[side].tarot)return '已锁定'
  if(!g[side].offers.includes(id))return '请选择一张塔罗'
  g[side].tarot=id
  if(g.p.tarot&&g.z.tarot)g.until=g.tick+SHOW_SECONDS*TICK_RATE
  return ''
}

// 私选由房间仲裁。客户端只收到了己方手牌，不能在倒计时归零时猜测对方。
function reveal(g){
  if(!g.p.tarot||!g.z.tarot){
    if(!g.p.offers.length||!g.z.offers.length)return false
    for(const side of ['p','z'])if(!g[side].tarot)draw(g,side,g[side].offers[0])
  }else{
    g.p.offers=[];g.z.offers=[]
    g.phase='draft';g.turn=initialBan(g);g.until=g.tick+BAN_TIME
  }
  return true
}

function commitWorld(g){
  for(const team of [g.p,g.z]){
    if(team.tarot==='world'&&team.reserve.length<3)return
  }
  for(const team of [g.p,g.z]){
    team.deck.push(...team.reserve);team.reserve=[]
  }
  g.draftAction='pick';g.turn='z';g.until=g.tick+PICK_TIME
}
function reserve(g,side,cmd){
  const team=g[side], ids=cmd.kind==='world'?cmd.ids:cmd.kind==='pick'?[cmd.id]:null
  if(team.tarot!=='world'||team.reserve.length===3)return '请等对方'
  if(!Array.isArray(ids)||!ids.length||ids.length+team.reserve.length>3)return '请选择抢选牌'
  const saved=team.reserve.length
  for(const id of ids){
    const why=pickError(g,side,id)
    if(why){team.reserve.length=saved;return why}
    team.reserve.push(id)
  }
  commitWorld(g)
  return ''
}
function fillWorld(g){
  for(const side of ['p','z']){
    const team=g[side]
    if(team.tarot!=='world')continue
    while(team.reserve.length<3){
      const id=recommend(g,side)
      if(!id)return false
      team.reserve.push(id)
    }
  }
  commitWorld(g)
  return true
}

// 开局和双方各亮三张后进入禁牌。每轮均由僵尸先手，双方交替完成整轮。
const initialBan=g=>banCount(g,'p',1)?'z':'p'
function ban(g,side,id) {
  const why=banError(g,side,id)
  if(why)return why
  g[others(side)].bans.push(id)
  const round=banRound(g)
  const next=[others(side),side].find(s=>g[others(s)].bans.length<banCount(g,others(s),round))
  if(next){
    g.turn=next;g.until=g.tick+BAN_TIME
  }else if(round===1&&(g.p.tarot==='world'||g.z.tarot==='world')){
    g.draftAction='world';g.turn='';g.until=g.tick+WORLD_SECONDS*TICK_RATE
  }else{
    g.draftAction='pick';g.turn='z';g.until=g.tick+PICK_TIME
  }
  return ''
}

function choose(g,side,id){
  const why=pickError(g,side,id)
  if(why)return why
  g[side].deck.push(id)
  if(g.p.deck.length===slots(g,'p') && g.z.deck.length===slots(g,'z')){
    g.phase='ready'
    g.turn=''
    g.start=g.until=g.tick+COUNTDOWN
    setupField(g)
  }else if(g.bansPerRound!==0&&g.p.bans.length===banCount(g,'p',1)&&g.z.bans.length===banCount(g,'z',1)&&
    g.p.deck.length===(g.p.tarot==='world'?7:4)&&g.z.deck.length===(g.z.tarot==='world'?7:4)){
    g.turn=initialBan(g);g.draftAction='ban';g.until=g.tick+BAN_TIME
  }else{
    g.turn=others(side)
    g.until=g.tick+PICK_TIME
  }
  return ''
}

export function act(g,side,cmd) {
  if(side!=='p'&&side!=='z')return '观战中'
  if(!cmd||typeof cmd!=='object'||Array.isArray(cmd))return '操作无效'
  if(g.phase==='tarot'){
    if(cmd.until!==undefined&&cmd.until!==g.until)return '轮次已变化'
    return cmd.kind==='tarot'?draw(g,side,cmd.id):'请先抽牌'
  }
  if(g.phase==='draft'){
    if(cmd.until!==undefined&&cmd.until!==g.until)return '轮次已变化'
    if(g.draftAction==='world')return reserve(g,side,cmd)
    if(side!==g.turn)return '请等对方'
    if(g.draftAction==='ban')return cmd.kind==='ban'?ban(g,side,cmd.id):'请先禁用'
    if(cmd.kind!=='pick')return '请先选牌'
    return choose(g,side,cmd.id)
  }
  if(g.phase!=='battle')return g.phase==='over'?'本局已结束':'等待开战'
  return play(g,side,cmd)
}

export function advance(g,ticks=1) {
  if(!Number.isInteger(ticks)||ticks<=0)return
  const end=g.tick+ticks
  while(g.phase!=='over'&&g.tick<end){
    if(g.phase==='draft'||g.phase==='ready'||g.phase==='tarot'){
      g.tick=Math.min(end,g.until)
      if(g.tick<g.until)return
      if(g.phase==='tarot'){
        if(!reveal(g))return
      }else if(g.phase==='draft'){
        if(g.draftAction==='ban')ban(g,g.turn,recommendBan(g,g.turn))
        else if(g.draftAction==='world'){
          if(g.masked||!fillWorld(g))return
        }
        else choose(g,g.turn,recommend(g,g.turn))
      }
      else{g.phase='battle';g.until=0}
    }else{
      g.tick++
      step(g)
    }
  }
}

export {result}
