# 浮光 · 林溪漂流

## 从海图出发

在海图瀑布下方选 **浮光**，点右下角的 **前往 浮光**。在僵尸岛领到初始植物后即可进入。退出、失守或领奖后回原来的海图，仍选中浮光。初次进入也可打开菜单，选 **沿溪观景**，让波次、阳光和阵地停在原处，单独去看水面。右上角的 **换天色** 可以试听白昼和蓝调时刻两首曲子。按 **返回** 或 Esc 回暂停菜单，再继续战斗。

[海图导航](../../scripts/adventure/ui/map_navigation.gd)通过 [正式目录](../../scripts/adventure/adventure_stage_registry.gd) 的 501 号关卡 [sunlit_stream.drift](../../resources/adventure/stages/sunlit_stream_drift.tres) 进入，统一由冒险会话提交战场和存档。[返航](../../scripts/adventure/sunlit_stream/route.gd)在切场成功后记录来源，重开仍然保留。直接运行战场场景只供编辑器预览，固定卡组不参与存档。

### 在编辑器里直开

在 Godot 中打开对应场景，按 **F6**。两者使用同一条实时溪流。岸边枝叶和水底向后掠过时，睡莲比镜头稍快，向画面右侧漂走。

| 场景 | 如何体验 |
| --- | --- |
| [贴水观景](../../scenes/adventure/sunlit_stream.tscn) | 等叶尖露水落下，点水种一朵会舒展的睡莲。按空格贴近看叶脉和水珠，再按一次拉到战场全景。没有波次、菜单或计时限制。 |
| [原生水战](../../scenes/adventure/sunlit_stream_battle.tscn) | 等露珠落水，镜头抬起，选第一张睡莲卡，在水面高亮处放下睡莲，再在叶上种豌豆射手。第五张是火爆辣椒。两种蘑菇白天需要用最后一张咖啡豆唤醒。 |

### 观景操作

| 鼠标与键盘 | 触摸手势 | 效果 |
| --- | --- | --- |
| 左键 / Shift ＋ 左键 | 轻触 / 按住至少 0.46 秒再松开 | 种花 / 只放一片叶。点在信上会轻轻推开它。 |
| 鼠标轻轻划过 / 右键单击 | 单指划水 | 沿行进方向分开浮萍，留下细波和水声。右键可以激起更大的水花。 |
| 滚轮 / 中键拖动 | 双指缩放 / 平移 | 靠近指向的位置，跟拍漂来的东西。 |
| 空格 / Home | — | 微距与全景切换 / 回到初始取景。 |
| N | 换天色（战斗内观景） | 在日光和薄暮之间切换，回去后恢复当局时段和曲目。 |
| Enter / Shift ＋ Enter | — | 仅限独立观景。分别观看睡莲迎光开放和镜头潜入水底的收场。演出后回到溪面。 |

观景种的花可以漂过战场，不占格子或消耗阳光。战斗仍使用原生卡栏、铲子、暂停、倍速和触控方式。空手在水面移动鼠标也能轻轻拨水。胜利时新叶接住奖杯，点收后，镜头追着这片叶子看花开。失守时跟着水花下潜。中途从菜单离开也有收场，重新开始则直接回到开场。

### 偶遇

- 一至三尾溪鱼潜行、摆尾、换气。靠近水面时轮廓更清楚，遇到强冲击会转身下潜。第一群在环境时钟约 7.8 秒时从画外出发，之后间隔 31–67 秒，随路线和镜头不同，未必每次都经过焦点。
- 雨点有可能滚进叶脉间，积成一颗较大的珠子。用指尖擦过叶片，珠子会跟着滚动。滑出叶缝时，看它在溪面压出一圈小波。
- 风起时树梢可能滴下一滴水，也可能飘下小叶或花瓣。蓝尾豆娘飞近后会找一片浮叶落脚。战斗中试着在画面中央留一片空睡莲，等它停稳再种植物，就能看见它展开四片翅膀飞走。
- 近看平静的水面，偶尔会有一只水黾划过来。六只脚各压出一个小凹面，中足向后拨水后滑行。雨来时它会离开。傍晚的萤火虫在枝下掠过，一只向上飞亮起来，隔一会儿有另一点光回应它。
- [信件的抽取和字迹](../../scripts/adventure/sunlit_stream/drift.gd)独立于战斗随机数。进入可操作阶段 24–53 秒后第一次抽取，之后每隔 40–72 秒抽一次，每次 **1.2%**，这一趟最多一封。纸从左边画外入水，需要漂一段才看得到。封口的心形火漆、水珠和折面有几何体，背面的字迹随纸张浸湿慢慢透出。

## 战斗接合

[战场](../../scripts/adventure/sunlit_stream/battle.gd)复用[环境](../../resources/adventure/stages/environments/sunlit_stream.tres)和[棋盘](../../resources/adventure/stages/boards/sunlit_stream.tres)，开局 1,800 阳光、8 个选卡位、5 行水路，没有小推车。没选睡莲时，确认阵容后临时借一张，费用和冷却照常，不占选卡预算，不写入背包或下次阵容。若玩家自带睡莲，就沿用实卡的强化。睡莲存活并漂过两列时结出一次 25 阳光。

[普通](../../resources/adventure/stages/waves/sunlit_stream_normal.tres)和[噩梦](../../resources/adventure/stages/waves/sunlit_stream_nightmare.tres)各 60 波，开场各准备 25 秒，每 10 波举旗一次。通关普通给一把本关噩梦钥匙，**在此靠岸** 会保留它。选 **进入噩梦** 消耗一把，天色转暗，保留阵地。两段都没有首领，胜利奖励、配方、材料和首通余量由冒险会话结算。首通钱币浮向岸边，能直接拾取，也可点奖杯一起收取。

### 六次大潮

浮光沿用不日城的刷新间隔倍率，普通为 1.6，噩梦为 1.5。每次大潮只有一名一阶旗手，计入下表的出怪数。前五次大潮过后，下一波减员，方便补种睡莲。只有这五个波次有机会遇到一阶漂流瓶僵尸，每个随机名额的概率为 1/400。

| 阶段 | 第 10 波 | 第 20 波 | 第 30 波 | 第 40 波 | 第 50 波 | 第 60 波 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 普通 | 9 | 12 | 14 | 16 | 17 | 18 |
| 噩梦 | 10 | 13 | 16 | 18 | 19 | 20 |

普通从一只游泳圈普僵开始，第 3、4、5 波依次引入垂钓、路障和荷叶伞，第 7、8、10 波依次引入潜水、撑篙和铁桶，最高三阶。噩梦首波出现捕萤僵尸。第 22、32、42、52 波起，随机池的四阶权重依次为 5%、10%、15%、20%，大潮后的减员波没有四阶。

两段的铁桶和潜水僵尸都按波次安排，每波至多出现其中一只。潜水最高二阶。噩梦每次出现潜水僵尸时，相邻水路都有一名捕萤僵尸，打破罐子有机会照出水下的身影。

### 水面上的来客

常规队伍使用原有的游泳圈普僵、旗手、路障、铁桶和潜水僵尸。新增的五种[水客](../../scripts/character/zombie/sunlit_stream/swimmer.gd)继承原生普通僵尸场景，沿用泳姿、啃咬、掉臂、断头和水中死亡。衣袖、躯干、头饰、握点和道具在[分件骨架](../../scripts/character/zombie/sunlit_stream/rig.gd)上独立更新。[装备图集](../../assets/adventure/zombies/sunlit_stream/parts.svg)只含局部零件。

- 垂钓僵尸的浮标连沉两次，随后收线。钩住两格内的睡莲时，拉过去的是他自己。偶尔也能钓到小鱼或旧鞋。
- 撑篙僵尸撑底、滑行、回摆，竹筏打散后落回鸭圈。
- 荷叶伞僵尸靠近睡莲时把伞转向前方抵挡伤害。提前淋足雨水会翻伞，短暂停住。
- 捕萤僵尸只在暮色中出现。第三次受击放走萤火，短暂照出附近的潜泳身影。
- 漂流瓶僵尸极少出现，遇到前不在备战区剧透。落水后木塞弹开，纸条在水面展开。

[随身物](../../scripts/adventure/sunlit_stream/wake_props.gd)与原角色脱离后各自入水。铁桶吐泡下沉，路障侧翻漂浮，竹筏解成竹节和束绳。

- [漂移棋盘](../../scripts/adventure/sunlit_stream/channel.gd)有 5 行、13 列，含画外缓冲。每战斗秒向右漂 5.45 逻辑像素，约 17 秒一列。睡莲、承托植物、点击区和碰撞体一起移动。下游停止接受新种植，整列完全离开画面后清空占用，从上游补入空位。列回绕时重新连接邻格，左右端互不相通。
- [水线](../../scripts/adventure/sunlit_stream/waterline.gd)接收真实的种植、移除、涉水、受伤和爆炸信号。潜泳留气泡，旗帜打湿后会下垂。阳光落稳时给水面着色，收起时留下小波。樱桃压出环形冲击，辣椒沿整行蒸腾，寒冰菇从起点结霜，毁灭菇留下跟着格子移动的旋涡。伤害判定和禁种时间仍归原生组件。 掉落的肢体有单独的着水时刻、波面遮挡和下沉过程。常规火爆辣椒以原火浪的传播延时、位置和进度驱动[火舌](../../scripts/adventure/sunlit_stream/flame.gd)、火星、热扰动及水面反光。
- [镜像](../../scripts/adventure/sunlit_stream/mirror.gd)只捕捉身体部件，按各自水线翻转，交给水面法线折散。角色和可用卡牌沿用原有资产。[水面提示](../../scripts/adventure/sunlit_stream/landing.gd)只在拿牌时出现。[战斗界面](../../scripts/adventure/sunlit_stream/hud.gd)和[潮汐预警](../../scripts/adventure/sunlit_stream/warning.gd)沿用原按钮和进度。 卡栏、头像、暂停页和续战对话框随天色换色。卡栏沿用钟楼等关卡的战斗层级，阳光经过卡牌背后时仍能直接选卡，露出卡栏的部分可以拾取。

## 沿途光线和声音

[天气](../../scripts/adventure/sunlit_stream/weather.gd)按岸边里程移动树冠阴影，按另一条时间曲线控制云量。首段约 25 秒穿入树荫，约 67–86 秒有一场短雨。时间会略有偏移，后续云带可能只变阴。远处先响起雨声，近处能看到雨丝、水圈和雨后积在柳叶上的水珠。进入噩梦后用约 7.45 秒从日光过渡到蓝调时刻。实景的倒影、透光、焦散、萤光和角色受光都跟着变化。

| 时段 | 来自 Suno 的曲目 | 首轮时长 | 回环起点 |
| --- | --- | --- | --- |
| 普通 | [Drifting Over a Summer Stream](https://suno.com/s/TLmZGgmWyu2NANP6) | 192.24 秒 | 1.125 秒 |
| 噩梦 | [L'Heure Bleue](https://suno.com/s/J7YVV3FJvES8hYdv) | 209.20 秒 | 0.875 秒 |

从用户选定的 48 kHz 立体声 WAV 制作 [普通](../../resources/adventure/audio/sunlit_stream_normal.ogg)和[噩梦](../../resources/adventure/audio/sunlit_stream_nightmare.ogg)两份 Ogg Vorbis。保留原调、速度、动态和初次起音。用 18 Hz 高通去除次声，将下一轮开头混入当前曲尾，借 [Vorbis 循环偏移](https://docs.godotengine.org/en/4.7/classes/class_resourceimporteroggvorbis.html)跳过已听过的起音。

[混音](../../scripts/adventure/sunlit_stream/score.gd)在战场就绪后用 0.68 秒淡出岸上的音乐。两段钢琴之间用 2.42 秒换曲。旧声先渐弱，0.91 秒后新声进入。演出中的滴水呼应第二首的起音。碎光的几次起伏跟随[音频播放位置和设备延迟](https://docs.godotengine.org/en/stable/tutorials/audio/sync_with_audio.html)。溪流、枝叶、雨声、手划水、点滴和涉水是六份独立合成的声音。气泡参考 [van den Doel 的水声模型](https://persianney.com/kvdoelcsubc/publications/tap05.pdf)，随泡径改变振荡频率和衰减。音乐走 BGM，环境和交互走 SFX。近处水声随位置偏移，潜水时高频收窄。战斗中对尖锐音效做轻压缩，离场移除本关的效果和临时总线。

## 水面和摄影

所有局部模型在场景内生成。水体、分层树冠、叶群、花瓣、纸面、鱼和水底各有自己的网格与运动。参考下列方法后，按本关透视、流速和兼容渲染器改写。

| 部分 | 本关的处理 |
| --- | --- |
| [水面几何](../../shaders/adventure/sunlit_stream/current.gdshaderinc) | 依据 [Johanson 的投影网格](https://fileadmin.cs.lth.se/graphics/theses/projects/projgrid/)将面片密度集中在视锥内，接近水线时过渡回世界平面。按 [GPU Gems 的多尺度水波](https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-1-effective-water-simulation-physical-models)拆为 5 列 Gerstner 长波和 [20 个实时短波分量](../../shaders/adventure/sunlit_stream/spectrum.gdshader)，再叠加局部冲击。 |
| [倒影与通透感](../../shaders/adventure/sunlit_stream/glass.gdshader) | 反射相机朝向林冠，微距时再取近物镜像。用波面法线折射本帧的颜色和深度。借鉴[镜面抗锯齿](https://www.jp.square-enix.com/tech/library/pdf/ImprovedGeometricSpecularAA.pdf)，按斜率在横纵方向的变化和短波速度展宽高光，保留一闪就散的亮边。 |
| [河床](../../shaders/adventure/sunlit_stream/bed.gdshader)和[水下](../../shaders/adventure/sunlit_stream/submerged.gdshader) | 借鉴 [Evan Wallace 的焦散方法](https://medium.com/@evanwallace/rendering-realtime-caustics-in-webgl-2a99a29a0b2c)，由光束折射前后的面积比求亮纹。极近时改用有限宽度的光束，限制暗纹和过曝。镜头下潜后，沿观察方向积累树隙光和分色消光。 |
| [浮物](../../scripts/adventure/sunlit_stream/drift.gd)和[扰动](../../scripts/adventure/sunlit_stream/surface_events.gd) | 在最近的一片叶或涉水者周围借用[圆柱绕流](https://web.mit.edu/fluids-modules/www/potential_flows/Lectures/lec10/lecture10.pdf#page=16)的局部速度，给转向、回弹留惯性。落水时用随时间展开的水冠薄片、独立水滴和回落波环近似[冲击飞溅](https://www.tmfcr.cz/39/pdf/03-peters13.pdf)。 |
| [枝叶](../../scripts/adventure/sunlit_stream/boughs.gd)、[鱼群](../../scripts/adventure/sunlit_stream/wildlife.gd)和[豆娘](../../scripts/adventure/sunlit_stream/damselfly.gd) | 按[分层植被运动](https://developer.nvidia.com/gpugems/gpugems3/part-iii-rendering/chapter-16-vegetation-procedural-animation-and-shading-crysis)区分枝干和叶尖。鱼用[沿脊柱传播的波](https://docs.godotengine.org/en/latest/tutorials/performance/vertex_animation/animating_thousands_of_fish.html)摆尾，结合[群游转向规则](https://www.red3d.com/cwr/boids/)避让和结伴。豆娘四翼分开驱动，落稳后沿腹部[合翅](https://australian.museum/learn/animals/insects/dragonflies-and-damselflies-order-odonata/)。 |
| [光圈和镜头](../../scripts/adventure/sunlit_stream/optics.gd) | 参考[离焦圆盘采样](https://gpuopen.com/manuals/fidelityfx_sdk/techniques/depth-of-field/)与[移动端的缩小画幅处理](https://developer.arm.com/community/arm-community-blogs/b/mobile-graphics-and-gaming-blog/posts/post-processing-effects-on-mobile-optimization-and-alternatives)。近景与远景分别散焦，保留中央清晰带，界面从独立画布合成。 |
| [指尖划水](../../scripts/adventure/sunlit_stream/wake.gd)和[雨点](../../scripts/adventure/sunlit_stream/throughfall.gd) | 参考[波粒子](https://cemyuksel.com/research/waveparticles/cem_yuksel_dissertation.pdf)的传播方向与寿命，把鼠标路径分段，给两侧水面施加方向相反的扰动，沿途推开浮物。参考[实时雨效](https://advances.realtimerendering.com/s2006/Tatarchuk-Rain.pdf#page=42)让每条雨丝的终点对应水圈的起点，共用局部斜率场。 |
| [树影与天光](../../shaders/adventure/sunlit_stream/current.gdshaderinc)和[垂柳](../../scripts/adventure/sunlit_stream/willow.gd) | 参考 [Frostbite 的云影与天光分离](https://media.contentapi.ea.com/content/dam/eacom/frostbite/files/s2016_pbs_frostbite_sky_clouds.pdf#page=32)，把斜穿水面的树影与云对直射光的削弱分开。近叶按[背光透射](https://media.gdcvault.com/gdc2011/slides/Colin_BarreBrisebois_Programming_ApproximatingTranslucency.pdf)和离焦程度调节亮边。 |
| [叶面凝珠](../../scripts/adventure/sunlit_stream/dew.gd) | 参考 [Kaneda 等人的曲面水滴](https://home.hiroshima-u.ac.jp/kin/publications/PG96/droplet.html)和 [Wang 等人的接触线研究](https://wanghmin.github.io/publication/wang-2005-wds/)。沿真实叶面近似接触线阻力，用三个长波分量和叶片摇动求滚动方向。相遇时按体积合并，越过边缘或切口时回到水里。微距可见珠内反向树影、接触暗边和透过水珠的亮斑。 |
| [水黾](../../scripts/adventure/sunlit_stream/strider.gd)和[流萤](../../scripts/adventure/sunlit_stream/fireflies.gd) | 参考 [MIT 对水黾划行的观察](https://math.mit.edu/sites/bush/wp-content/uploads/2012/11/nature03.pdf)和 [NPS 记录的萤火虫闪光轨迹](https://www.nps.gov/grsm/learn/nature/firefly-flash-patterns.htm)。用足端接触、成对的水纹和随时间偏移的光点简化表现。 |

## 画幅与预算

移动平台、进入关卡前已关闭可选渲染的设备，或勾选了 `SunlitStream` 节点 `compact` 的场景，都会在创建时采用轻量档。无需改项目的全局渲染器。切换后需重新进入场景。

| 画幅或频率上限 | 常规 | 轻量 |
| --- | --- | --- |
| 主水面宽度 | 1,440–1,920，2× MSAA | 1,280，无 MSAA |
| 林冠 / 近处浮物倒影 | 960×540 / 768×432 | 640×360 / 480×270 |
| 局部扰动 / 短波谱 | 900×720 / 384² | 600×480 / 256² |
| 角色倒影 | 688×387，最多 30 Hz | 400×225，最多 18 Hz |
| 同时存在的波包 / 飞溅水珠 | 68 / 126 | 40 / 70 |
| 指尖尾波段 / 雨滴与雨圈合计 | 144 / 54 | 94 / 34 |
| 暮色中的流萤 | 18 | 11 |

每张观景睡莲最多留 12 颗活动水珠，一共使用一组实例。近看时最多为六片叶子各取四颗较大的珠子算接触光影，拉远后停算。

用 [MultiMesh](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html)按种类提交可见实例。战场全景通常关闭近物反射相机，辣椒火浪需要反光时短时打开。没有角色时停用角色捕捉，暂停时保留最后一帧，沿溪观景只恢复溪流本身。豆娘飞向手种睡莲才打开局部跟拍视口，轻量档仅 96×96。短波、折射、鱼、纸面水痕和种植事件两档都保留。

桌面使用 Godot 4.7.2 的兼容渲染器，在隔离存档中预览过两档画面及进出场。重复从海图进入、退出五次，返航时都恢复到六条总线，孤立节点为零。首次进入后部分已加载资源会保留在引擎缓存，后四次在相同海图状态下观察到的纹理占用稳定。此前在桌面模拟触控界面，从新档海图进入，按正常费用和冷却完成了旧版普通 12 波和噩梦 15 波并领取奖杯。演示录像另按固定时间步进取帧，编排了信件到来、动物经过和波次切换，便于比较水纹、遮挡和落点。中端手机的持续帧率、温升和触控手感仍需真机确认。

## 美术原料

以下两份源图使用内置 ImageGen 文生图，工程内保存为带多级渐远纹理的 WebP。参考截图用于确定色彩和光线。水面、倒影、焦散、河床的起伏、近处的枝叶和所有动态物件均由场景生成。

| 成品 | 用途 |
| --- | --- |
| [woods.webp](../../assets/adventure/sunlit_stream/woods.webp) | 倒影相机视野远端的树冠和天光，参与树隙投影 |
| [gravel.webp](../../assets/adventure/sunlit_stream/gravel.webp) | 三维河床的漫反射底色，近处另有卵石、细砾和水草模型 |

<details>
<summary>两份素材的生成提示词原文</summary>

**woods.webp**

```text
Use case: photorealistic-natural. Asset type: lighting environment texture for realtime game water, wide landscape 3:2. Make a luminous cinematic photographic point-of-view looking STRAIGHT UP from the very middle of a shaded Japanese mountain stream into the high broadleaf canopy on a brilliant summer day. Frame ONLY sky and canopy. A very irregular swath of gorgeously saturated pure cerulean blue summer sky meanders through the middle of the picture from the left edge to the right edge. Along the TOP and BOTTOM and intruding into it are uneven interwoven crowns of sunlit small pointed green leaves. Some sky also pierces the canopy onto both sides of the swath. Aim for 40% open blue sky, 60% leaves. The irregular organic shapes of leaves in big layered masses, some dark deep viridian in shade, young translucent leaves glowing chartreuse, gold and luminous yellow-green backlit by sun with some blown out milky white glints. Sun is outside of frame. High contrast, optically rich true photography, lush, fresh and serene, natural light, a little diffusion halation on hottest highlights. Wide 35mm, very fine detail. No horizon, no sun disc, no clouds, no flare, no trunks or heavy branches, no ground, no water, no text, no people or animals, no vignette. Needs to wrap left to right, edges similar tonal balance, avoid radial symmetry.
```

**gravel.webp**

```text
Use case: photorealistic-natural. Asset type: horizontal seamless tiling streambed texture to be placed UNDER simulated water. Wide landscape 3:2, straight down orthographic photograph with a polarizer of the BOTTOM of a small Japanese forest brook. Very natural random composition of river-smoothed, various sized flat pebbles and a few larger stones resting on dark fine gravel, a collection of small feathery submerged river weeds and thin ribbon grass growing sideways along the bottom in one predominant direction, some rocks with a little deep green moss over them. More moss and dark stones around top and bottom edges, central area mostly soft smooth blue slate stones and silt. All underneath, no shore. Very fine detail in each stone, subtle warm grey ochre, charcoal, dark verdigris, some quiet teal, beautiful fine folds and variations. Gentle diffused cloudy lighting, a little underwater haze, no glare or reflections on the surface, no highlights, no light caustics, no waves or ripples, no lily pads, no fish, no focal object or cutoffs. Avoid artificial patterns, no text, absolutely no frame.
```

</details>
