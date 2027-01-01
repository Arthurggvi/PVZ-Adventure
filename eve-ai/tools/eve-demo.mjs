// 从实际在线入口的依赖启动，不依赖站点、房间或本机的服务配置。
import fs from 'node:fs'
import {createHash} from 'node:crypto'
import assert from 'node:assert/strict'
import {engine,begin,roll} from './eve-lab.mjs'
import {replay} from './eve-audit.mjs'
import {lineup,fields} from '../solo/features.js'
import {inspect} from '../solo/board.js'
const e=await engine(null)
const read=f=>fs.readFileSync(f,'utf8').replaceAll('\r\n','\n')
const sum=(dir,prefix='',tail='')=>{
  const h=createHash('sha256').update(prefix)
  for(const k of fs.readdirSync(dir).filter(k=>k.endsWith('.js')&&k!=='version.js').sort()){
    h.update(k+'\0').update(read(dir+'/'+k))
  }
  return h.update(tail).digest('hex').slice(0,16)
}
assert.equal(sum('shared'),e.RULE_VERSION,'规则源文件与发布版本不符')
assert.equal(sum('solo',e.RULE_VERSION,read('client/opponent.js')),e.AI_VERSION,'策略源文件与发布版本不符')
console.log('规则',e.RULE_VERSION,'伊芙',e.AI_VERSION,'起手',e.START_FUNDS,'太阳折扣',e.SUN_DISCOUNT)
if(!process.argv.includes('--check')){
  const seed=Number(process.argv[2]||22700000)
  assert(Number.isSafeInteger(seed)&&seed>0&&seed<1e9,'开局编号应为小于十亿的正整数')
  const d=roll(e,seed,0,{brief:true})
  for(const [s,name] of [['p','植物'],['z','僵尸']]){
    const names=list=>list.map(k=>e.CARDS[k].name).join('、')
    console.log(name,d['t'+s],names(d['d'+s]))
  }
  console.log('开局',seed,'操作数',d.moves.length,'用时',d.time,'秒')
  if(d.err.length||!d.w){
    console.log('该局有被拒绝的操作或到达模拟时限，跳过训练验收。',d.err.length)
    process.exitCode=2
  }else{
    replay(e,begin(e,seed,0),d,{lineup,fields,inspect})
    console.log(d.w==='p'?'植物胜':'僵尸胜','逐帧重放通过')
  }
}
