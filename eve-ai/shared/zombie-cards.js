// 1.3 基础场景与职业组件。脚点位移按 NativeRootStride 换算，速度单位是格/秒。
// 面板 hp 保留本体和防具的合计，body 与 armor 分别用于治疗、破甲和外观。
const walk=(px,seconds,rate=1)=>px/seconds*rate/80
export const STRIDE={
  basic:walk(49.8,3.833333,1.2),pole:walk(51,3,1.5*1.2),poleSpent:walk(67.8,3.666667,1.2),
  paper:walk(57.8,3.833333),football:walk(30,2.416667,2),disco:walk(28.6,1.666667,1.3),
  moonwalk:walk(80,2.166667,1.3),
  sled:walk(61.3,3.166667,1.5),jack:walk(20.9,1.5,2),grounded:walk(49.9,3.333333,1.4*1.5),
  miner:walk(72.5,2.25,.8),yeti:walk(115.6,1.65,.7),ladder:walk(65.9,3.833333,1.3*1.5),
  giant:walk(124.1,4),imp:walk(62.9,2.666667,1.5)
}
const s=STRIDE
// HpStageChangeComponent initializes empty arrays after the inherited scene
// has been prepared. Existing positive thresholds, including the giant's 1,
// are scaled and rounded earlier by prepare_variant_birth.
const explicitBody={
  grave:[0],loom:[0],icecar:[899,449,0],bobsled:[0],bungee:[0],
  catapult:[566,283,200,0],giant:[2000,1000,1],allstar:[0],explorer:[175,0],
  statue:[0],fusion:[0],caveman:[445,224],frostimp:[90],hunter:[334],ski:[0],
  // 普通小鬼保留掉臂阶段，100 点本体生命耗尽才退场。
  imp:[65,0],rocketimp:[0],rocket:[0],mushroom:[0],fungus:[0],barrier:[0],
  neonbackup:[0],neongiant:[3000,1500,2],atlas:[3000,1500,2],flyer:[0],
  restorer:[513,0],regulator:[313,0],standingclock:[0]
}
const explicitArmor={bobsled:[199,99,0],balloon:[0],frostimp:[0],neonballoon:[0]}
const thirds=n=>[Math.floor(2*n/3)-1,Math.floor(n/3)-1]
// 在出生阶段线确定后追加本体生命。保持 1.3 掉臂、掉头和防具破损阈值，
// 让抛物仍可绕过门板，磁力仍能拆车，跑速和单次攻击值不跟着膨胀。
const duelBodyBonus={
  jack:400,pogo:100,explorer:125,
  caveman:225,hunter:200,ski:160,frostimp:100,
  neonpole:150,neondancer:300,neonballoon:200,
  parcel:425,paparazzo:200,bull:150,punch:200,
  clockdoor:200,mainspring:350,pocketwatch:400
}
function catalog(zombie){
  return (zid,key,name,cost,cd,body,speed,brief,opts={})=>{
    const bodyStages=explicitBody[key]||thirds(body)
    const armorStages=explicitArmor[key]||(opts.armor?[...thirds(opts.armor),0]:[])
    body+=duelBodyBonus[key]||0
    zombie(key,name,cost,cd,body+(opts.armor||0),speed,brief,
      {zid,body,bodyStages,armorStages,deathHP:bodyStages.at(-1),...opts})
  }
}

// null 费用与冷却只从 shared/touch.js 的 TOUCH 表读取，避免再维护第二份经典卡参数。
import { registerHaze } from './haze-cards.js'
export function registerZombies(zombie){
  const add=catalog(zombie)
  add(0,'grave','墓碑',null,null,350,0,'生产 25 脑力 · 阻挡射击',{economy:1})
  add(1,'basic','普通僵尸',null,null,270,s.basic,'低费出兵 · 消耗后排火力',{line:1})
  add(3,'cone','路障僵尸',null,null,270,s.basic,'路障护头 · 不怕磁力菇',{armor:370,line:1})
  add(4,'pole','撑杆跳僵尸',null,null,270,s.pole,'跳过一株 · 高坚果可拦截',{leap:1,line:1})
  add(5,'bucket','铁桶僵尸',null,null,270,s.basic,'铁桶扛伤 · 怕磁力菇',{armor:1100,metal:1,line:1})
  add(6,'paper','读报僵尸',null,null,270,s.paper,'报纸破碎后加速 · 啃咬翻倍',{armor:150,line:1,screen:1})
  add(7,'door','铁栅门僵尸',null,null,270,s.basic,'挡住直射 · 抛物可越过门板',{armor:1100,metal:1,screen:1,line:1,keep:1})
  add(8,'football','橄榄球僵尸',null,null,270,s.football,'高速重甲 · 可吸走头盔',{armor:1400,metal:1})
  add(9,'dancer','舞王僵尸',null,null,500,s.disco,'召唤四名伴舞 · 同步进攻',{edge:1})
  add(13,'icecar','造冰车僵尸',null,null,1350,.25,'碾压并铺设冰道 · 供雪橇滑行',{edge:1,heavy:1,vehicle:1})
  add(16,'jack','玩偶匣僵尸',null,null,500,s.jack,'碰敌开匣 · 1.1 秒后炸开',{edge:1,metal:1,line:1})
  add(19,'pogo','跳跳僵尸',null,null,500,.45,'逐株越障 · 跳过地雷',{leap:1,metal:1})
  add(22,'ladder','扶梯僵尸',null,null,500,s.ladder,'给坚果架梯 · 后续同伴可翻越',{armor:500,metal:1,screen:1})
  add(23,'catapult','投石车僵尸',null,null,850,.25,'锁定本行后排投篮 · 弹尽碾压',{edge:1,heavy:1,vehicle:1})
  add(24,'giant','伽刚特尔',null,null,3000,s.giant,'重锤破阵 · 半血投出小鬼',{edge:1,heavy:1})
  add(25,'imp','小鬼僵尸',null,null,100,s.imp,'小个快跑 · 趁隙冲线',{line:1})
  add(2,'flag','摇旗僵尸',null,null,270,s.basic,'分两波 · 五路增援九名僵尸',{edge:1})
  add(21,'bungee','蹦极僵尸',null,null,270,0,'跨线偷取植物 · 怕保护伞',{enemy:1})
  add(26,'allstar','全明星僵尸',250,42,1600,.5,'擒抱重创首株 · 之后慢步强咬',{edge:1})
  add(27,'explorer','探险家僵尸',null,null,350,.25,'触碰即焚烧 · 寒冷可熄灭火把',{edge:1})
  add(30,'caveman','穴居僵尸',225,47,670,1/5.5,'推三块冰碾压 · 破冰放出小鬼',{edge:1})
  add(31,'frostimp','雪人小鬼',25,21,270,.25,'四秒一格 · 单独出场多 100 血',{line:1,carriedBody:270})
  add(32,'hunter','猎人僵尸',125,31,1000,.125,'四格内冰封 · 冻住就跟进')
  add(41,'rocketimp','火箭小鬼',50,14,180,s.basic,'悬停啃咬 · 不踩地刺',{line:1,hover:1})
  add(43,'mushroom','蘑菇僵尸',250,48,1500,.5,'受伤减速 · 身亡后菌体伤敌疗友',{edge:1})
  add(48,'neonpole','都市撑杆',175,34,405,s.pole,'跃后留杆挡弹 · 半血改为投枪',{leap:1})
  add(49,'neonpaper','都市报纸',150,27,405,s.paper,'挡轻击 · 破报冲锋怕灰烬',{armor:150,screen:1})
  add(52,'parcel','惊喜盒僵尸',175,34,750,s.jack,'遇敌开盒 · 拖到敌区定烟花中心',{metal:1})
  add(53,'coaster','独轮车僵尸',200,60,750,42/80,'边线入场 · 连跳两格后失衡',{leap:1,metal:1,edge:1})
  add(58,'paparazzo','摄影师僵尸',75,24,540,s.basic,'五秒起拍 · 前方三格停火两秒',{line:1})
  add(60,'clockdoor','钟楼铁门',200,39,270,s.basic,'持盾时身后同路队友减伤 99%',{armor:1100,metal:1,screen:1,keep:1})

  add(14,'bobsled','雪橇僵尸小队',null,null,270,.6,'沿冰道推进 · 翻车后四人徒步',{armor:300,edge:1,vehicle:1})
  add(17,'balloon','气球僵尸',null,null,270,30/80,'遇敌升空 · 高坚果迫降',{armor:370,edge:1,air:1})
  add(18,'digger','矿工僵尸',null,null,270,.5,'潜地绕后 · 铁镐被吸会提前出土',{armor:100,metal:1,edge:1})
  add(20,'yeti','僵尸雪人',null,null,1350,s.yeti,'第五列起每轮 10% 回头 · 沿途照啃')
  add(28,'statue','石像僵尸',175,38,3000,0,'原地挡伤 · 碎壳后走出普通僵尸',{heavy:1,fixed:1})
  add(29,'fusion','大型融合僵尸',350,62,3000,45.9/80,'三次碰撞减速 · 受伤分裂 · 免控',{edge:1,heavy:1})
  add(33,'ski','滑雪僵尸',75,22,490,.5,'借冰起跳 · 越过冻结植物和冰块',{edge:1})
  add(42,'rocket','火箭僵尸',250,48,810,1,'悬停啃咬 · 随机裸头、路障或铁桶',{edge:1,hover:1,metal:1})
  add(46,'neondancer','都市舞王',425,55,750,s.disco,'召都市伴舞 · 现有队伍持续换行',{edge:1})
  add(50,'neonballoon','都市气球',200,50,405,.25,'承受五次命中 · 破球后滑翔三格',{armor:5,edge:1,air:1})
  add(51,'neongiant','都市巨人',325,80,4500,s.giant,'至多三投 · 重锤波及九格',{edge:1,heavy:1})
  add(54,'flyer','空中飞人僵尸',50,18,405,0,'拖到空格甩位 · 点按优先换路',{enemy:1})
  add(55,'bull','飞刀靶僵尸',175,34,405,s.basic,'靶牌每损四分之一便飞刀反击',{armor:1100,metal:1,screen:1})
  add(56,'atlas','大力士僵尸',400,72,4500,s.giant,'重锤震荡邻行 · 铅球砸伤九格',{edge:1,heavy:1})
  add(57,'punch','人间大炮僵尸',250,48,405,s.basic,'停稳八秒首发 · 故障时自己也飞出',{armor:1100,metal:1,screen:1,edge:1,vehicle:1})
  add(59,'clockbucket','钟楼铁桶',275,52,270,s.basic,'持桶减伤七成 · 每秒加速一成',{armor:1100,metal:1,edge:1})
  add(61,'mainspring','发条僵尸',150,28,500,s.ladder*.6,'上弦五秒 · 五倍疾行啃咬两秒',{edge:1})
  add(62,'pocketwatch','怀表僵尸',200,42,500,s.jack,'五秒后回拨九格生命与阵亡')
  add(63,'restorer','修表匠僵尸',325,59,2100,s.basic,'报时全军加速 · 半血交给座钟',{edge:1})
  add(64,'regulator','调表师僵尸',200,39,1280,s.basic*.7,'投表减缓九格植物 · 三秒内恢复')
  add(65,'loom','织布机',550,90,9000,46.5375/80,'碾过双路 · 灰烬使其停摆',{heavy:1,vehicle:1,edge:1,span:2})
  registerHaze(add)
  add(209,'hazeFlag','阴霾旗帜',850,105,796,s.basic*.79,'九人援军 · 全军格挡 · 三次空袭',{edge:1,bodyStages:[179,89],deathHP:89})
  // Boss 编号属于单独的 ZombieBossType 表，不能误用普通僵尸 002 / 003。
  const commander={boss:1,edge:1,heavy:1,fixed:1,keep:1,bodyStages:[0],deathHP:0}
  add(2002,'blackGeneral','黑将军',1500,180,5400,0,'插旗护军 · 换路冲阵 · 半血黑焰',{...commander,bossId:2})
  add(2003,'whiteDuke','白爵士',1500,120,5400,0,'五碑守靶 · 换路补碑 · 复生保阶',{...commander,bossId:3})
}

export function registerMinions(zombie){
  const add=catalog(zombie)
  add(10,'backup','伴舞僵尸',0,0,270,s.disco,'伴舞',{summon:1})
  add(44,'fungus','菌体',0,0,5000,0,'孢子喷发',{summon:1,heavy:1,fixed:1})
  add(48,'barrier','撑杆护栏',0,0,4000,0,'格挡射击',{summon:1,heavy:1,fixed:1})
  add(47,'neonbackup','都市伴舞',0,0,405,s.disco,'首次濒死蹲伏 · 五秒后满血',{summon:1})
  add(1001,'sledmate','雪橇队员',0,0,270,s.sled,'翻车后徒步',{summon:1})
  add(66,'standingclock','报时座钟',0,0,1500,0,'承接报时',{summon:1,heavy:1,fixed:1})
  const structure={summon:1,heavy:1,fixed:1,fort:1,bodyStages:[0],deathHP:0}
  add(2012,'blackStandard','令旗',0,0,3000,0,'全军格挡',structure)
  add(2013,'blackEffigy','黑焰剪影',0,0,1500,0,'阻挡火力',structure)
}
