# 角色技能美术 TODO

本文件是角色技能正式美术、视效与演出的唯一待办清单。战斗逻辑和美术验收是两条独立流程：逻辑实装完成不等于美术通过。正式美术施工交给 Codex。

## 维护规则

- 每完成一名角色的五技能逻辑实装，立即追加一个以角色稳定 ID 标识的 `TODO` 条目；已有条目则更新，不重复创建。
- 每个条目记录逻辑提交、三主动和两被动的具体美术工作、现有资源入口及验收状态。
- 本轮新增的临时演出只用于逻辑验证，不作为正式美术交付。逻辑施工者不额外制作或重制正式 VFX、图标、Cut-in 标题等资产。
- **视效免重制**：此前已有正式战场视效的技能，保留原视效；用户明确指定直接复用某个 Boss 视效的技能，直接复用其已有实现，不加入视效重制 TODO。仅核对原资源接入、命中同步和等级参数适配，不擅自改造特效。
- 图标、Cut-in 标题及其他资产独立判断：只补齐缺失或明确待改的部分，已有合格资产继续沿用。不得将免重制的技能整套列为待重制。
- 角色新增 Cut-in 直接对照该角色原有一技能的幕布、立绘动线、笔画结构、轮廓和亮边。向日葵娘和死神莫伊是成品质量参考。
- 首发技能图标以现有 224 × 224 透明圆章资产为规格，给各角色的实际技能画独立图案，并在原生技能栏的显示尺寸核对。
- 只有正式实机录像通过用户验收后，才将该角色 TODO 标记完成；不得仅凭代码编译、截图或功能测试关闭。
- 不修改已确定的技能数值、命中/目标规则、冷却、等级、费用、旧档 ID 或战斗时钟。遇到必须调整逻辑的美术需求，单独提出，不擅自改动。

## 统一验收基准：向日葵娘（sunflower_girl）

向日葵娘的「花火」「光能转换」「光！」和两项被动的正式美术是最低质量参照，不是要求复制其黄色配色或光效。

先读取真实资源：

- 技能资源：`resources/adventure/skills/sunflower_girl_sun_rain.tres`、`sunflower_morning_light.tres`、`sunflower_warm_light.tres`。
- Cut-in：`scripts/adventure/skills/character_skill_cut_in.gd`、`shaders/adventure/sunflower_girl_cut_in.gdshader`。
- 世界演出：`scripts/adventure/skills/sunflower_girl_field_visual.gd`、`sunflower_girl_field_art.gd`、`shaders/adventure/sunflower_girl_field.gdshader`。
- 素材：`assets/adventure/skills/sunflower_girl/`、`assets/adventure/ui/player/skill_previews/sunflower_*.webp`、`assets/adventure/ui/player/skill_titles/sunflower_*.webp`、`assets/adventure/audio/skills/sunflower_*.ogg`。

各角色共同验收项（仅适用于新增或明确待施工的部分；已有正式视效及用户指定复用的 Boss 视效不受重制要求约束）：

- [ ] 三个主动各有专属、可辨识的技能图标；两项被动也有独立图标，风格统一但不套模板。
- [ ] 三个 Cut-in 标题均为针对技能含义设计的专属字形、笔画/构图与质感，不使用普通粗体字加描边、渐变冒充标题设计。
- [ ] 专属幕布、主题纹章、立绘、标题的视觉层级及进退场达到向日葵娘的水准；三招同属一个角色视觉体系，但具有不同的技能性格。
- [ ] 战场演出具备起手、蓄势、释放、接触/结算、余势及退场；命中时刻与真实技能同步，不以纯视觉回调重复结算。
- [ ] 光效、材质、环境、受击反馈、音效有明确层次；不同明暗地图均可辨认，不遮挡关键单位和操作区域。
- [ ] 复用既有 Cut-in、战斗上下文、伤害/状态及资源加载体系；尽量共享小型纹理、图集与着色器，限制粒子与透明面片预算，离场及时回收；兼顾安装包和移动端显存。
- [ ] 提供正式战斗中的 1 级和 7 级实机视频，核对 HUD、Cut-in、完整动作、真实命中/状态、退场与暂停/阶段清理；不得用离线假演示替代。

## 待办

### TODO ART-001｜新春小璐（spring_cattail）

- 负责人：Codex
- 逻辑：已实装（`beb3345d`）；美术：**正式美术已接入，待实机录像验收**。
- 火力倾泻：**原有双圈尖刺视效保留，不重制**。只核对不同等级的真实爆点与原演出同步；图标、Cut-in 如有缺失或明确待改项才补齐，保留已有合格资产。
- [ ] 新春爆竹：重做专属图标和标题；完整表现点火、火箭实体/喷射、飞行残光、首次碰撞的爆裂、碎屑和余烬；爆区与实际 3×3 命中一致。
- [ ] 火树银花：重做专属图标和标题；画面内的左下炮口点火，暖金彗尾抬升成一株高空垂柳，银白火束从金枝间分段下落。真实结算时出现触地白芯，余火沿实际命中格退去。
- [ ] 年年有余：重新设计金币收益主题专属被动图标。
- [ ] 破甲：重新设计护甲易伤主题专属被动图标。
- [ ] 新增美术沿用红金新春视觉语言，新增主动的切入和音效各有辨识度；不以统一圆形金属底框、通用字图或普通攻击级爆光替代设计，不为统一风格改造火力倾泻原有视效。
- [ ] 交付正式一级、满级实机录像并经用户验收。
- 新春爆竹实录音源均为 CC0。引信取自 j1987 的 [fuse2.wav](https://freesound.org/people/j1987/sounds/140715/)，喷射、爆竹与裂响取自 LukaCafuka 的 [Firework Launch (1)](https://freesound.org/people/LukaCafuka/sounds/750684/)、[Firecracker Explosion (4)](https://freesound.org/people/LukaCafuka/sounds/750680/) 和 [Firework Crackle](https://freesound.org/people/LukaCafuka/sounds/750682/)。火树银花的切入笛声与落火远响分别取自 Rudmer_Rotteveel 的 [Whistle and Explosion Single_Firework](https://freesound.org/people/Rudmer_Rotteveel/sounds/336008/) 和 LukaCafuka 的 [Firework Explosion](https://freesound.org/people/LukaCafuka/sounds/750683/)。工程音轨由高质量预览录音剪辑、混音并转为 Ogg。

现有入口：`resources/adventure/skills/{spring_cattail_barrage,cattail_firecrackers,cattail_sky_rocket}.tres`；`scripts/adventure/skills/spring_cattail_*.gd`；`shaders/adventure/spring_cattail_*.gdshader`；`assets/adventure/ui/player/skill_previews/cattail_*.webp`；`tests/adventure/record_spring_cattail.tscn`。

### TODO ART-002｜雨季邮差·米露（rainy_postman_miro）

- 负责人：Codex
- 逻辑：已实装（`a6d593c7`）；美术：**正式美术已接入，待实机录像验收**。
- 战场速递：**原有信件派送、飞行卡面、邮戳、回弹及到期消散视效保留，不重制**。只核对 2～4 张卡片的布局和交互适配；图标、Cut-in 如有缺失或明确待改项才补齐，保留已有合格资产。
- [ ] 雨中舞：重做专属图标及标题；设计具有角色辨识度的雨幕、湿润光影、卡槽加速反馈和时长提示；起止平滑，避免全屏均匀雨线和简单扫描框成为全部表现。
- [ ] 予你信函：重制图标、标题和完整开信演出，增加信封材质、前后遮挡、开封与抽出信纸的受力细节、揭晓节奏；借用技能继续调用原角色正式 Cut-in 与世界演出，不复制其特效或修改借用逻辑。
- [ ] 加速！：重新设计卡牌冷却恢复主题专属被动图标。
- [ ] 本职工作：重新设计邮差职业与物品掉落主题专属被动图标。
- [ ] 新增美术延续蓝紫、雨光、邮戳与纸张的视觉语言；新增两招有差异化的标题、幕布及声音反馈，不能只有同款字体和换色，不为统一风格改造战场速递原有视效。
- [ ] 交付正式一级、满级实机录像并经用户验收。

现有入口：`resources/adventure/skills/{rainy_postman_airmail,miro_express_sorting,miro_express_postage}.tres`；`scripts/adventure/skills/rainy_postman_*.gd`；`assets/adventure/ui/player/skill_previews/miro_*.webp`；`tests/adventure/record_miro_skills.tscn`。

### TODO ART-003｜玻璃海潜水员·泡泡（glass_sea_diver_bubble）

- 负责人：Codex
- 逻辑：本轮潜水员五技能实现；美术：**新增图标、Cut-in 已接入，待实机录像验收**。
- 深蓝明灯：原有波浪、震颤、折射、投光与声音全部保留，仅按等级调整减速、冻结值与冷却，不重制。
- 回响之灯：用户指定直接复用 Boss 明灯全部灯条、拖尾、坠落、水花、引信、水下爆炸及照明声效，**免视效重制**。
- 巨锚：用户指定直接复用 Boss 明灯巨锚下坠、冲击、水面、泡沫、沉没、照明、声音及镜头反馈，**免视效重制**。
- [ ] 回响之灯：新增专属技能图标、Cut-in 字形及对应主题幕布配置；原逻辑验证曾用灯条贴图作临时图标。
- [ ] 巨锚：新增专属技能图标、Cut-in 字形及对应主题幕布配置；原逻辑验证曾用锚贴图作临时图标。
- [ ] 海灵、怒涛：新增两项被动专属图标。
- [ ] 验收新增 UI 美术并核对原生视效接入；不得修改明灯 Boss 的现有演出，也不得把三招加入视效重制项。

现有入口：`resources/adventure/skills/{glass_sea_diver_tidal_shock,bubble_pressure_pulse,bubble_dive_supplies}.tres`；`scripts/adventure/skills/glass_sea_diver_*.gd`；`scripts/character/zombie_boss/ming_lantern/`；`assets/adventure/zombies/ming_lantern/`。

### TODO ART-004｜午夜钟表匠·柯洛（midnight_clockmaker_koro）

- 负责人：Codex
- 逻辑：本轮钟表匠五技能实现；美术：**正式美术已接入，待实机录像验收**。
- TMC-112：保留原有行动时钟、表盘、战场镜片及 Cut-in，不重制既有视效。
- [ ] TMC-507：专属图标、Cut-in 字形与幕布；设计拨动时针、植物回溯、恢复与无敌结束的演出。只消费真实回溯提交及实际状态，不复制全场实体或保存历史屏幕纹理。
- [ ] 时间契约：专属图标、Cut-in 字形与幕布；设计三次卡牌透支的提示、可借用卡牌与偿还反馈。战场提示只画三枚蜡印、可借亮边与偿还暗印及细线。普通就绪卡沿用原样。
- [ ] TMC-200、周而复始：新增两个被动图标。
- [ ] 正式实机验收，一级与满级对照；检查回溯/契约和原有 TMC-112 的兼容，不修改技能数值或扩大历史缓存。

现有入口：`resources/adventure/skills/{midnight_clockmaker_slow,koro_mainspring_rewind,koro_second_hand_strike}.tres`；`scripts/adventure/skills/clockmaker_*.gd`；`scripts/adventure/skills/midnight_clockmaker_*.gd`。

### TODO ART-005｜花冠·提拉米苏（tiramisu_flower_crown）

- 负责人：Codex
- 逻辑：本轮五技能实现；美术：**正式美术已接入，待实机录像验收**。
- 花冠守护：原有琉璃屏障、植物光印、受击、消散、Cut-in与音效全部保留，仅调整生命、持续和减伤数值，不重制。
- [ ] 愈灵净化：专属图标、Cut-in字形与幕布、净化及治疗演出；监听真实 `CharacterSkillRuntime.plant_purified` 的目标ID，不另行选目标或重复回血；区分净化成功和纯治疗。
- [ ] 不凋花：专属图标、Cut-in字形与幕布、全场保命光印、生命下限触发反馈及退场。监听 `plant_floor_changed`，只读真实保护窗口；避免逐株重复分配材质、计时器或粒子树。
- [ ] 余香、绽放：两个独立被动图标；不为每次周期回血创建独立演出节点。
- [ ] 按向日葵娘质量基准验收新增美术及一级/满级实机，不改既有屏障及数值机制。

现有入口：`resources/adventure/skills/{tiramisu_flower_guard,tiramisu_nectar_mend,tiramisu_petal_intercept}.tres`；`scripts/adventure/skills/tiramisu_*.gd`；`scripts/adventure/skills/character_skill_runtime.gd`；`scripts/adventure/adventure_plant_negative_effects.gd`。

### TODO ART-006｜雪国最后的列车长·伊芙（snow_train_conductor_eve）

- 负责人：Codex
- 逻辑：本轮五技能实现；美术：**正式美术已接入，待实机录像验收**。
- 北极星（原极光星弹）：原星弹飞行、星空冰、碎晶和音效完整保留，仅适配等级和新名字。不得重做原战场视效。已接入“北极星”专属标题，旧字图继续保留。
- [ ] 南十字星：专属图标、Cut-in 字形与幕布；白金星芒从侧上方掠入再加速俯冲，蓝紫和青白彗尾沿整段轨迹连续展开，敌人换格时保留已飞过的尾迹。接触时尾光收进实际落点，点亮长短两轴与四端星点。监听真实 `eve_meteor_impact` 中的爆心及实际九格十字范围，不能将中心二倍伤害写进表现层或重复结算。
- [ ] 星图绘制：专属图标、Cut-in 字形与幕布；鼠标按下即拖动或单指滑过敌人。首个真实接触起算 3～6 秒，同笔最多切中 6 个不同目标。槽边以滑痕、圆环和短刻度提示操作及刀数。全屏蓝色星座暗角待命时微亮，首个接触时展开，细轨长度与边缘亮度随真实剩余时长消退。指针与接触走原战场路由、受击框及 `eve_slice_committed` 回执，保留点按拾取、持卡、工具和双指手势。
- [ ] 启明星：被动专属图标；由被动实际改变阵营时，在承伤者上方升起白金启明星与晨曦弧光。
- [ ] 双子星：被动专属图标、金蓝双星并行，在同一实际落点分出四颗子星，独立飞向真实目标并在承伤处闪光；不新增独立计时器、每发只结算一次，沿用真实时间轴和目标身份。
- [ ] 一级/满级正式实机验收；统一星体、天文坐标与星图视觉语言，达到向日葵娘质量基准，不改既定机制。

现有入口：`resources/adventure/skills/{eve_aurora_starfall,eve_polar_night,eve_frost_rail_strike}.tres`；`scripts/adventure/skills/eve_*.gd`；`scripts/battle/input/battle_pointer_router.gd`。

### TODO ART-007｜堂吉诃德（don_quixote_lancer）

- 负责人：Codex
- 逻辑：本轮五技能实现。美术：**正式美术已接入，待实机录像验收**。冲锋沿用原世界视效、标题和音效。
- 正义！！！：采用《边狱巴士》老堂吉诃德原攻击精灵中裁出的血枪、Sancho原战斗动画的独立血枪。现有程序化错峰突刺、裂地、硬血碎屑及抛飞联动已接入；保留真实复用资产。只按向日葵娘基准补齐专属 Cut-in 字形/幕布，并验收表现；如发现不足只针对新增程序化演出优化。
- 血欲泛滥：复用既有血魔角色资源、Bloodfeast图标；原作血潮作为参考，单层程序化血流材质及实际每秒扣血反馈已接入。只需正式美术完善、专属Cut-in和独立图标。
- [ ] 血宴、管理员老爷！：正式图标独立验收；管理员升级回执的反馈不触发第二次存档。
- [ ] 最终正式美术实机验收。原素材属于Project Moon，公开分发前确认授权；不得将同一原图重复导入或把GIF完整帧序列加入安装包。

原素材出处（原始下载文件保留在工程外的审核目录）：
- https://limbuscompany.wiki.gg/wiki/Category:Canto_VII_Battle_Sprites （La Manchaland's Don Quixote Spear Sprite.png）
- https://limbuscompany.wiki.gg/wiki/Category:Canto_VII_Battle_Animations （Sancho La Aventura Ha Terminado.gif，帧5左侧独立血枪）
- https://limbuscompany.wiki.gg/wiki/Bloodfeast （Bloodfeast.png、Armadura de Sangre.png）
- https://limbuscompany.wiki.gg/wiki/Category:La_Manchaland%27s_Don_Quixote_Sprites （Glowing StandingSprite头部裁切）

- https://limbuscompany.wiki.gg/images/d/dc/Manager_Don_Quixote_Skill_3.wav （原作技能语音，单声道 Ogg，响度归一化）

- https://limbuscompany.wiki.gg/images/3/3a/Manager_Don_Quixote_Bloodfeast_1.wav （原作技能语音，单声道 Ogg，响度归一化）

工程：`resources/adventure/skills/{don_quixote_charge,don_lance_vanguard,don_battle_orders}.tres`；`scripts/adventure/skills/don_*.gd`；`assets/adventure/environment_fx/don_hardblood_*.webp`；`shaders/adventure/don_bloodlust.gdshader`。

## 当前状态

上一轮美术预览由用户退回。当前工作区重新接入了七个清单角色的待制战场特效和 15 张 Cut-in 标题。标题用各角色一技能的原绘字形结构、描边和颜色重绘，统一接回各自一技能的幕布和退场。泡泡的战场技使用已登记的原生视效。本轮一并返工正式角色目录 11 名角色的首技能图标。

- ART-001 的新春爆竹新增纸壳点火、双流尾焰、金红牡丹、着地扩散与落烬，音效使用网络实录。火树银花的左下点火、连续升空、整株金柳开冠、分段银火和余烬均重做，落地亮点继续对齐原伤害结算。
- ART-002 的雨中舞重做风雨和逐卡加速反馈。予你信函重做透视信封、裂蜡、抽信和交给原角色的切入。
- ART-003 接入同深蓝明灯标题和幕布同源的两个新切入。
- ART-004 的回溯加固实际复归、移除和无敌结束的演出。契约用三枚蜡印、可借卡亮边和偿还细线提示真实状态。
- ART-005 用外散玫粉与内收薄荷光区分实际净化和治疗。保护和实际拦截沿用原生生命下限事件。
- ART-006 南十字星和两项被动按实际有形的星芒重制，三个图标同步对齐。南十字星的侧掠、转向、俯冲和落地换成同一条连续曲线。星图绘制接入蓝色极光和星座边缘。待命、首个接触、消耗时长与退场均由同一正式技能窗口提供状态。
- ART-007 从真实接触回执表现裂地血枪和血流峰值，沿用已接入的枪纹理与配音。

各条目等待新一轮实机验收。

## 狸狸子（lilizi，隐藏角色）

- 逻辑：已实装（`1c61a415`、`b57a199c`）；美术：**正式美术已接入，待实机录像验收**。
- UNDEFINED 使用带回车符号的透明圆章。Cut-in 沿用已确认原立绘，配手绘像素字图和终端窗口。入场字图与立绘短促错帧，收幕沿像素行撕开。
- 战场终端从真实接触回执更新，重编译成功时扫描带与乱码从右向左扫过。实际异常名称沿用原事件回调，在左下短暂显示。
- 工程：`resources/adventure/skills/lilizi_undefined.tres`；幕布与前景：`shaders/adventure/lilizi_cut_in*.gdshader`；战场：`scripts/adventure/skills/lilizi_corruption_art.gd`、`lilizi_corruption_banner.gd`；立绘：`assets/adventure/ui/player/portraits/lilizi.png`。
- [ ] 已录制固定技能等级的正式实机，待用户验收。
