import { CARDS, PICKS, DEFAULTS, HAND_SIZE, slots, others } from './cards.js'

// 仅指实际效果明确的交互。每对 [优势方, 被针对方] 会同时参与选卡提示和超时建议。
const edges={
  nut:'fusion',
  guardnut:'fusion hazeMG hazeRifle',
  tall:'pole neonpole pogo coaster ski balloon fusion',
  split:'digger',
  umbrella:'bungee flyer catapult hazeFlag',
  blover:'balloon neonballoon rocketimp imp football',
  pumpkin:'digger imp paper',
  plantern:'giant atlas neongiant hazeRadio',
  cactus:'balloon neonballoon',
  rock:'catapult icecar',
  winter:'dancer neondancer flag door ladder',
  gloom:'dancer neondancer door ladder clockdoor',
  pepperpult:'dancer flag door ladder',
  apple:'balloon door dancer ladder',
  magnet:'bucket door football ladder pogo coaster jack parcel clockdoor digger clockbucket bull punch',
  spike:'icecar catapult',
  snow:'explorer allstar imp frostimp football hazeLine hazePack hazeOfficer',
  magic:'digger imp',
  pea:'imp',
  repeat:'imp hazeLine hazeOfficer',
  freeze:'explorer dancer',
  cabbage:'door clockdoor ladder paper',
  melon:'door dancer clockdoor ladder flag',
  corn:'ladder door clockdoor paper',
  fume:'door clockdoor ladder',
  reed:'dancer imp',
  boom:'dancer flag',
  snap:'imp dancer flag',
  electric:'dancer flag hazeFlag',
  squash:'football door bucket clockdoor neonpaper',
  hypno:'football bucket door ladder clockdoor',
  bite:'bucket door clockdoor icecar pogo coaster hazeArmor',
  garlic:'bucket door',
  cherry:'dancer mushroom hazeFlag neonpaper',
  pepper:'icecar neonpaper',
  doom:'neonpaper flag dancer',
  mine:'hazeMG hazeFlame neonpaper',
  sap:'hazePack',
  citron:'hazeLine hazeRifle hazeOfficer',
  gravebuster:'grave',
  hazePack:'nut tall pumpkin',
  hazeRadio:'gatling apple winter',
  ladder:'tall nut pumpkin',
  explorer:'nut tall garlic',
  giant:'tall nut hypno garlic bite',
  caveman:'nut garlic',
  icecar:'tall nut hypno garlic snow freeze',
  catapult:'tall nut hypno bite',
  pole:'nut',
  neonpole:'nut',
  pogo:'nut mine garlic',
  coaster:'nut mine garlic',
  door:'pea repeat torch snow',
  clockdoor:'pea repeat torch snow',
  bungee:'gravebuster three melon citron electric magnet',
  cone:'magnet',
  mushroom:'magnet',
  balloon:'nut spike mine squash garlic',
  neonballoon:'nut tall spike mine squash garlic',
  flyer:'three melon apple citron electric magnet',
  atlas:'tall nut hypno garlic bite',
  neongiant:'tall nut hypno garlic bite',
  digger:'pea repeat torch',
  regulator:'gatling repeat pea',
  clockbucket:'pea repeat',
  fusion:'freeze snow',
  statue:'scaredy pea',
  loom:'tall nut freeze snow hypno thyme bite',
  hazeMG:'pea repeat',
  hazeFlame:'nut tall',
  hazeArmor:'nut tall',
  hazeFlag:'nut tall'
}
export const counters=Object.fromEntries(Object.entries(edges).map(([k,v])=>[k,v.split(' ').flatMap(x=>x==='nut'?['nut','guardnut']:[x])]))
export function relation(id,other){
  return counters[id]?.includes(other)?1:counters[other]?.includes(id)?-1:0
}
export const canLead=k=>!!(k!=='star'&&CARDS[k]?.line&&CARDS[k].cost<=100)
export function partners(id) {
  const d=CARDS[id]
  if(!d)return []
  const a=d.requires?[d.requires]:[]
  if(d.mushroom)a.push('coffee')
  if(id==='bobsled')a.push('icecar')
  return a
}
export function dependencies(list) {
  return [...new Set(list.flatMap(partners))].filter(k=>!list.includes(k))
}
const selection=(g,side)=>g.draftAction==='world'?g[side].deck.concat(g[side].reserve||[]):g[side].deck
export function pickError(g,side,id){
  if(!PICKS[side]?.includes(id))return '没有这张牌'
  const pool=g[side],list=selection(g,side)
  if(g.draftAction==='world'&&(pool.tarot!=='world'||pool.reserve?.length>=3))return '请等对方'
  if(pool.bans.includes(id))return '已被禁用'
  if(list.includes(id))return '已锁定'
  if(list.length>=slots(g,side))return '阵容已满'
  if(CARDS[id].requires&&!list.includes(CARDS[id].requires))return '先选'+CARDS[CARDS[id].requires].name
  return ''
}
// 每轮双方各禁两张。旧房间快照尚无 bansPerRound，按原先每轮各禁一张续完。
export const BANS_PER_ROUND=2
// Ban quotas count cards removed from the target's pool. An odd extra ban
// belongs to the opening round. Standard rooms never receive spar settings.
export function banCount(g,target,round=2){
  const total=g.spar?(g.spar.bot===target?g.spar.bans:g.spar.aiBans):2*(g.bansPerRound??1)
  return round===1?Math.ceil(total/2):total
}
export const banRound=g=>['p','z'].every(s=>g[s].deck.length>=(g[s].tarot==='world'?7:4))?2:1
export const DRAFT_ACTIONS=2*(HAND_SIZE-1+2*BANS_PER_ROUND)
export function banError(g,side,id) {
  const foe=others(side), team=g[foe]
  if(!PICKS[foe]?.includes(id))return '只能禁用对方的牌'
  if(id==='coffee')return '咖啡豆受保护'
  if(team.bans.includes(id))return '已禁用'
  if(team.deck.includes(id))return '对方已锁定'
  if(team.bans.length>=banCount(g,foe,banRound(g)))return '禁用已结束'
  return ''
}
// 仅作预选。落子仍由玩家确认，玩家可无条件保留战术性睡菇等非常规组合。
// 触控版 SeedChooserScreen 的对局意图优先于静态推荐牌序。
export function recommend(g,side){
  const list=selection(g,side), foe=g[others(side)].deck
  const candidates=dependencies(list)
  const enemy=(...ks)=>foe.some(k=>ks.includes(k))
  const has=(...ks)=>list.some(k=>ks.includes(k))
  const offer=(...ks)=>candidates.push(...ks)
  if(side==='p'){
    if(has('coffee')&&!list.some(k=>CARDS[k].mushroom))offer('scaredy','fume','freeze','doom')
    if(!list.some(k=>CARDS[k].line)){
      if(enemy('digger'))offer('magic','split')
      if(enemy('door','clockdoor','paper','neonpaper','catapult','ladder'))offer('cabbage','corn','magic')
      if(enemy('balloon','neonballoon'))offer('cactus','cabbage','corn')
      if(enemy('imp','football','frostimp'))offer('snow','pea','corn')
      if(enemy('giant','neongiant','atlas','loom','hazeArmor'))offer('citron','melon','repeat')
      offer('corn','cabbage','pea','magic')
    }
    if(list.length<slots(g,side)-1&&!list.some(k=>canLead(k)&&!CARDS[k].mushroom))offer('corn','cabbage','pea','magic')
    if(enemy('hazeFlag')&&!has('electric','cherry'))offer('cherry','electric')
    if(enemy('hazeArmor','hazeMG','hazeFlame')&&!has('mine'))offer('mine')
    if(enemy('hazePack','hazeLine','hazeOfficer')&&!has('snow'))offer('snow')
    if(enemy('giant','atlas','neongiant','hazeRadio')&&has('apple','electric','citron','gatling'))offer('plantern')
    if(enemy('loom')&&!has('mine','squash','citron'))offer('mine','citron','squash')
    if(enemy('icecar','catapult','bobsled'))offer('spike')
    if(enemy('digger')&&!has('magic','split'))offer('magic','split','mine')
    if(foe.some(k=>CARDS[k].air)&&!list.some(k=>CARDS[k].antiAir))offer('blover','cactus','apple','electric')
    if(enemy('catapult','bungee','flyer','hazeFlag'))offer('umbrella')
    if(enemy('digger','imp')&&has('apple','electric','three','melon'))offer('pumpkin')
    if(foe.some(k=>CARDS[k].leap))offer('tall')
    if(!list.some(k=>CARDS[k].wall))offer('nut','tall')
    if(enemy('dancer','neondancer','flag'))offer('pepper','snap')
    if(foe.filter(k=>CARDS[k].metal).length>=2&&!has('magnet')&&(list.length<slots(g,side)-1||has('coffee')))offer('magnet')
    if(!has('pepper','cherry','squash','mine'))offer('pepper','squash','cherry')
    if(!has('magic','split'))offer('magic','cabbage')
    offer('bloom','repeat','snow')
  }else{
    if(!list.some(canLead))offer('basic','paper','cone','imp')
    if(enemy('electric','melon','apple','three','citron')&&!enemy('umbrella'))offer('bungee','flyer')
    if(enemy('coffee')&&enemy('scaredy'))offer('pole','digger')
    if(enemy('tall','nut','guardnut'))offer('ladder','explorer')
    if(enemy('magnet'))offer('cone','mushroom')
    if(enemy('repeat','torch','pea')&&!enemy('cabbage','corn'))offer('door')
    if(!has('imp','paper','pole'))offer('imp','paper','pole')
    if(!has('football','dancer','bucket','giant'))offer('football','bucket','dancer')
    if(!enemy('magic','split','mine'))offer('digger')
    if(!enemy('spike','rock'))offer('icecar')
    offer('giant','pole','jack','cone')
  }
  return [...candidates,...DEFAULTS[side],...PICKS[side]].find(k=>!pickError(g,side,k)&&
     (!CARDS[k].mushroom||list.includes('coffee')||list.length<slots(g,side)-1))
}
export function recommendBan(g,side){
  const foe=others(side),choices=PICKS[foe].filter(id=>!banError(g,side,id))
  const priority=foe==='p'?['corn','bloom','electric','pepper','scaredy','cabbage']:['imp','bungee','paper','digger','icecar','pole']
  function pressure(id){
    const i=priority.indexOf(id)
    const own=g[side].deck.slice(1),visible=g[foe].deck
    const targets=own.filter(k=>relation(id,k)===1).length
    let extra=dependencies(visible).includes(id)?36:0
    if(CARDS[id].requires&&!visible.includes(CARDS[id].requires))extra-=16
    if(id==='scaredy'&&visible.includes('coffee'))extra+=20
    if(id==='bloom'&&visible.some(k=>['electric','magic','apple'].includes(k)))extra+=8
    if(id==='digger'&&own.some(k=>CARDS[k].line)&&!own.some(k=>['mine','split','magic'].includes(k)))extra+=9
    return targets*21+extra+(i<0?0:priority.length-i)
  }
  return choices.sort((a,b)=>pressure(b)-pressure(a))[0]
}
