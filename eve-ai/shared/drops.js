// 触控版以 1/100 秒计时，房间每 5 个原生时步结算一次。
// 只在对局快照保留整数时钟，抛物线、飞回曲线可在客户端按任意帧率采样。
import {TICK_RATE as HZ} from './cards.js'
import {emit} from './field.js'
import {boost,supplySpeed} from './overtime.js'
export const CS=100/HZ, AUTO=80, GRAVITY=.09, RETURN=.952381
// 单位均为百分之一秒。按同一组随机数生成两方资源，早期天降额外间隔在第 20 轮归零。
export const CROP_FIRST=[700,1300], CROP_NEXT=[2850,3000]
export const skyRange=n=>{
  const low=Math.min(950,425+n*10)+Math.max(0,160-8*n)
  return [low,low+(n===0?275:274)]
}
const dest=side=>side==='p'?15:760
// 天降、生产、粒子初速度各自独立。对手无法通过攻击或操作改变我方下次产出。
function roll(g,stream,n){
  let v=(g.seed^Math.imul(stream+1,0x9e3779b1)^Math.imul(n+1,0x85ebca6b))>>>0
  v=Math.imul(v^(v>>>16),0x7feb352d)
  v=Math.imul(v^(v>>>15),0x846ca68b)
  return ((v^(v>>>16))>>>0)/4294967296
}
export const incomeRate=(g,side)=>g.spar&&g.spar.bot===side?g.spar.income/100:1
export function productionDelay(g,u,first=false){
  if(!u.cropSlot)u.cropSlot=(g[u.side].farmSerial=(g[u.side].farmSerial||0)+1)
  u.cropAt=Math.max(g.tick,g.start,u.born)
  const n=u.cropCount||0
  u.cropCount=n+1
  const q=roll(g,120+u.cropSlot,n)
  // 同序号的两方生产者配对抽样。记录舍入余量，不让多轮产出逐次推迟。
  const [low,high]=first?CROP_FIRST:CROP_NEXT
  const cs=Math.floor((low+Math.floor(q*(high-low+1)))/(boost(g)*incomeRate(g,u.side)))-(u.cropOffset||0)
  const dt=Math.ceil(cs/CS)
  u.cropOffset=dt*CS-cs
  return dt
}
export function plantFarm(g,u){
  u.cd=Math.max(u.born,g.start)+productionDelay(g,u,true)
}
export function harvest(g,u){
  if(g.tick<u.cd||u.echo)return
  // Sunflower and gravestone share the same production route. Bonus is
  // credited on the next crop, not on the one which raised the counter.
  drop(g,u.side,(u.level>=2?50:25)+(u.cropBonus||0),u.x,u.y,u.uid,-(u.cropOffset||0))
  if(u.level>=3)u.cropBonus=Math.min(100,(u.cropBonus||0)+15)
  u.cd=g.tick+productionDelay(g,u)
}
function interval(g,n){
  const [low,high]=skyRange(n)
  const cs=low+Math.floor((high-low+1)*roll(g,3,n))
  return Math.floor(cs/supplySpeed(g))
}
export function initSky(g){
  g.skyAt=g.start*CS
  g.skyCount=0
  g.skyCS=g.start*CS+interval(g,0)
  if(g.spar?.income<100){
    g.botSkyAt=g.skyAt;g.botSkyCount=0
    g.botSkyCS=g.skyAt+Math.ceil(interval(g,0)/incomeRate(g,g.spar.bot))
  }
  for(const s of [g.p,g.z])s.transit=0
}
// 与原版可支付金额相同，收集中也可使用。面板只显示已经抵达计数器的金额。
export function balance(s){return Math.max(0,s.money-(s.transit||0))}
export function drop(g,side,amount,x,y,source=0,offsetCS=0) {
  if(!(amount>0)||!Number.isFinite(x)||!Number.isFinite(y))return
  const list=g.drops??=[]
  const id=g.dropId=(g.dropId||0)+1
  const t=g.tick*CS+offsetCS
  // 天降的 x、y 是触控版逻辑像素。场上生产者以格坐标调用，换算到格左上。
  const ax=source?40+80*x:x,ay=source?80+100*y:y
  const vx=source?-.4+roll(g,93,id)*.8:0
  const vy=source?-1.7-roll(g,94,id)*1.7:.67
  const h=source?15+Math.floor(20*roll(g,95,id)):300+Math.floor(250*roll(g,95,id))-ay
  const v=vy-.5*GRAVITY
  const land=source?Math.ceil((Math.sqrt(v*v+2*GRAVITY*h)-v)/GRAVITY):Math.ceil(h/vy)
  const a={id,t,side,amount,source,ax,ay,vx,vy,h,land}
  const p=locationOf(a,(t+AUTO)/CS)
  a.fx=p.x;a.fy=p.y
  const distance=Math.hypot(p.x-dest(side),p.y)
  a.fly=t+AUTO
  a.end=a.fly+Math.max(1,2+Math.floor(Math.log(8/Math.max(1,distance))/Math.log(RETURN)))
  list.push(a)
  return a
}
export function locationOf(a,tick) {
  const age=Math.max(0,tick*CS-a.t)
  if(age>=AUTO&&a.fx!==undefined){
    const r=RETURN**(age-AUTO),x=dest(a.side)
    return {x:x+(a.fx-x)*r,y:a.fy*r}
  }
  const x=Math.max(0,Math.min(760,a.ax+a.vx*Math.min(age,a.land-1)))
  const dy=age>=a.land?a.h:a.vy*age+(a.source?.5*GRAVITY*age*(age-1):0)
  return {x,y:a.ay+dy}
}
export function skyAndExpiry(g) {
  const now=g.tick*CS
  if(!g.skyCS)initSky(g)
  const slow=g.spar?.income<100?g.spar.bot:''
  while(g.skyCS<=now){
    g.skyAt=g.skyCS
    const delta=g.skyCS-now
    const n=++g.skyCount
    g.skyCS+=interval(g,n)
    for(let i=0;i<(g.sudden?2:1);i++){
      const k=2*n+i
      if(slow!=='p')drop(g,'p',25,100+Math.floor(400*roll(g,10,k)),60,0,delta)
      if(slow!=='z')drop(g,'z',25,500+Math.floor(300*roll(g,11,k)),60,0,delta)
    }
  }
  // Draw the identical series at a slower pace, keeping drop amounts intact.
  while(slow&&g.botSkyCS<=now){
    g.botSkyAt=g.botSkyCS
    const delta=g.botSkyCS-now
    const n=++g.botSkyCount
    g.botSkyCS+=Math.ceil(interval(g,n)/incomeRate(g,slow))
    for(let i=0;i<(g.sudden?2:1);i++){
      const k=2*n+i
      const x=slow==='p'?100+Math.floor(400*roll(g,10,k)):500+Math.floor(300*roll(g,11,k))
      drop(g,slow,25,x,60,0,delta)
    }
  }
  const list=g.drops
  for(let i=list.length-1;i>=0;i--){
    const a=list[i]
    if(now<a.fly)continue
    const s=g[a.side]
    if(!a.collecting){
      a.collecting=true
      s.money+=a.amount
      s.transit+=a.amount
      s.stat.earned+=a.amount
    }
    if(now<a.end)continue
    s.transit-=a.amount
    emit(g,'income',-1,-1,{side:a.side,amount:a.amount,id:a.id})
    list.splice(i,1)
  }
}
