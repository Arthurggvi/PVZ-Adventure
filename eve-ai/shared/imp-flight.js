// 1.3 imp_throw_plan.gd::sample。横向位移和抬升共用同一个飞行进度。
// 用原版秒数算出重力项，仅将离手和着陆时点量化到房间的 20 Hz。
import {TICK_RATE as HZ} from './cards.js'

export function sampleImp(plan,t){
  const p=Math.max(0,Math.min(1,(t-plan.start)/(plan.end-plan.start)))
  return {p,x:plan.ax+(plan.tx-plan.ax)*p,lift:(1-p)*(plan.height+plan.arc*p)}
}

export function frontThrow(x,random){
  let drive=x+.5-4
  if(drive<=.5)return null
  if(drive>1.75)drive-=random()*1.25
  const speed=300,gravity=500,vy=gravity*(.5*drive*80/speed-.005)
  const seconds=(vy+Math.sqrt(vy*vy+2*gravity*88))/gravity
  const ax=x-133/80
  const tx=Math.max(.5,Math.min(ax-speed*seconds/80,x-.5))
  return {ax,tx,height:88,arc:.5*gravity*seconds*seconds,delay:Math.round(seconds*HZ)}
}

// ImpThrowPlanner._plans 的近距离分支共用原版重力、出手高度。改落点不复制一个新飞行模型。
export function aimedThrow(x,target,base){
  const tx=Math.max(0,Math.min(target,x))
  if(base)return {...base,ax:Math.max(tx,base.ax),tx}
  const seconds=Math.sqrt(2*88/500)
  return {ax:Math.max(tx,x-133/80),tx,height:88,arc:250*seconds*seconds,delay:Math.round(seconds*HZ)}
}

// carnival/bandwagon.gd 的炮口坐标、punch.gd::_plan。炮手炸膛时有自己独立的弹道。
export function circusThrow(x,target,misfire=false){
  const ax=x+(misfire?36:-54)/80,tx=target+(misfire?49/80:0)
  const delta=Math.abs(tx-ax)*80
  const seconds=Math.max(.91,Math.min(1.28,.7+Math.abs(target-x+54/80)*80*.00093))
  return {ax,tx,height:misfire?33:53,arc:414+Math.min(195,delta*.32)+(misfire?249:0),
    delay:Math.round((seconds+(misfire?.32:0))*HZ)}
}
