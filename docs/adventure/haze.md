# 阴霾

海图上的「阴霾」接入 `haze.front`。在编辑器中运行 [战斗场景](../../scenes/adventure/haze_battle.tscn) 可用预置卡组进入不写档的普通预演。空格、双击或双点跳过片头。正式战斗走海图选卡与原生结算。

## 波次与战场信号

[普通](../../resources/adventure/stages/waves/haze_normal.tres)和[噩梦](../../resources/adventure/stages/waves/haze_nightmare.tres)各 60 波。按不日城的节奏留出开局 25 秒，常规间隔倍率分别为 1.6 和 1.5。夜间无天降阳光和小推车，起手 250 阳光。最后一波各有 21 和 23 名实兵。每面旗过后的第一波减少人数，压低配乐，暂停普通枪组主动开火 5.3 秒。

[编制](../../scripts/adventure/haze/plan.gd)按从 1 开始的波号安排事件，和正式刷怪共用名额。[战斗调度](../../scripts/adventure/haze/orders.gd)负责伤害、地块和控制，[专项动作](../../scripts/adventure/haze/operations.gd)负责出手、标定和跟进。八个岗位依次是刺刀、步枪、重机枪、爆破、军官、通讯、半履带车和喷火兵。后景编队与车上乘员都不产生额外掉落。

| 波次 | 玩家先听见什么 | 随后发生什么 | 还来得及做什么 |
| --- | --- | --- | --- |
| 4、23、56 | 照明弹出膛、尖啸、开伞 | 探照光从雾后扫入。机枪架好后第一轮连续扫射 4.62 秒，步枪在曝光期间加强 | 顺着光束看受压的行，临时补挡枪的前排 |
| 7、40、53 | 阀门拧动，气体喷出 | 9 或 13 罐毒烟随风贴地扩散。两到三名喷火兵边走边烧，越过掩体，油罐遇袭后可能爆燃 | 路灯花保护灯下植物，三叶草能驱散毒烟。冻结能打断喷火 |
| 10、30、60 | 长警笛，另一侧传来回声 | 交战士兵停火抱头。远机群压过城市，再由低飞机群轰炸。首轮四枚，之后五枚 | 观察地上先后点燃的引导火，分散前排。前两列不会被航弹封坑 |
| 13、26、43 | 掠过头顶的风声和伞布骤然绷紧的拍响 | 两到三名伞兵越过前排，最后一段摆动收住才落地 | 伞兵在空中按空中目标处理。注意前排背后一到两格的降落空隙 |
| 16、33、46 | 电台噪声和短促的报码 | 通讯兵跪地校射，每人最多三发，沿一行逐格推进 | 追着闪动的天线打断通讯。出膛的弹仍会落下 |
| 20、36、50 | 数枚拉环依次弹开，接着是军哨和履带 | 步兵分批投弹，各自等手雷炸完才冲。前两次各两辆车，最后一次三辆 | 枪口轮流开火，逼近后每次碾压造成 2800 点伤害。可以提前埋雷、从侧后方放爆炸植物 |

航弹警报在旗帜波前触发，5.68 秒后近景编队开始掠过，10.33 秒时首弹落地。弹间隔 0.63 秒，真实弹道、[尾迹](../../scripts/adventure/haze/wake.gdshader)和伤害共用落点。普通难度高爆弹直击 1680，正交邻格 178。燃烧弹直击 460，邻格 86，随后燃烧 7.6 秒。高爆弹坑阻止补种 5.25 秒。炮火能打断扫射、击倒和炸伤己方步兵。落点既已标出，移除原目标不会让炸弹临时改道。

## 战场与镜头

- [镜头与模型](../../scripts/adventure/haze/field.gd) 以米为单位。[开场](../../scripts/adventure/haze/front.gd) 的机群、炮火和声音用同一个时钟。17.6 秒后才启用原生战斗。远处的钟楼、断树、落在阵地里的钢盔和遗体保留到开战。
- [跑兵](../../scripts/adventure/haze/crossing.gd) 根据实际路程驱动[骨架](../../scripts/adventure/haze/sentry.gd)。脚落入积水时挤起水冠，蹬离时向后泼水。第二人肩部中弹、摔倒和两名后续士兵被掀起都从受击姿势开始解算。迫近的弹道和中弹点在 [flak.gd](../../scripts/adventure/haze/flak.gd)。
- [兵种动作](../../scripts/adventure/haze/infantry.gd) 从原生步态取平均速度，再用移动组件实际走过的距离算脚步。[单兵骨架](../../scripts/adventure/haze/rig.gd) 驱动步枪、手台、弹链和身体。死亡时同一副骨架交给[摔落解算](../../scripts/adventure/haze/collapse.gd)，停止后可被后续爆炸再次掀动。
- [地面](../../scripts/adventure/haze/mud.gdshader) 把弹坑写进地形。水面反射叠加雨纹。[接触图](../../scripts/adventure/haze/tracks.gd) 的红、绿、蓝通道分别记录鞋印、压力波和倒影，另一个视口保存血液渗入泥土的范围。移动端省去远景镜像，保留地雾、水纹和落点。
- [炮火](../../scripts/adventure/haze/barrage.gd) 在同一个三维坐标提交烟团、火焰、泥柱和碎片。[战损](../../scripts/adventure/haze/smoke.gd) 按余震、撞地、烟尘回流的先后更新。本关隐藏双方血量和爆炸后的掉血条，保留受击、战损与死亡表现。只在本关的独立爆炸层接住土豆雷和樱桃的特效，收起漫画字样，从实际爆心喷出泥土或火焰，原生攻击结算保持不变。火爆辣椒的主火跟随每格原本的延迟和寿命，照亮地面积水。士兵只留军装骨架的遗体，避免焚化时再出现一次灰烬人形。
- 路灯花以灯罩为中心，照开约两格半内的浓雾和贴地毒烟，保护灯下植物免受毒烟伤害。移栽后光照跟着灯走。三叶草在吹风动作帧把浓雾推向右侧，吹走现有毒烟，雾墙退出后保持 8.5 秒再回流。期间新落地的烟罐也会被吹散。两种驱雾都不改变植物索敌，也不阻挡喷火和燃烧弹。
- [镜头](../../scripts/adventure/haze/impact.gd) 按爆点方向计算后坐、回摆和失焦。开场移动三维相机，进入对局后只移动战场画面。镜片上分开绘制泥、血与潮湿区域。[雾层](../../scripts/adventure/haze/air.gdshader) 在冲击时按风向改变密度，种子栏与菜单在此之后绘制。关掉可选渲染效果时跳过镜片污迹并减弱震动和曝光。
- [声音](../../scripts/adventure/haze/score.gd) 让军哨、警报和落弹声直接进入现有音效总线。机群与环境声、近爆与伤员、配乐分路处理。离开关卡时移除临时总线。
- [战地资源目录](../../assets/adventure/haze) 下每件 GLB 可以单独导入 Blender。普通单兵把骨号和材质类别放在 UV，面部原稿坐标在 UV2。近景跑兵把四路权重放在顶点色，四个关节号两两压入 UV2，UV 的横向整数部分选择材质。断树与电线的断裂标记保留在原模型的第二个 UV 分量中。

## 素材记录

- 取景参考采用用户给出的战地画面，以及 [《西线无战事》夜间照明与摄影](https://www.vanityfair.com/hollywood/2023/01/all-quiet-on-the-western-front-cinematography-oscars-awards-insider) 和 [《1917》夜景](https://ourculturemag.com/2020/06/28/10-stunning-stills-from-1917-2019/)。爆烟和听觉变化亦参考 [《西线无战事》视效制作访谈](https://www.awn.com/vfxworld/taking-old-school-vfx-approach-all-quiet-western-front) 与 [声音设计师 Frank Kruse 访谈](https://www.motionpictures.org/2023/03/oscar-nominated-sound-designer-frank-kruse-makes-some-noise-on-all-quiet-on-the-western-front/)。参考画面未打入游戏。海图封面取自本关机群飞过钟楼时的实时渲染。
- 依据 [Poly Haven CC0 说明](https://polyhaven.com/license) 使用泥土材质 [brown_mud_03](https://polyhaven.com/a/brown_mud_03) 和 [brown_mud_rocks_01](https://polyhaven.com/a/brown_mud_rocks_01)、墙面 [damaged_plaster](https://polyhaven.com/a/damaged_plaster)、钢板 [metal_plate_02](https://polyhaven.com/a/metal_plate_02)、木板 [weathered_peeling_timber](https://polyhaven.com/a/weathered_peeling_timber)、树桩扫描 [dead_tree_trunk_02](https://polyhaven.com/a/dead_tree_trunk_02)（原代理网格封装为 `splinter.glb`，另载漫反射贴图）和阴天环境 [wasteland_clouds_puresky](https://polyhaven.com/a/wasteland_clouds_puresky)。
- 关卡曲 [Armageddon Rave](https://suno.com/s/MylYzzf1jZV09kpT) 来自用户指定的 Suno 链接，音频流原样收录在 `resources/adventure/audio/haze/rave.mp3`。本条来源记录不代表音乐的发行许可。雨和低吼沿用项目音效，军哨、引擎、警报、枪炮等十三段音效为本关合成，使用局部混音总线。

### 近景角色与声音署名

以下三个原作均按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 授权。改编后的网格为 `sentry.glb`，贴图为 `sentry_*.jpg`。原作者未参与本关制作。

| 原作 | 作者 | 本关改动 |
| --- | --- | --- |
| [WW2 Soviet Uniform](https://sketchfab.com/3d-models/ww2-soviet-uniform-f85a4ed8c33a43eca1a7caa45f7acf99) | [tnnv](https://sketchfab.com/tnnv) | 取人物和军服，重新绑定关节，替换手部与帽子，拆分眼球、调整下颌与帽带，增制枪、手套、背带和弹药包。 |
| [Stahlhelm Helmet](https://sketchfab.com/3d-models/stahlhelm-helmet-a0ae41c430ac4f1190fff89a3c565b4a) | [Mr.Funny](https://sketchfab.com/Mr.Funny) | 调整比例、轴向与贴图，增加独立脱落支点。 |
| [Old Soviet Backpack](https://sketchfab.com/3d-models/old-soviet-backpack-bb89dfa7ec13478e85645497dfeafdcd) | [TwilightFox](https://sketchfab.com/twilightfox) | 贴合背部轮廓，转换贴图和坐标，独立模拟跑动惯性。 |

跑步动捕采用 [CMU Graphics Lab Motion Capture Database](https://mocap.cs.cmu.edu/) 的 09_01，经去根位移、双脚对相与关节重定向后用于 `sprint.gd`。The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.

从 Freesound 的 [CC0](https://creativecommons.org/publicdomain/zero/1.0/) 录音中截取泥水、碎石、呼吸、枪炮和兰开斯特飞越声，分层调速、滤波、混音后与本关合成声搭配使用。录音来自 [conleec 149245](https://freesound.org/people/conleec/sounds/149245/)、[EricsSoundschmiede 454623](https://freesound.org/people/EricsSoundschmiede/sounds/454623/)、[Breviceps 447928](https://freesound.org/people/Breviceps/sounds/447928/)、[Sheyvan 569735](https://freesound.org/people/Sheyvan/sounds/569735/)、[iwanPlays 567249](https://freesound.org/people/iwanPlays/sounds/567249/)、[surrey_film 162240](https://freesound.org/people/surrey_film/sounds/162240/)、[qubodup 239137](https://freesound.org/people/qubodup/sounds/239137/)、[qubodup 182429](https://freesound.org/people/qubodup/sounds/182429/)、[qubodup 67516](https://freesound.org/people/qubodup/sounds/67516/)、[darranambler 321669](https://freesound.org/people/darranambler/sounds/321669/)、[Kodack 256603](https://freesound.org/people/Kodack/sounds/256603/)。

本次新增的混音采用以下 Freesound CC0 录音，并叠加合成的发动机、金属啸叫、低频冲击和耳鸣。成品放在 [本关音频目录](../../resources/adventure/audio/haze)。

- 防空笛与远处的回声取自[guitarguy1985 87962](https://freesound.org/people/guitarguy1985/sounds/87962/)、[HootOwl 58927](https://freesound.org/people/HootOwl/sounds/58927/)、[PortableRecorder 813503](https://freesound.org/people/PortableRecorder/sounds/813503/)。
- 掠空声与炮击取自[craigsmith 486035](https://freesound.org/people/craigsmith/sounds/486035/)、[Zagge28 241837](https://freesound.org/people/Zagge28/sounds/241837/)、[qubodup 189778](https://freesound.org/people/qubodup/sounds/189778/)。
- 近处喊声与远处人群取自[Archeos 325548](https://freesound.org/people/Archeos/sounds/325548/)、[qubodup 166943](https://freesound.org/people/qubodup/sounds/166943/)。

### 六个事件的录音与模型

[车组](../../scripts/adventure/haze/carrier.gd)使用原创的 `halftrack.glb`，车身比例参考[半履带装甲车的历史照片](https://www.panzernet.net/domains/panzernet.net/panzernet/en/polopasy/251.php)。[履带着色器](../../scripts/adventure/haze/armor.gdshader)以 UV.x 区分零件，UV.y 存轮径或链节相位，UV2 保留转轴。两挺机枪和三人随悬挂运动，翻车时乘员保留座位上的关节姿势被甩出，第一次着地后才转入地面层。车尾触地时爆燃。同路伤兵、倒地者和遗体能被卷进履带，沾血后才留下暗红车辙。装甲车生命固定为 6000。

喷火器、油瓶与面罩在 `breather.glb` 中，使用原来的单兵骨号。[装备](../../scripts/adventure/haze/equipment.gd)按真实弹道和持枪手的位置绘制手雷、烟罐、火焰和降落伞。`grenade.glb`、`canister.glb` 与 `roundsilk.glb` 使用[同一套零件标记](../../scripts/adventure/haze/issued.gdshader)。伞绳与伞面在同一空间下随风摆动，近景着陆后才收伞。后景伞群只参与画面。

本轮混音使用下列 Freesound CC0 素材，经过剪辑、变速、均衡与分层，再叠加本关已有声音和合成声。音效随关卡一起加载。六种信号固定音高，关键起音独立于炮震滤波和常规枪声。警笛沿用上方三段录音的混音，新增的五段分别为 `pins`、`valve`、`star`、`battery` 和 `silk`，其中 `battery` 使用本关旧电台和合成报码。

- 履带与车体撞地取自 [qubodup 187676](https://freesound.org/people/qubodup/sounds/187676/)、[qubodup 187542](https://freesound.org/people/qubodup/sounds/187542/) 和 [qubodup 239137](https://freesound.org/people/qubodup/sounds/239137/)。后两段也用于照明弹、破片和野炮。
- 投弹、卡扣与阀门使用 [loganzsound 876008](https://freesound.org/people/loganzsound/sounds/876008/)。泄压、照明弹、空降气流与喷火起音使用 [wubitog 234782](https://freesound.org/people/wubitog/sounds/234782/)。
- 持续喷火取自 [SamsterBirdies 490166](https://freesound.org/people/SamsterBirdies/sounds/490166/)，伞布扯动取自 [IENBA 701647](https://freesound.org/people/IENBA/sounds/701647/)。

## 图集复用

以下为内置 ImageGen 工具的最终生成提示。后两张兵种图集沿用第一张的设计。透明图集原件与导入设置均在项目内。本版仅将行军原稿中的脸与衣料映射到相应部件，战斗动作与倒地由骨骼连续驱动。

<details>
<summary>assets/adventure/haze/march.png</summary>

```text
Use case: stylized-concept, production asset for an original dark antiwar side scrolling game. A SINGLE TRANSPARENT PNG PIXEL-PERFECT SPRITE SHEET, wide rectangular aspect ratio 3:2, EXACTLY 3 COLUMNS and 3 ROWS in a regular invisible 3 by 3 grid, total exactly NINE entirely separate full body sprites. Equal column widths and equal row heights. Ample headroom, absolutely nothing touches its neighbor. No shadow, NO LETTERS, NO grid, no scenery, no ground under the feet.
Character design: the SAME original undead infantryman in all nine, in strict flat side profile looking and moving LEFT, no perspective, boots pointing left, weapon POINTING TO THE LEFT. A macabre and expressive high-end 2D hand inked graphic novel character, clean bold near-black contour, thin ink detail, hard-edged painterly cel shading with restrained dry-brush grunge, pale cool edge light at the top. Big round skull fully one third of standing height, hunched forward, large cracked overbite slack jaw, patchy missing lips, huge round bulging bone-white eyeballs with tiny pinprick black dots looking left, visibly green-grey undead skin, very thin limbs with big leather army boots. Terrified exhausted expression. All in the same torn olive-grey long WWI trench jacket, dirty pale bandaged hands, tan canvas belts and pouches, scratched broad rim dark steel trench helmet, ragged cloth, dried dark blood and sticky mud. Readable silhouettes at 100px. Punchy dark charcoal vs desaturated olive vs pale khaki. Avoid photorealism, tiny faces, green toy soldiers, chibi cuteness. Entire figure must fit within each allotted cell WITH ROOM TO SPARE INCLUDING GUN. Consistent size.
TOP ROW from left to right: 1 walking LEFT mid stride holding a long bolt action bayonet wood rifle diagonally down left with BOTH hands; 2 aiming that rifle horizontally left at eye level with BOTH hands and braced legs; 3 sprinting LEFT, lunging forward at waist, charging with bayonet pointing LEFT ahead and RED GLOWING EYES, long running stride.
MIDDLE ROW: 4 walking LEFT with a big black belt-fed heavy machine gun across chest, dangling brass ammo belt; 5 crouched firing position facing LEFT kneeling behind the same heavy machine gun on short bipod pointing LEFT, no muzzle flash; 6 sprinting LEFT with round goggled gas mask with red glowing lenses and backpack of strapped red dynamite, no gun.
BOTTOM ROW: 7 commander striding LEFT in long charcoal greatcoat and officer peaked cap with red piping, carrying pistol down in left hand; 8 the SAME commander blowing a little whistle with one arm raised high to signal a charge to the LEFT, face visible; 9 hunched radio operator facing LEFT with a big green radio box strapped on back, tall antenna and corded telephone receiver to his ear, kneeling.
Render the nine separate original zombie soldiers as one artist with absolutely consistent style. Exactly 3 rows of 3, every last boot and barrel within its own cell.
```

</details>

<details>
<summary>assets/adventure/haze/fallen.png</summary>

```text
Create an ADDITIONAL matching animation asset for the original undead soldiers from the attached sheet. Transparent PNG sprite atlas, landscape aspect 3:2. Exactly THREE rows of THREE side profile figures each with even margins. This is a clean isolated cutout character sheet for a side scrolling anti-war game. All are the SAME original zombie soldier as top left of supplied art, carrying the same wood bayonet rifle and wearing the exact same battered helmet, green skin, single bulging white eye with tiny dot, olive and ripped long coat, muddy boots and bandages. Match the exact outline weight, detailed hand ink and punchy high contrast colors. Every sprite fits within its cell with ample transparent border, facing LEFT. 9 distinct poses that are different from the attached image, NO GROUND, NO shadows, NO environment or effects, NO LETTERS or labels.
ROW 1 from left to right, the rifleman with the bolt action rifle. 1 Left-facing exhausted walking CONTACT PASS pose with his LEGS CLOSE TOGETHER passing beneath his body, one foot flat on ground, other boot lifted, rifle LOW pointing diagonally down left. 2 Run animation PASS position, the red-eyed charging soldier with knees beneath him, boot kicked up behind him, the other boot almost on the ground directly beneath his body, leaning FAR FORWARD charging rapidly towards the left with horizontal rifle and bayonet thrust forward at waist like the top right of the original. 3 Terrified crouched on his knees and curled inwards, both hands covering helmet, gun dropped, no gun.
ROW 2: 4 Zombie in exhausted olive drab torn uniform staggering and arching violently backwards falling from gunfire, arms thrown out, dropped rifle, helmet falling off. 5 The same soldier DEAD lying sprawled face down flat on the ground, helmet on, arms outstretched to left, messy dark red blood staining coat. Profile. 6 The same infantry zombie DEAD with no helmet lying on back, knees bent, feet right, dead head rolled towards viewer, splatter of blood in ragged uniform and a cut across neck.
ROW 3: 7 Injured zombie with legs missing below hips crawling pulling himself along with both hands to left, grimacing with gritted teeth, trailing dark red blood. 8 A scorched dusty grey and brown zombie in torn olive uniform caught by a bomb blast, flung diagonally in the air sideways, arms flailing, spatter of blood, a boot missing, helmet falling. 9 A heavy machine gunner lying prone left facing and sighting along a belt-fed machinegun on bipod, legs extended, dangling belt, hands gripping the weapon.
Preserve the reference style and head:body ratio. Keep it powerful at tiny size, no cut off feet, silhouette of each of the NINE poses must be cleanly separated from every other pose by empty space. Every row has a clear space between it and the next. Transparent background.
```

</details>

<details>
<summary>assets/adventure/haze/steps.png</summary>

```text
Production animation sprite atlas. Re-use the supplied original hand painted undead infantry designs. Make a different animation sheet for the same game. Transparent PNG landscape wide 3:2, EXACTLY THREE ROWS AND THREE COLUMNS (3 by 3) of fully separate, ENTIRE head-to-toe left-facing soldiers. No shadows, no clipping or overlapping, leave clear space between all the sprites. Side view moving LEFT. Preserve THE EXACT dark bold inked contours, graphic novel cel shading, scratched helmet, big bony heads, torn WWI olive uniform jacket, muddy boots, huge white eye with tiny black pupil, blood spots and bandaged hands of the supplied sprites. The new sheet shows the same characters in these distinctly different poses:
TOP ROW 1: The radio operator of the bottom right of the reference, WALKING UPRIGHT to the LEFT with big army radio box and long antenna clearly visible on his back, one boot forward. 2: the same radio operator in the passing phase of his walking cycle, both feet close beneath his centre and one foot slightly raised, radio clear. 3: The officer with peaked cap, long dark coat with red piping and pistol in hand walking to left, mid-step feet close below hip and one leg lifted.
MIDDLE ROW 4: Same goggled gas mask zombie with red lenses and red dynamite pack from the reference, walking LEFT hunched, slower, both hands gripping shoulder straps, big step. 5: The same matching gas mask dynamite zombie SPRINTING LEFT in passing position with his torso hunched forward, legs crossing together under him, one boot on ground and other kicking up behind. 6: That same dynamite backpacker diving horizontally to the LEFT with arms out, bright red goggles, dynamite wires clearly visible, unlit.
BOTTOM ROW 7: The belt-fed machine gunner walking LEFT carrying his gun with dangling ammo belt identical to reference, mid-step both feet close below hip, one foot raised. 8: bayonet zombie from top left, pitched sharply forwards in a vicious headfirst lunge biting left, jaw wide open, bayonet pulled back, both legs bent. 9: The same rifleman on one knee cocking back the bolt of his rifle, which is held up diagonally LEFT and up. No weapon flashes.
Single cohesive high end production animation sheet with nine distinct poses, SAME face sizes. Transparent background and no words, no labels, no scenery.
```

</details>

<details>
<summary>assets/adventure/haze/bursts.png</summary>

```text
Use case: stylized-concept. A transparent 2D cinematic VFX texture atlas for a brutal historical battlefield game, wide 3:2 aspect ratio. Exactly SIX SEPARATE sprites, each centered in its equal square, THREE columns and TWO rows, entirely isolated by a margin of transparent pixels all around. No background, no labels, no other elements, no ground plane, no black backdrop. Realistic gritty painterly textures in very fine detail with rich tonal depth and ragged fibrous edges. TOP ROW from left to right: 1) violent round bomb explosion burning white hot at heart with fierce yellow-orange rolling fireball surrounded by charcoal billowing puffs and dark cinders suspended in air. 2) A jagged tall fan-shaped vertical plume of blown-out dark mud and soil bursting straight UP from a shell impact, ejected small jagged fragments, distinct diagonal streaks and dust upward with pale grey lighting. 3) one MASSIVE isolated dense cloud of soft blue-grey volumetric smoke billowing with pale silver edges, organic curls and wispy outer edges with soft transparency. BOTTOM ROW: 1) ragged tall licking fire with white hot yellow base and thin saturate orange and red flame tips. 2) a single dark muddy oval shell crater as seen at high oblique angle from above with raised ridges of churned wet earth on its rim and murky blue black water pooled in center. 3) a wide irregular deep maroon dried blood pool soaked into rough soil with erratic dark wet splashes around, top-down. Strict atlas format. Maximise quality and brush texture. Keep every distinct sprite INSIDE the square of its own, room between all six elements.
```

</details>
