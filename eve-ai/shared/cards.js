import {registerPlants} from './plant-cards.js'
import {registerZombies,registerMinions} from './zombie-cards.js'
import {hasTouchClips} from './touch-clips.js'
import {applyTouch} from './touch.js'
// 除冷却为秒、移速为格/秒外，生命伤害按冒险版血量单位记录。无星级，无饰品。
const catalog = Object.create(null)
function add(side,id,name,cost,cd,hp,brief,options={}) {
  catalog[id] = {id,side,name,cost,cd,hp,brief,...options}
}
const plant = (...args)=>add('p',...args)
const zombie = (id,name,cost,cd,hp,speed,brief,opts={})=>add('z',id,name,cost,cd,hp,brief,{speed,...opts})
// line 标记可直接攻击远处旗靶的植物，以及可用来确保草坪推进的僵尸。
registerPlants(plant)
registerZombies(zombie)
applyTouch(catalog)
export const CARDS = catalog
export const PICKS = Object.fromEntries(['p','z'].map(s=>[s,Object.keys(catalog).filter(k=>catalog[k].side===s && !catalog[k].economy && (!catalog[k].touchArt||hasTouchClips(k)))]))
// 以下只由对应卡牌的技能产生。
registerMinions(zombie)
export const BASE = {p:'sun',z:'grave'}
export const DEFAULTS = {p:['pea','nut','repeat','squash','reed'],z:['basic','cone','pole','bucket','football']}
export const HAND_SIZE=7, START_FUNDS=100
// 已经在选牌的旧快照仍按六槽结算。
export const slots=(g,side)=>(g.handSize??6)+(g[side]?.tarot==='world'?3:0)
export const TICK_RATE = 20, ROWS=5, COLS=9, FRONT=6
export const SUDDEN = 540*TICK_RATE
export const GOAL=3, TARGET_HP=1750

// 车毁后的炮手和翻车后的雪橇队恢复步行判定。
export const vehicle=u=>!!CARDS[u.key].vehicle&&!(u.key==='punch'&&!u.embedded||u.key==='bobsled'&&!u.armor)
export const others = s=>s==='p'?'z':'p'
