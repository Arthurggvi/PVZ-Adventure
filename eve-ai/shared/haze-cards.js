// 冒险 1.3 阴霾普通阶段。保留步幅、枪械、动作与出生掉头线，按岗位追加对战生命。
const BODY=[600,585,1140,531,796,567,6000,1050]
const DUEL_BONUS=[0,235,300,179,164,583,0,540]
export const STEP=[1.08,1.04,.88,1.22,.79,.83,2.28,1.74]
export const BASE=49.8/3.833333*1.2/80
const PICKS=[
  ['hazeLine','阴霾步兵',50,25,'强咬 · 听哨冲锋',{line:1}],
  ['hazeRifle','阴霾步枪兵',100,30,'瞄准前排 · 三轮射击',{line:1}],
  ['hazeMG','阴霾机枪手',175,45,'卧姿扫射 · 接战打断',{edge:1}],
  ['hazePack','阴霾爆破兵',75,25,'冲锋爆破 · 正中拆壳或破坚果'],
  ['hazeOfficer','阴霾军官',100,40,'吹哨集结 · 阵亡震慑友军'],
  ['hazeRadio','阴霾通讯兵',150,40,'架台连轰 · 每轮两炮，受控打断',{edge:1}],
  ['hazeArmor','阴霾装甲车',550,75,'双枪交替 · 履带碾压',{edge:1}],
  ['hazeFlame','阴霾喷火兵',250,50,'穿列喷火 · 油罐殉爆',{edge:1}]
]
export function registerHaze(add){
  for(let i=0;i<PICKS.length;i++){
    const [id,name,cost,cd,brief,extra]=PICKS[i]
    // signal_zombie_created 在入树后发出，宿主已按 270 血初始化掉臂和掉头线。
    // set_spawn_max_health 仅替换上限与当前血量，不重算阶段或追加装甲。
    add(201+i,id,name,cost,cd,BODY[i]+DUEL_BONUS[i],BASE*STEP[i],brief,
      {haze:1,job:i,bodyStages:[179,89],deathHP:89,...extra})
  }
}
