# 丑小狸的压轴戏 · 原画与机关

[演出与数值](carnival_tonight.md#丑小狸登台)　·　[台上戏](carnival_rush_art.md)　·　[七名演员](carnival_players.md)

## 摄影和表演

丑小狸的动作底本是项目方确认的立绘与表情动作表。新增关键姿势由图像生成工具参考设定补绘，按本场的视线和手中物挑片、修订，再预制成透明图集。拍表、假面的墨线、银幕、灯光、口型和机关的运动由脚本控制。每幅以真实轮廓取透明区，足边放在棋盘脚点上。倒立、失衡和冲镜不把头顶等同于等身高度，脚点允许在画外。上台待机继续沿用双靴定住的四拍小摇和大摇。红场用两小节跺脚、收下巴、昂头的另一组曝光。混合做法保留二维表演的不等时停格，只把有明显翻面和遮挡的硬道具做成几何体。

[十二盘片与原画登记簿](../../scripts/character/zombie_boss/carnival/marks.gd)新增 154 个动作编号，每格依次存图集号、像素框、足底、等身高、唇心与遮口半径、唇线角度、两靴接触区、眼心、画面左手和右手。后三点以足底为原点。唇片由[原来的表演器](../../scripts/adventure/carnival/performer.gd)曝光，挡住嘴或高速背身时画稿保留原口。两路摄影机独立取景，演员与[图鉴小剧场](../../scripts/character/zombie_boss/carnival/playbill.gd)复用这些表演。

| 图集 | 演出 | 动作名 | 格数 |
| --- | --- | --- | ---: |
| [headfirst](../../assets/adventure/carnival/rush/headfirst.webp) | 冲出舞台与鞠躬 | bounds、outrun、floorbow | 12 |
| [cascade](../../assets/adventure/carnival/rush/cascade.webp) | 抛接、险球、失手 | flick、juggler、chuck、butterfingers | 16 |
| [punchline](../../assets/adventure/carnival/rush/punchline.webp) | 高难动作、摔倒、扔单 | highwire、pratfall、sulk、discard | 16 |
| [vainglory](../../assets/adventure/carnival/rush/vainglory.webp) | 发怒、跺脚和昂头 | rancor、spleen、clench | 12 |
| [noapplause](../../assets/adventure/carnival/rush/noapplause.webp) | 倒彩、争吵、找回笑容 | jeered、tantrum、manners | 12 |
| [ears](../../assets/adventure/carnival/rush/ears.webp) | 竖指点名与礼炮齐响 | orders、cueball、bangbang | 12 |
| [matinee](../../assets/adventure/carnival/rush/matinee.webp) | 装兔子、亮相、驯兽 | lapin、ringmaster、topdog | 11 |
| [cardsharp](../../assets/adventure/carnival/rush/cardsharp.webp) | 摊牌、亮刀、掷出 | seven、fanning、dealt | 12 |
| [tumblerina](../../assets/adventure/carnival/rush/tumblerina.webp) | 握杠、转体与下落 | loft、swallow、somersault | 11 |
| [meltdown](../../assets/adventure/carnival/rush/meltdown.webp) | 撕屏、抬柜、扔向过道 | hijack、heave、scrap | 12 |
| [malfunction](../../assets/adventure/carnival/rush/malfunction.webp) | 遥控器、抢跑和连环倒霉 | clicker、fluster、mishap | 12 |
| [farewell](../../assets/adventure/carnival/rush/farewell.webp) | 扼住话筒、八连砸和白花 | strangle、hoist、strikeout、buttonhole | 16 |

`topdog3` 与 `loft1` 没有选进正片，保留原序号间隙。另有七张图给特写与道具使用。血条和图鉴读 `livemask`，面具台用 `catcalls`，三只球用 `cherries`。兔子先在 `stooge` 抢走话筒，右银幕背面贴着同一个笑脸。拆掉屏幕见到的戴耳机导播用 `producer`。秋千飞向观众时 `snatch` 负责近景手势与眼神，离场植物取自战斗本身。

[签名段](../../scripts/character/zombie_boss/carnival/autograph.gd)从后排飞来一张闭眼假面。`autograph` 根据手套、长甲与袖口补了握笔极近景，毡头登记在 (135, 837)。先划耳朵，点上叉号眼和虎牙，再把落款当作出手的预备动作。墨迹写在同一张 `catcalls` 的红色背面，旋回台口亮第一席，再听到四声递进的落座音。过半血扔走节目单，翻到背面是同一枚落款，已经被她用红笔划掉。

## 飞出镜框的两件道具

[收音头](../../scripts/character/zombie_boss/carnival/chrome.gd)从四十段截面环接成，栅条、黑色胶木杆、金属套、镶边和蝴蝶结各有硬边分色。手上两只握点决定杆尾，收音头沿透视深度走，镜头看到顶部时才能数清横槽。可见轮廓由[外壳墨线](../../scripts/character/zombie_boss/carnival/etching.gdshader)补齐。第八响后大话筒失压，下一幅换成一朵花。

[旧银幕](../../scripts/character/zombie_boss/carnival/falling_screen.gd)取自真正挂着的右柜，复用漆框、扫描线、接缝和回放材质。先脱索，抡到头顶时短暂看见压口、通风片和兔贴纸。碰地时沿最后一次三维投影切成三十片三角形，纹理还挂着她摔倒的画面。没有来回复制整幅图像。只有银幕真的落地，才会露出身后导演席。中途破防会把右机挂回原处。

## 猩红场和画框之外

[二阶段调度](../../scripts/character/zombie_boss/carnival/red_show.gd)从半血转场交回控制时接班。主演脚下的棋盘仍在运行。乐拍取自《Seu otaku feio e nojento!!》的唱针，快捷跳过、倍速和音乐循环各走原来的时间轴。

- 摇臂每八拍换手，沿实景三维光轴作横滚、推轨和变焦。她抓吊钩时回正，叶片和子弹下面的斜台按格投灯。反冲波只在落地后从命中位置传出。第 160、192、256 拍附近的间奏露出朱、黑、纸白三色。
- 「禁止回放！」第六拍，[整台电视](../../scripts/character/zombie_boss/carnival/frame_grab.gd)被她从两侧扣住。视口整体缩放和倾斜，里面的按钮、格子和原生触控一起走。暂停、被击败、失守和场景退出时交还原画幅。
- 右柜确实砸碎后等两拍，兔子重新开机。[后幕](../../scripts/character/zombie_boss/carnival/rear_screen.gd)把刚才摔倒的实录放大。三拍摔下去、两拍瞪眼、一拍手摇倒回。跳过中场时沿用演员补拍。中途打断拆屏时，完整的右柜仍能挂回去。
- 「演出超时」按当场抽到的节目换光。飞刀交叉、冰雹冷蓝、奖杯铜金。抡话筒时纱幕上的黑影与演员握的是同一件三维道具。最后一锤砸穿[镜片](../../scripts/character/zombie_boss/carnival/broken_glass.gdshader)，洞里的眼神跟玩家的指针，白花弹出时换一张脸。七连刀只让最后一把划开画幅。
- [观众](../../scripts/character/zombie_boss/carnival/chorus_line.gd)在倒彩中接力起身。再次争吵、她点到第三排时，观众拿开场那六笔花押挡住脸，再跟两边包厢一起翻到她的营业笑脸。

### 回屏近景

[胜利段](../../scripts/adventure/carnival/curtain_call.gd)的 `W04_03` 继续使用同一条台词与声音位置。前 53.6% 看向玩家，露虎牙、吐舌、抬手假装反胃。后半眨眼笑场，强串扰留到断电。嘴片绕过虎牙和粉甲，后半换整张表情。另一条 `W03` 的吐舌收尾独立保留。

下表记录本轮内置图像生成工具的绘制提示要点。三张图在 `assets/adventure/carnival/rush`，由 Godot 加上指尖、机壳、信号和口型。

| 画稿 | 绘制提示 |
| --- | --- |
| [queasy](../../assets/adventure/carnival/rush/queasy.webp) | 与眨眼画稿同角度、同一组冷绿色柜门和洋红轮廓光。半睁的玫红眼睛斜着往镜头下方看，手背举起虚掩嘴，撇嘴露小虎牙和舌尖。保留正常脸色和利落的下颌线。 |
| [last_wink](../../assets/adventure/carnival/rush/last_wink.webp) | 横幅动画极近景，沿用定稿的双色短发、粉色发卡、菱格帽、三角脸妆和露指手套。歪头看镜头，一只眼弯起来，吐着舌头没憋住笑，小拇指翘起。无字。 |
| [out_of_frame](../../assets/adventure/carnival/rush/out_of_frame.webp) | 将旧稿 `seethe` 向下扩成方形。保持夸张的怒眼、小菱形瞳孔、发梢与咬牙的表情，去掉两个拳头，补齐大袖、褶领和边缘的头发。眼睛落在画幅上三分之一，留出两侧给独立的手。 |

## 谁在鼓掌

被击败后先听两次孤掌，再回到她发现直播还开着的脸。[透视片](../../scripts/character/zombie_boss/carnival/ovation.gd)用蓝黑底、瓷白骨片与朱红心匣，完整长度 39 格。第 10 格和 27 格（从零起算）在胸前各拍一次。头骨上仍有发夹、菱坠、帽铃和眼下的黑痣。第一次能看见两只手举得很远。第 15 格切近，照出给自己鼓掌的那一双藏在肋骨里。尾部四格猛然翻向镜头，下一格回到彩色。

骨节、牙齿、肋骨、手套与拍手机关全部由 Godot 矢量绘制。两端轴心始终相连，合掌时腕轴向心滑动，手转到侧面，心匣弹一下。两遍用 `hand` 与 `clack` 合成各自的击掌声，卷头用 `tapglass`、`snap_zoom`，进心腔时用 `clutch`。如果最后的致命伤来自她自己失手的球，前 3 格先冲过来一张球的脸。只取结算当下的球号，不保留已经退场的招式或敌人。

## 从左屏抄近路

她刚从右边的格子爬起来，往右跑就碰不到主持台。于是让她把玩家面前的镜头也当成一块玻璃。扑上来用的还是入场时的 `outrun1` 和 `outrun2`。鞋底那粒菱形中心相对定位点是（−44，−216），等身高 694。在[退场分镜](../../scripts/character/zombie_boss/carnival/feature.gd)中，贴近时把菱形收在镜头中心，沿着同一条斜轴，接[左柜玻璃里的橡胶鞋印](../../scripts/adventure/carnival/splay.gdshader)。换原画时一起检查鞋底方向、菱形位置和压印角度。

左柜往后一缩，她从发热的脚印里跳出来。第一只脚踩实才切换支撑腿。继续向右跑两个半周，在圆台上急停。这样和谢幕时冲进右柜的起跑方向相同，黑袜、菱格袜、发夹的位置也保住了。右柜砸掉过，才有[兔导播合窗](../../scripts/character/zombie_boss/carnival/projectionist.gd)和[备用机坠落](../../scripts/character/zombie_boss/carnival/lens_pair.gd)。机房在二维前景，取三维铜框下沿两处实际投影实时[裁切](../../scripts/character/zombie_boss/carnival/occlusion.gdshader)，跑动中能看到卷帘门从上往下被挡住。

接电时从半血留下的表演里找第一格 `pratfall1`，前一拍抢播飞出去的十七格，后一拍把跌坐放慢到十一格。卡座响用 `locker` 和 `clack` 叠加，跌坐再补一记 `boot`。镜头收成双人景，一边直挺挺、一边四脚朝天。最后这一格锁平机位，留给观众笑。

## 非人声拟音

[调音台](../../scripts/adventure/carnival/orchestra.gd)中趴地、打滑、绊索与摔门用 `trapfloor`、`stretch`、`tripwire`、`lidfall`。抛接中每颗球的接力、爆炸和掉落分别用 `bonbon`、`spitfire`、`lostmarbles`。礼帽、绒毛、掠镜、甩鞭和砸柜的碎片声用 `shellgame`、`plush`、`snag`、`licorice` 和 `aftershock`。话筒里的啸叫、大件失重、砸地、折断和弹簧花用 `howlround`、`cranium`、`crashbar`、`buckle`、`sprout`。这些都是为动作单独合成的音效，不包含角色录音。

## 原画提示记录

每节注明参考材料。标为「通用要求 + 下文」的请求先使用下列原文，再接该节内的分镜描述。其余各节给出单独的请求原文。`footage` 是下一节 `outrun` 修订前的原稿。

```text
Use case: identity-preserve. Professional 2D ANIME GAME ANIMATION KEY SHEET. The same adult ringmistress from the provided design. Reference 1 is the approved full design, reference 2 the character's expressions and poses. Sharp clean Japanese animation cels, precise fine aubergine line art, graphic FLAT shadow shapes in cool plum, warm ivory fabric, fresh fair complexion, rich raspberry and near-black darks. Beautiful, wicked, charismatic and magnificently expressive, strong gesture, dramatic timing. Same slim adult build and head-to-body proportions as reference 1, defined features and hands with five fingers. Sharp fuchsia eyes and black cheek diamond. Short dark wavy bob with a big WHITE streak on screen RIGHT, raspberry-dipped tips, crossed pink hairpins on screen LEFT. Black-white harlequin jester hat with white balls, ivory ruff, fitted diamond half-vest, white shorts, magenta lining of pointed double tails, two flared white bell sleeves, black fingerless gloves with pink nails. Patterned white stocking with black diamonds and black straps on screen LEFT and plain black stocking on RIGHT, chunky black buckled platform boots. No ears, no tail, no redesign. Transparent square sprite sheet. EXACTLY FOUR separate full-body cels arranged in a neat 2x2 grid (top left, top right, bottom left, bottom right). One full silhouette filling EACH quadrant, comfortable narrow TRANSPARENT GAPS horizontally and vertically, no overlap, NO crop (include every hat bobble, locks of hair, fingers, toes and heels). Empty transparent background. No dividing lines, labels, words, arrows, floor, shadows on the ground, blur, lighting effects, motion trails, decorations or action lines. Only draw the four figures.
```

<details>
<summary>bounds　·　确认立绘，动作和表情设定　〔通用要求 + 下文〕</summary>

```text
SINGLE ACTION: she launches herself off the stage straight at the audience in one mischievous vault. Holds a small wireless vintage silver radio mic in the gloved hand on screen RIGHT. Stage camera in front, by the end high angle.
1 TOP LEFT. VERY compact preparatory DEEP SQUAT. BOTH knees bent deep and spine leaning forwards, both feet to the ground. She is staring up devilishly right at me with a CLOSED narrow smile and spreads the hand on screen LEFT like a sprinter touching the floor. Her microphone swings back in the other hand. Her hair and hat tips still flying upwards.
2 TOP RIGHT. Springing high: strong vertical STRETCH, both boots have left the floor, the black boot trails down, white-patterned knee tucks up high, arm on screen LEFT reaching STRAIGHT UP to grab the spotlight, head tilted, joyful crescent eyes and sharp-toothed laughing smile, microphone hand to the side. Hair, sleeves and tails trail down.
3 BOTTOM LEFT. Midair, now at the peak of the vault. She tilts forward with one knee bent up and one boot trailing behind, leaning out at us with the outstretched black gloved hand on screen LEFT reaching into the camera in dramatic foreshortening, sly eyes open and grinning, hair streaming up and back. Microphone hand by her mouth. Floating, NOT standing.
4 BOTTOM RIGHT. Strong rush towards us! Wide-angle perspective looking DOWN as she nearly collides FACE-FIRST into the lens. Face and open hand on screen LEFT much bigger now (her head takes up 44 percent of this pose), see her manic wide pink eyes, manic thrilled laugh. The whole rest of her body including both little kicking boots and coat tails still visible FORESHORTENED behind her, knees bent back. Think a cinematic 14 mm fisheye lens. Keep a SEPARATE self-contained silhouette within this quadrant. Each drawing has both normal hands and two feet.
```

</details>

<details>
<summary>footage　·　确认立绘，动作和表情设定，bounds　〔通用要求 + 下文〕</summary>

```text
ANIMATION 2. Direct continuation of image THREE. A single fast vault. Like the previous sheet she holds a small wireless vintage silver radio mic in the black glove on screen RIGHT.
1 TOP LEFT freeze a second AFTER drawing 4 of reference three: she has almost OVERFLOWN us. Strong foreshortening as her hand is just passing the lens, eyes wide, teeth clenched, one shoulder forward. Black boot HEELED back and pumping forward, torso swinging to face towards screen LEFT, three-quarter view. White leg folds back. The compact body and BOTH feet fully visible.
2 TOP RIGHT. The BOTTOM of her chunky BLACK platform boot sole aimed RIGHT AT THE LENS, in enormous wide-angle distorted foreground. Strong graphic angular tread like thick blade-shaped black rubber steps, a sculpted MAGENTA FOUR-POINT DIAMOND logo in the middle of the sole. Her fully-clothed figure, with face visible past the sole, remains behind the boot, tipped diagonally right in an outlandish comic pose, mischievous squint, hat and hair and mic in the air. Extreme forced perspective, focus entirely on this huge boot almost filling the quadrant yet NO CROPPING.
3 BOTTOM LEFT. The camera has pulled back. She is nearly landing facing screen LEFT, running in the air. Full SIDE profile. White diamond leg extends DOWN toward the boards, black leg bent back, feet pointed at floor. Dark hair, tails, sleeves and arms still streaming up on the diagonal to the right, eyes fixed on the landing, brows down.
4 BOTTOM RIGHT. Both boots just hit the floor, facing SCREEN LEFT. She is crumpled down, one knee on the floor, gloved hand touching the floor, face looking down at the boards. Shoulders low and hair, hat tips shooting UP, tails still in the air, boots wide apart. Keep poses dynamic, charming and graphic. The microphone cannot float.
Every drawing entirely separate with transparent margin especially around the outside. No motion lines.
```

</details>

<details>
<summary>outrun　·　修正 footage 顶右手指和鞋底，确认立绘　〔独立〕</summary>

```text
Precise correction to original transparent sprite sheet #1. Exactly four action drawings of the SAME ADULT female harlequin ringmaster in a 2 by 2 grid. Keep image #1's square composition and gestures, fully separated cels, style and all details. MAKE IT A LITTLE SMALLER ADDING A QUIET 3% EMPTY TRANSPARENT MARGIN around every cell. Complete full body drawings. NO shading on ground, no cast shadow, no words, no effects.
Important localized anatomy correction: The TOP RIGHT drawing of the ringmaster jumping with one platform boot foreshortened towards us has a stray THIRD hand. ERASE completely the far-left stray glove and sleeve directly above the sole on the top RIGHT drawing. Only TWO arms and TWO hands total on this character, one holding a microphone and a SINGLE gloved arm stretching back. SHOW THE OTHER BLACK STOCKING LEG trailing behind her to the right with matching boot. She has two legs. The pink diamond tread on the boot sole should be the main subject. Her face should still be visible past her boot, winking with a closed smile. Keep everything else about that dynamic foreshortened drawing.
Also avoid crop in other drawings: finish the very lower edge of the FRONT BOOT SOLE in TOP LEFT so we can see the entire tread of the boot, also ensure every toe and fingertip below is complete and hat tip above. Match the beautiful detail in the other three drawings exactly. Image #2 is her design model.
```

</details>

<details>
<summary>floorbow　·　确认立绘，动作和表情设定，outrun　〔通用要求 + 下文〕</summary>

```text
Keyframes to follow last drawing of REFERENCE THREE. ALL FOUR full, same character, seen from front at normal angle, facing slightly to screen LEFT. She has just landed on the floor, small wireless silver radio microphone in hand at screen RIGHT. ALL FOUR poses have both chunky boots firmly planted far apart on the same horizontal baseline, the feet don't move. SINGLE ACTION rise out of a low landing in four consecutive drawings.
1. TOP LEFT. LANDING FOLLOW-THROUGH. Very similar to bottom right cel of image 3, she is VERY LOW TOUCHING THE FLOOR between her boots with the fingertips of her glove at screen LEFT. Face lowered, hair swinging down on both sides of her chin, hat ends settle lower, her eyes not yet visible.
2. TOP RIGHT. Still crouched exactly the same with the hand on the floor but she LIFTS HER FACE TO LOOK UP and has a deliciously malicious CLOSED mouth, upturned smile and dreadful bright pink eye contact. Her fringe and hair and hat still low, close around her shoulders.
3. BOTTOM LEFT. She slowly rises halfway by straightening both knees a little. Still very much bent forward in the waist, leering at the audience with a wicked CLOSED grin and looking up through her fringe. The free hand on her screen-left knee, right hand holding microphone just below chin. Both long pointed coat tails swing behind her, layered hair starts lifting.
4. BOTTOM RIGHT. She pops up into an emphatic standing pose, proud, hips cocked toward screen RIGHT, hand on hip on screen LEFT, microphone beside her mouth on screen RIGHT, eyes sparkling, wild hair and lively hat, smug knowing CLOSED smile with visible little fang. Full glamour, fresh stylish cel anime. Exact white diamond leg on left, black on right. Clear space around each and no crop.
```

</details>

<details>
<summary>flick　·　确认立绘，动作和表情设定，juggler　〔通用要求 + 下文〕</summary>

```text
Reference 3 shows FOUR PEAK positions of her juggling. Please draw the FOUR INBETWEENS ALL DIFFERENT FROM REFERENCE 3. Four sequential ANIMATION cels, fixed front camera. Keep standing feet exactly like image 3. EMPTY slender hands, gathering air under IMAGINARY balls. Both hands held at SIMILAR HEIGHT in each image and waist level or lower, elbows bent, BOTH palms facing up or in front, fingers poised to catch. NO props at all! top left hands low, almost touch as crossing just below her waist, mischievous closed-eye smile. Top right one hand scoops to screen left, BOTH hands at waist height out to both sides, slightly hunch, looking sideways sly smile. Bottom left knees bend a little, palms up both out to the sides below the hips scooping up, chin raised fanged laugh. Bottom right she smiles charmingly, a fang shows, both arms floating with fingers open around the hips. Constant camera and character. Make sure both hands are below chest, cupped up always. Full boot soles and tiny gaps between each silhouette.
```

</details>

<details>
<summary>juggler　·　确认立绘，动作和表情设定　〔通用要求 + 下文〕</summary>

```text
Draw four sequential animation key poses in the SAME FRONT VIEW for the diva's smooth three-ball juggling cascade. Important: BOTH upturned hands EMPTY, NOTHING in the air. Balls digitally added later, no microphone either. She has a broad stance facing camera with feet apart and knees slightly bent, only the hands and face and torsion change. Sleeves flow. TOP LEFT key A: left of image glove palm up and OPEN just below waist, catching invisible ball low outside his left hip; opposite palm up near chest doing inward toss, her pupils track up to the right with playful little sly grin. TOP RIGHT key B: weight shifts left; screen left upturned palm now flipped up inside chest height launching invisible ball with an exquisite flick of her fingers; screen RIGHT open hand spreads out low to receive. Proud tilted chin looking up, small open grin with fang. BOTTOM LEFT C: reverse the up/down pattern, right of screen palm flips up to shoulder, screen left open hand down and outside to catch, she laughs with fang, eyes sparkling. BOTTOM RIGHT D: screen left palm raised high in toss, right palm out at waist level, head tilted following upwards but gives us a side-eye, cheeky evil grin. Sense of effortless elegance on stage, focus on precise empty gloved hands and expressive eyes. No symbols or props.
```

</details>

<details>
<summary>chuck　·　确认立绘，动作和表情设定，juggler　〔通用要求 + 下文〕</summary>

```text
Four dynamic key drawings of a single theatrical OVERARM THROW OF AN INVISIBLE BALL TOWARD SCREEN LEFT, full body, fluid extreme expressive gesture and line of action. Feet always point LEFT, face looks to the LEFT EDGE of the sheet. IMPORTANT EMPTY HANDS, objects are animated separately, NO props. TOP LEFT: she nonchalantly catches with both palms spread at shoulder height, leaning back, one eyebrow up, sneering toward her left victim. TOP RIGHT: athletic wind up like a gleeful baseball pitcher, one knee up, one open throwing hand high over the shoulder way back on screen right, tilts torso away from target, closes one eye. BOTTOM LEFT: huge dynamic lunge toward SCREEN LEFT, she FLINGS out the throwing open hand towards screen left at face height with forced perspective and a big joyful fanged smile, other arm extends back and her rear foot lifts off the ground. BOTTOM RIGHT: exaggerated follow-through folds WAY down, hair and tips of hat flying, fingertips down almost to ground at screen left, free boot kicked up far behind her on the right. Bouncy gorgeous action, no effects.
```

</details>

<details>
<summary>butterfingers　·　确认立绘，动作和表情设定，juggler　〔通用要求 + 下文〕</summary>

```text
Now four outrageous slapstick FAILURE key poses in one sequence. Reference 3 is our juggler stance. She drops the invisible juggling balls! NO props, effects, lettering, smoke or punctuation please, hands are empty. Top left: facing front as in reference 3, feet apart, she whips head up to watch, BOTH hands held out cupped, eyes enormous white discs with tiny stunned raspberry pupils, shocked little square mouth. Top right: bending forward, scrambling both hands out in front as if to catch rain, teeth gritted, really wide terrified eyes, sweat flying off. Lower left: the moment she realises she's messed up, both hands grasp sides of head, whole body stiff and knock-kneed, baggy sleeves flying, white horror eyes and screaming vertically exaggerated rectangular mouth like reference 2 bottom right shock face. Lower right: full body springs back from the explosion like a starfish, hair up, hands flung open, legs kicked out comically with boot soles foreshortened toward viewer, EYES CLOSED SCREAMING in comic panic. Clean readable silhouette, fit everything.
```

</details>

<details>
<summary>highwire　·　确认立绘，动作和表情设定　〔通用要求 + 下文〕</summary>

```text
Four extreme key drawings of ACROBATIC ANTICS for our spectacularly overconfident circus diva! Athletic elegant show-off trick in the air, then she messes it up. Empty hands, no props or microphone, no lines or decor. Top left: balances gracefully on tiptoe on one chunky boot, other knee pulled up to waist, arms extended like tightrope walker, front view eyes closed and magnificent showoff smile. Top right: AIRBORNE leaps up turning in profile to face screen left, one leg stretched back, one leg tucked, arms up in elegant arc, hair and tails billow behind her, wide smile. Bottom left: aerial back-tuck flip in the air, upside down head downward, boots overhead, knees and arms tucked, giddy face, hair falling, clean tight curling silhouette. Bottom right: rotated halfway between upside down and right side up, now sideways with head and hands on left, flailing legs on right, eyes suddenly bulge wide in circular DREAD with tiny pupils, mouth a square of shock, like she's just realised she's caught her heel in something. Include boots completely. Big strong silhouettes readable at 200 pixels.
```

</details>

<details>
<summary>pratfall　·　确认立绘，动作和表情设定，butterfingers　〔通用要求 + 下文〕</summary>

```text
Key poses for a very funny pratfall recovery. Following the last pose of reference 3. SAME fixed frontal camera, only the character, EMPTY hands, no microphone or props. TOP LEFT: landing hard on her rump, comedic squash, both legs bounce up in FRONT revealing the boot soles, palms flat on the floor to each side, messy hair and bouncing hat, eyes squeezed tight in pain, gritted teeth. TOP RIGHT: settles sitting on the floor both legs splayed in front of her soles on the ground pointing towards viewer, both hands planted on ground either side, eyes wide open blank shocked face, mouth tiny, one hat tassel landed on top of head. BOTTOM LEFT: same sitting pose with a hand rubbing her aching head, eyes very annoyed, visibly red-faced, clenched teeth tiny fang aiming a death glare directly at viewer. BOTTOM RIGHT gets up onto ONE knee holding the other bent knee, other hand still touching floor, dagger gaze and irritated pout, one crooked hat bobble. Cute outrageous slapstick, bold readability.
```

</details>

<details>
<summary>sulk　·　确认立绘，动作和表情设定，pratfall　〔通用要求 + 下文〕</summary>

```text
Same adult ringmistress, recovering from a humiliating fall in front of a live audience. These are the quietest moments in the entire game. FOUR FULL BODY sequential frames in same front view and SAME outfit, MATCH image 3's last pose for continuity. NO props or mic except for the ONE SINGLE printed card in last pose. TOP LEFT: she is rising from a crouch both hands on knees, head hanging low, flushed cheeks, her eyes totally concealed in deep BLACK shadow beneath her bangs, hair hanging over her eyes. TOP RIGHT: she's now standing upright with shoulders slumped, chin down eyes completely hidden under a jet black band of hair shadow, arms loose at sides fists clenched. She looks deadly quiet. BOTTOM LEFT: same as top right but JUST her chin and one eye have risen enough for a single bright narrow raspberry pupil to glower from inky shadow under black bangs. Flat closed-lip stare at camera. BOTTOM RIGHT: she holds up a single crumpled cream vaudeville programme sheet (a card with just one BIG dark crimson diamond in center and a simple gold border, no words) in one hand before her at heart level, looks down at it with both eyes shrouded again. No props in other drawings. Powerful suppressed rage.
```

</details>

<details>
<summary>discard　·　确认立绘，动作和表情设定，sulk　〔通用要求 + 下文〕</summary>

```text
CRITICAL SAME POSE CONTINUITY from reference 3 bottom right: standing straight feet apart looking down under the BLACK shadow cast by her bangs. Throwing the programme leaflet away in the MOST DISMISSIVE gesture. TOP LEFT same as last pose of reference 3 (one ivory programme card with single crimson diamond held at chest height) her glove crumples the cream paper card with one hand AT HER CHEST, one tiny red pupil visible in shadow. TOP RIGHT her right arm (on screen LEFT) has FLICKED out violently to the LEFT, still at chest height, back of hand towards us, fingers splayed (the card is gone, hand is EMPTY); head still bowed in black shadow. BOTTOM LEFT still facing straight, that one empty hand starts to drop to her side, other hand clenches into fist, hair and sleeves billow upward as she stares with bright scarlet eyes from the shadows beneath jet black bangs, mouth very small, closed. BOTTOM RIGHT: that same stance except feet wider, both fists clenched and down, arms held AWAY from her body, lifts head, teeth gritted, glaring narrow fiery crimson eyes, hair and coat billow like a furious ghost, INCREDIBLE IMPACT but same costume and absolutely no effects. The very first frame only has the crumpled card; last three frames all hands EMPTY, no programme cards.
```

</details>

<details>
<summary>rancor　·　确认立绘，动作和表情设定，discard　〔通用要求 + 下文〕</summary>

```text
Key animation. Continuing EXACTLY from bottom right pose in reference 3, she has finally lost her temper. Draw 4 successive cels of a barreling furious boxing shuffle breathing loop. Keep the same fixed front camera and register both boots on the same baseline. Knees slightly bent, feet WIDE and planted, shoulders hunched, thick near-black triangular SHADOW MASK over her eyes made by her bangs, intensely glowing red-pink eyes with white slit pupils and vicious tight bared clenched small teeth. Face visible in every drawing. Both fists tightly clenched. No paper, no microphone.
1. Top left she is leaning forward towards the viewer snarling with fists on either side of her hips and elbows away from her body; hair still flying up.
2. Top right she shifts all her weight into her screen LEFT knee, left shoulder comes higher and left fist comes up to chest, arm on screen right low; hair swinging to the right.
3. Bottom left a really strong screen left accented lean, full body diagonally lowered towards screen left, elbow back and fist on screen left raised right beside her chin. Other fist low. Head cocked, mugging sarcastically in disbelief.
4. Bottom right she springs back to a taller centered pose, both elbows flung away from her body and both clenched hands close to her chest, chin raised, SHADOW MASK and tiny crimson pupils and fanged laugh open mouth.
All FOUR on their feet full standing figures, identical scale, maintain model throughout.
```

</details>

<details>
<summary>spleen　·　确认立绘，动作和表情设定，rancor　〔通用要求 + 下文〕</summary>

```text
Key animation. Continuing reference 3 precisely, same frontal fixed camera and registration, very WIDE stance, hunching her shoulders with hands clenched into fists and boots planted at the same positions as ref3, sinister open carmine eyes with WHITE pupils glowing from the deep triangular near-black shadow of her bangs over the eyes in all frames, teeth showing, clenched fang grin.
4 new cels for the OTHER side of this shuffle: upper body MUST lean to the LEFT side of the image (towards the diamond-patterned stocking, away from the black stocking), hair flaring to the RIGHT edge of picture. Do NOT flip the costume or drawings. Keep her bent knees and hips facing front.
A: centered near the top like about to snap her upper body forward, fists guarding neck, hunched, glaring into camera.
B: white diamond stocking knee slightly bent, shoulder line tilts downward to screen LEFT, head left of center, fist on the LEFT side of frame (same side as white stocking) near her chin, other fist dropped beside hip.
C: bending towards her TATTOO DIAMOND WHITE stocking knee on screen left, her nose is just above this left white knee, opposite fist trailing behind her on the right side. Both boots planted, bent knees. Hair flying. A spitting-mad shout.
D: she's coming back up to center, hands flung outwards like claws low, head dipped so her face is completely covered in the shadow from her bangs. Pink eyes nearly closed like slits. Razor-sharp horizontal grin. Both boots planted, legs wide.
All FOUR full standing figures. No objects in hands.
```

</details>

<details>
<summary>clench　·　确认立绘，动作和表情设定，rancor，spleen　〔通用要求 + 下文〕</summary>

```text
Draw four more cels precisely in the style and body model shown in the last two references. Keep her WIDE boxing stance, boots perfectly fixed, hunched shoulders, weight pitched forward. Near-black triangular shadow of bangs over her face, glowing ruby eyes. New in-betweens. Head moves first; coat tails, hair tips, hat bounce in the opposite direction following through. Small, sarcastic fanged grin with tight lips on all cels.
1) She squats even lower with knees bent and spreads her arms LOW with fingers hooked like claws. Her hair and sleeves fly out horizontally and her bangs and cap drape down. Face front and chin tucked.
2) She draws her two tight fists UP to either side of her waist. A little taller than first, leans moderately forward. Still fierce, eye contact.
3) Immensely haughty. Straightens her back and throws her proud chin up high, still glaring at us from under her bangs with a closed fanged grin. Curls fists against chest.
4) She's got both fisted hands just below her chin, elbows in. She is glaring but her eyes are narrowed to slits as she is BLINKING furiously. Hair whipping to LEFT.
All four cels BOTH BOOTS on the floor. Feet widely planted, same position all cels. No props in hands.
```

</details>

<details>
<summary>jeered　·　确认立绘，动作和表情设定，floorbow　〔通用要求 + 下文〕</summary>

```text
4 consecutive key poses of a particularly funny moment of rage towards the live studio audience. Use believable balance, broad gestural performance, crystal-clear emotions. No microphone, no props. Boots on common baseline. All full bodies.
Top left: She's frozen in shocked disbelief, drawn tall, tiny shocked pinprick pupils, pale, one hand on her chest, the other hand cupped around her ear.
Top right: She thrusts her ear forwards with a deep angry frown and cups her hand around it, hunched towards the camera as if to say "Excuse me?!". Free hand pressed against hip. Blush rising, bangs flick upward.
Bottom left: Screaming, eyes open wide in a crazy anime gag face with tiny pupils, fury like in the second expression in the bottom row of model sheet, she steps towards us and points ferociously out of frame at the viewer. Fan of hair lifting. Tooth-lined screaming open mouth.
Bottom right: Leaning way over toward screen LEFT, stabbing at someone in the front row with her index finger pointing down diagonally to the screen left corner, other fist on hip, yelling in a red-faced tantrum with squeezed shut furious eyes. Amazing silhouette, one leg pulled back. Keep every digit inside the quadrant.
No magic effects. Only the character four times.
```

</details>

<details>
<summary>tantrum　·　确认立绘，动作和表情设定，jeered　〔通用要求 + 下文〕</summary>

```text
An out-of-her-mind burlesque act. Exactly four FULL BODY ANIMATION CELS showing successive key exaggerations as this ringmistress argues with the crowd. Cute evil cartoon timing and very powerful line of action. Use the same general look of reference 3.
1 top left: Turned three quarters AWAY, showing her back leading shoulder and flowing gorgeous tails and hair, whipping her head around to glower toward someone to upper left with a furious red disgusted expression. Her left index finger is pointing up at the stands. She is on both feet.
2 top right: Sideways facing left, rising up on the tiptoe of her black-stocking leg. Hand in front pointing angrily at the culprit on left, hand in back shaking a fist. Mouth wide open, completely unhinged. The knee of white leg raised high, famous stamping pose, all toes seen.
3 bottom left: Stamping down hard with white boot, front view, aggressive contorted stance, spitting angry teeth, both fists lifted and shaking. A lifting crown of hair and tails. Deeply bent knees.
4 bottom right: Wailing and having a tantrum, both hands clutching the sides of her head. Wide stance, puffed-out chest, chin in the air, eyes screwed shut and mouth open screaming.
No effects whatsoever. Every foot, hand, hat and finger in frame.
```

</details>

<details>
<summary>manners　·　确认立绘，动作和表情设定，jeered　〔通用要求 + 下文〕</summary>

```text
A short four drawing comeback animation of a raging diva putting her smile back on. Precise, rhythmic deadpan physical comedy. Clear FULL BODY cels. Front facing, identical camera. Both boots planted. No special effects, no microphone, no paper. Same size, proportions and style throughout.
Upper left: fuming girl takes an enormous breath, cheeks puffed out, furious scowl, eyes glowering daggers. Slaps her gloved palms to her cheeks. Wide stance.
Upper right: She squishes her own face with the palms of both hands, forcibly lifting her cheeks upward and stretching her lips into a very fake, extremely wide smile. Hands on cheeks with fingers splayed upwards. Dead flat exhausted eyes, empty stare.
Lower left: Like a grotesque doll she continues to push up the corners of her lips with her two index fingers, showing a painful huge toothy grin, both eyes tightly screwed shut, eyebrows twitching. Her two ankles suddenly clicked together, standing stiffly to attention.
Lower right: Hands removed and now resting politely clasped at her waist, impeccable etiquette like a concierge. The smile is all of a sudden MARVELOUS, fake-sweet CLOSE EYED beaming smile, sweet like candy. Legs together. Toes touching.
Preserve the appeal of her lively anime eyes. Do not add decorative marks.
```

</details>

<details>
<summary>orders　·　确认立绘，动作和表情设定，floorbow　〔通用要求 + 下文〕</summary>

```text
Four fresh full standing cels for this circus ringleader's joyfully impertinent command to begin the next act. She conducts stagehands with one bare INDEX FINGER. Hold the silver old-time ribbed microphone IN HER GLOVED HAND ON SCREEN RIGHT. FLOWING BELL SLEEVES, wide energetic grin. Same fixed 3/4 front view towards the LEFT of the picture. Crystal clear line of action.
1. Top left: very elegant, crossing her legs and swinging her hips, eyes closed, smug deadly half smile, her hand on the LEFT of picture lazily curled up at waist height.
2. Top right: same girl, chin raised, confident sly smirk speaking into the mic, index finger of hand on picture left posed beside her cheek pointing to the CEILING, arm bent.
3. Bottom left: high on tiptoes like a conductor, back arched slightly backwards and legs apart, her hand on picture left swirls overhead wrapping over her head with a very loose arching wrist and finger. Mic still at lips. Laughing with one eye peeking open.
4. Bottom right: explosive transition to feet firmly spread and knees bent, hips twisted. Arm completely OUTSTRETCHED towards screen left and finger pointing emphatically almost horizontally to the LEFT, simultaneously yelling into the mic at right. Coat-tails flying out to screen right, sharp fuchsia eyes wide with glee. Absolutely clear finger point.
No floating props, cables, trails or stars whatsoever.
```

</details>

<details>
<summary>cueball　·　确认立绘，动作和表情设定，orders　〔通用要求 + 下文〕</summary>

```text
Sheet 3 shows the exact character and rendering continuity. Four consecutive drawings of a SHOWY FLOURISH during a big stage cue, very dynamic theatrical conduction. Vintage silver ball-grille microphone with a short black handle and no cable always firmly in her screen-RIGHT hand near her mouth, her FREE hand always on screen LEFT. The action faces toward screen LEFT. 1. Both legs stretched apart slightly bent, leans LOW dramatically to our LEFT with the index aimed straight left through the air, grinning, close match to bottom-right of 3 but now she looks toward her pointing hand. 2. Lifts torso, her free arm swishes rapidly DOWN and across her body with pointing finger circling downwards, her hair swirls. 3. She springs back on screen-right boot, lifting diamond stocking knee like goosestep, conducting finger up above her head. Big sharp devilish triangular smile, one eye shut. Coat flips up. 4. She stamps her diamond boot down and leans viciously right as an opera conductor would, her screen LEFT arm and finger stab up-left to a diagonal. Chin up, eyes closed, big delighted grin. Four very different clean drawings, beautiful face. No props except her cordless mic.
```

</details>

<details>
<summary>bangbang　·　确认立绘，动作和表情设定，orders　〔通用要求 + 下文〕</summary>

```text
Continuity acting AFTER the 3rd sheet. Four drawings of a reveal: playing brave with stage pyrotechnics but the noise scares her silly, she blocks her ears. Same beautiful clean face, expressive mouth and good hand anatomy. She has cunningly dropped the mic, so BOTH hands are FREE. Four distinct silhouettes:
1. The smug, wide stance, head tilted, eyes half lidded. She holds both index fingers UP, almost pointing to her ears near her cheeks, other fingers curled inward.
2. Both index fingers plugging ears. Dips into an exaggerated PIGEON-TOED cringe, hunched shoulders pulled up to the head, elbows splayed, eyes tightly shut, teeth bared in the silliest grimace of mortal terror. Both boots down.
3. Startled off the ground: same hunched pose both BOTH index fingers still tightly plugging her ears, ANIME BUG EYES wide open huge tiny dots like shock expression in 2, wide vertical mouth squeaking, both boots tucked under her butt as she jumps straight up, hair and coattails flung skyward.
4. Recovers standing straight up, both fingers still in ears but looking off to screen-left with ONE eye open, one sly peeking eye and a nervous smile. No text or ornaments, no new props. Fingers never make a V sign. Full silhouette separate.
```

</details>

<details>
<summary>lapin　·　确认立绘，动作和表情设定，orders　〔通用要求 + 下文〕</summary>

```text
Use source 3 for continuity of the drawings. Four consecutive key poses of a maliciously cute MAGICIAN TRICK, playing at being a rabbit to charm us. No mic. Free bare gloved hands. 1. She creeps up, both index fingers behind her neck curling around the tips of her jester hat. Knees together, leaning onto the patterned stocking leg, sly confidential smile. 2. Holding the two floppy points of her jester hat by their two white pompons high over her head like a pair of long upright bunny ears. A beaming, fake-angelic smile. 3. With both points STILL held up, elbows above head hugging the hat into bunny ears, a tippy-toe broadside BUNNY HOP off the floor, her boots kicked back together, laughing with wink and one sharp fang, coat tails flying. 4. Lets go and leans right into our faces, low, knees bent, both hands curled up limply in front of her like the paws of a bunny, cute evil cat smile, challenging eye contact. No actual rabbit, no actual bunny ears. Keep the EXACT same harlequin JESTER HAT and costume. Each complete pose in one separate quadrant with empty space between.
```

</details>

<details>
<summary>ringmaster　·　确认立绘，动作和表情设定，orders　〔通用要求 + 下文〕</summary>

```text
Keep exact build, clean color palette and fine lines, as in 3. Now the ringmistress switches personality in a second from cute to an angry commanding fanged circus diva. Her prop is a SHORT, SLENDER, straight burgundy magician's baton with ivory tips, about the length of her entire forearm. The flowing ribbon will be animated separately, so nothing else should be attached. It stays in ONE HAND on SCREEN LEFT; her free hand is on SCREEN RIGHT. NO MIC. Four consecutive highly dynamic and clearly different poses:
1. Upright legs together, chin down, bangs cast a shadow over her narrowed staring eyes, smile curls ominously. Arms crossed at chest, one hand deliberately displaying the baton pointed diagonally up left.
2. Sideways twist toward screen RIGHT, one arm winds way back over her shoulder with the baton lifted to upper left, other hand opens to invite trouble, wide stance lean, jaw opened with a cocky grin.
3. Stands tall leaning back in a broad X with that arm fully extended HIGH over her head, the baton tip aimed upward; her mouth open shouting an order. Hair and coattails ripple to the right. Other hand planted firmly on her hip.
4. Very dynamic lunging forward at the camera, wide stance crouched, the hand on the left presents the baton thrust low to our LEFT in foreshortened perspective like conducting an orchestra. Her face leans forward with fierce wide eyes, her mouth open in an impish sharp-toothed sneer. Other arm flung behind her counterbalancing. Four perfect full body action cels, clean transparent empty space between. No magic, no actual ribbon, flames, particles, action lines, swooshes, or SFX drawn on these four.
```

</details>

<details>
<summary>topdog　·　确认立绘，动作和表情设定，ringmaster　〔通用要求 + 下文〕</summary>

```text
Continue exact action 3, same short slender straight burgundy wand with a tiny white tip in the hand at SCREEN LEFT. No mic. Phase two of the energetic martinet conducting a grotesque carnival. Four more dramatic full body drawings of THE SAME CHARACTER. Cool, charming face and wild eyes.
1. Leaning heavily into the action to screen left, boots wide apart, one arm extends LOW and sideways to our left, the red baton pointing left and DOWN after a big grand movement, her free hand trailing behind. Her chin down, eyes shut tight from effort, shouting.
2. Twists her body low and to screen RIGHT, sweeping the wand across the front of her knees just below her waist, wand nearly horizontal. Hair & coattails swirling in a beautiful spiral, she looks back over one shoulder with a toothy grin.
3. Spins out of it, balanced on one boot, like a majorette leader of the band, one knee raised high, the arm holding the tiny baton reaching straight up, the other arm extended out, eyes closed in a delighted smile.
4. Teeth-baring, open-mouthed irate screech, stomping feet, one boot raised at the audience like the angry left pose of source 2, arm rigidly pointing the wand dangerously straight at the camera like a very angry conductor. Other hand a fist. REALLY MAD.
Isolated, transparent. No action lines, no ribbons, magic, strings or flames.
```

</details>

<details>
<summary>seven　·　确认立绘，动作和表情设定，orders　〔通用要求 + 下文〕</summary>

```text
Source 3 is style continuity. An outrageously proud stage magician performing a trick with SEVEN METAL PLAYING CARDS. These are a small fan of ornate TEARDROP DAGGER-shaped stylized playing cards from a circus magic act. Glowing ivory faces, black suit diamonds in the middle, tiny raspberry heart-shaped tops. The fan reads as a single elegant hand fan. No mic, no extra props, no real-world cutlery. Four cels.
1. Stands tall legs together, leers condescendingly down at us, both hands behind her lower back hiding everything. Showgirl's cocky head tilt.
2. Flamboyant magic reveal. Both platform boots wide, leans back, holds a grand FAN of playing cards spread high to the left in the gloved hand on our left. Holding her arm outstretched, with mouth wide open in a triumphant show-host grin. Right hand on hip.
3. Screen-left hand presents a wide fan just below her chin like a Japanese folding fan, covering HER LIPS, hiding a smug smile, piercing eye contact over it. Other hand on hip, demure stance. All seven blades resemble ivory playing cards.
4. A cheeky look downward at the audience as she winks, index finger extended straight up to the side of her eye, teasing us to dare blink. She holds the cards at her side in the other hand. Sassy wide stance with hips cocked strongly right. Face in full view.
Empty transparent background, no effects, action streaks or lines, don't draw any free-floating symbols. 4 separate, life and feeling in every line.
```

</details>

<details>
<summary>fanning　·　确认立绘，动作和表情设定，seven　〔通用要求 + 下文〕</summary>

```text
Third sheet shows the exact style and prop, ivory harlequin diamond playing cards with a tiny pink knob. She is NOW AT THE HIGH POINT OF A MAGICAL CARD FLICK ROUTINE. Only a few cards held together in the hand always on screen RIGHT remain. Her OTHER hand (screen LEFT, black fingerless glove) is EMPTY in every frame because flying cards will be animated separately. NO MIC. Four consecutive frames demonstrating a very snappy stylish flourish with the open hand.
1 crouching down, torque her shoulders right, free hand cocked near her right collarbone almost touching the small fan of cards, mischievous wink.
2. SHOOTS her very foreshortened large OPEN HAND TOWARD CAMERA, delighted open smile, fingers spread, swoops forward eyes staring at viewers. Beautiful manga perspective.
3. The arm on screen left has swept way leftward and DOWN, extended straight to our left and down, the gloved hand gracefully elongated and relaxed, fingers very breezy. Lean left into it, squint, fanged grin; screen-right hand holding small playing card fan resting on her other hip, one knee dips forward sharply.
4. Recovers out of the dip with smooth dancer's turn to our right and an over-the-shoulder challenging look back at us. 3/4 view from behind. Card fan tucked high near the cheek. The other arm winds back across torso, two pointed fingers, ready to do it again. Windblown coattails, hair flips, boots spread out wide. Same short shorts and tails, keep secure costuming and make sure everything is covered. No separate effects or symbols.
```

</details>

<details>
<summary>dealt　·　确认立绘，动作和表情设定，fanning　〔通用要求 + 下文〕</summary>

```text
Continue the emotional ENERGY, charm, body proportions and crisp aesthetic of drawing 3. Same magician, girl who's done showing off her playing cards and waving her EMPTY HANDS. METAL CARDS ARE ALL GONE, no microphone, hands completely empty. Arms manipulating invisible cards like a cabaret magician. Screen-left stocking white with black diamonds. Four explosive and precise dancing cels:
1. mid-spin low to the floor, torso facing forward, one hand cutting across her belly and stretching right, the other swinging high towards screen left. Short hair whipping around, mouth open smug, eyes closed, coattails lifted.
2. Lunges to LEFT in a great big low fencing lunge, BOTH her arms shooting out straight to the left, low, eyes intensely focused over both open palms, spreading her fingers, sharp-toothed grin. Stunning long and low silhouette.
3. High dramatic wind-up for a powerful showy finale: Rears skyward, one knee lifted to chest, one boot on ground, both arms lifting high above head as if about to bring a huge imaginary hammer down. Eyes bright pink open, shouting.
4. Payoff. Both boots wide planted. Thrusts BOTH her big open hands forward almost touching the lens. Very exaggerated manga foreshortened perspective towards the viewer. Face leans closer and visible BETWEEN the two hands, close eye contact, furious gleeful fanged smile, big eyes, hair flying, wrist ruffles billow, her face is big not obscured. Astonishing dynamic effect like the camera itself will be grabbed. Carefully drawn hands. Four full bodies on transparent background, each silhouette entirely separate and contained INSIDE the quadrants; no sound effects or lines.
```

</details>

<details>
<summary>loft　·　确认立绘，动作和表情设定，orders　〔通用要求 + 下文〕</summary>

```text
Use drawing 3 for continuity. A TRAPEZE ACT! Dynamic acrobatic body language. The trapeze bar and ropes will be drawn later, so NO actual trapeze, ropes or other props. EMPTY HANDS. Four poses antenna.
1. She is planted with feet apart and her arm on screen LEFT reaching almost straight UP expectantly at an invisible handle, hand OPEN high above her head. Free hand on screen RIGHT opens out to side, serious eyes glancing upward, mouth slightly open.
2. Crouching for takeoff, reaches both hands UP into the air, fingers closed into two fists above her head gripping invisible horizontal trapeze bar, look up and flash a full fanged smile. Elbows up. Both boots still on ground.
3. Hanging by both hands above her head, gripping an invisible horizontal bar, closed fists at the same level and slightly more than shoulder width apart. She swings her legs together to our right, knees bent, heels kicked back. Laughing out loud. Flying to left.
4. One hand only, the one on screen LEFT, holds tight above her head with a closed fist, other arm reaches out to grab a prize BELOW her, fingers open wide. Bends forward energetically in the air with knees bent, wind pulls boots to screen right. Eyes wide open right into camera, evil happy grin. 4 beautiful separate FULL drawings, preserve stocking asymmetry and boots, graceful anatomy, magic of stage performance. No hats flying off. Absolutely no rope, no bar, no motion lines.
```

</details>

<details>
<summary>swallow　·　确认立绘，动作和表情设定，loft　〔通用要求 + 下文〕</summary>

```text
Third sheet for continuity. She is in midair swinging across the stage by a single gloved fist ABOVE her head on the screen LEFT gripping an invisible trapeze handle. Keep this clenched screen-left fist clearly high in every frame. There is NO physical bar or ropes to draw, they will be animated later. Her other open hand always on screen RIGHT is reaching down for something underneath her. She looks at it, focused. Four consecutive ANIMATION SMEAR AND CONTACT POSES, extreme variations in the arc. Not just a re-pose:
1. Graceful leap through air, both legs pointed straight and out to our LEFT past the hips like she's really swinging to the right. Her high screen-left fist grips, her other hand reaches down. Coattails trail to our left.
2. At the bottom of the swing she swoops LOW bending over, legs folded back, almost horizontal, her shoulder muscles fully stretched. Head down at viewer with menacing smile, the open gloved screen-RIGHT hand reaches straight DOWN below her boot level, fingers splayed to snatch an invisible prize up from the floor.
3. In the upswing she is curled right up in a ball, both knees tucked under her, high fist on left still gripping, free hand on screen RIGHT is now turned palm-up holding an INVISIBLE little prize, her jaw drops in astonishment.
4. Kicks her legs out straight to our RIGHT in the opposite direction, one boot foreshortens towards the viewer, still hanging by fist on left WAY up, the free hand on right is turned palm-up showing off a prize that is invisible. Cackling with eyes closed. Keep the graphic costume and the beautiful adult anime proportions. No bars or ropes, no props, no text.
```

</details>

<details>
<summary>somersault　·　确认立绘，动作和表情设定，swallow　〔通用要求 + 下文〕</summary>

```text
Third sheet for STYLE continuity. Four consecutive professional anime KEY drawings of the UNTETHERED landing part of a trapeze act. NO PROPS, empty hands. Retain EXACT identity and wardrobe, stocking pattern.
1. Still in air, both arms thrown overhead having JUST LET GO of an invisible bar, triumphant smirk, one leg straight and one bent, graceful descending leap.
2. Shock of landing, one knee bent deeply forward, the opposite foot sliding away to her side, her hand on the floor supporting her and the other hand flung upwards. Her head dips super low. Squints.
3. Almost topples over in one direction. Waving both arms to catch her balance like mad, leaning LEFT at high tilt, one boot planted, the other lifted precariously behind her. Huge anime shocked wide eyes like character sheet 2, mouth an open wobbly squeak, sweat.
4. Overbalances the other way, caught on one toe, both knees crooked and knocking into one another, both arms flung out horizontally like wings trying desperately to stay balanced. Shock turning into spiral symbol dizzy eyes and terrified grimace. Her head tilted way to the RIGHT.
Absolutely NO action lines or graphics. Four full body silhouettes. Beautiful five digit hands.
```

</details>

<details>
<summary>hijack　·　确认立绘，动作和表情设定，ringmaster　〔通用要求 + 下文〕</summary>

```text
Reference three for continuity. Acting shot of the angry hostess LOSING IT because the human-sized monitors are making fun of her. Four precise drawings of her response. ABSOLUTELY NO PROPS, no microphone or screen. Hands empty.
1. Proud fake-smile beginning to freeze, feet hip width, hands clasped at the front in professional politeness. Eyes dart to screen LEFT in horror. Tearing up a little at the betrayal.
2. Dips her shoulders, feet stagger, hunched, cringes away to the RIGHT with expression of DEEP mortification, both gloved hands clutch the sides of her head, furious blush over both cheeks, embarrassed bug-eyed shock, small teeth gritted.
3. Very stylized take. Full outrageous anime reaction turns into teeth-baring rage, knees deeply bent, pulls closed fists low to her sides so hard her whole torso contracts forward, eyebrows shaped like a V, glaring wildly at the viewer. Red face, pointy fangs like the angry expression of sheet 2. Hair flies.
4. Throws herself upwards and roars at something high above her on screen LEFT. Both arms thrusting diagonally up and left, both empty open hands reaching forward to grab an invisible heavy rectangular object, her whole body and legs leaning into the movement, weight on right leg, determined wild eyes, mouth wide open.
FULL BODY connected, fits entirely in each quadrant with ALL five fingers and whole boots. No other graphics, no comic bubbles.
```

</details>

<details>
<summary>heave　·　确认立绘，动作和表情设定，hijack　〔通用要求 + 下文〕</summary>

```text
This follows the last of reference 3. Draw 4 fierce keyframes of a CIRCUS strongwoman lifting a GIANT IMAGINARY prop, making a fool of herself trying to move the impossible weight. PLEASE DO NOT DRAW THE PROP, any cables, or mic. The prop will be a 3D object animated separately. Her gloved hands are EMPTY in every drawing, close in perfect anatomical fists gripping air or open and supporting the weight. Four full body hand-animated acting studies.
1. She crouches LOW and leans most of her weight backwards to screen RIGHT, pulling with both hands clenched close together out to her LEFT as if hauling a very heavy invisible box along. Gritted teeth. Eyes shut.
2. She squats low with both boots wide apart, boots trying not to slide. Both hands palm UP far apart lifting the same invisible weight to about FOREHEAD height, elbows bent, head ducks in between arms. Red face, insanely strained.
3. She finally thrusts both arms way up. HUGE lift: both hands palms open to the SKY far above her head, well apart at the SAME HEIGHT like pressing a flat ceiling above with both hands, both gloves seen from side. Legs apart and arms tall giving the pose a broad X. Roaring like a diva, hair and coattails lift.
4. Staggers to our LEFT with the enormous imaginary load held above her. Both hands still aligned above head but at an angle of about 20 degrees, back arched, knees bent, one foot off-balance; huge shocked eyes with dots and rectangular mouth. Full boots, no missing body parts or motion marks, strong silhouettes.
```

</details>

<details>
<summary>scrap　·　确认立绘，动作和表情设定，hijack，heave　〔通用要求 + 下文〕</summary>

```text
Continuity drawings provided in references 3 and 4. She has lifted up an incredibly heavy imaginary object and now slams it into the stage. She does NOT care about the consequences. Do not draw the heavy object itself or any props. Four held poses of an all-out furious overarm throw. Hands completely EMPTY.
1. Both arms high above head in an arc leaning sharply back to our RIGHT, knees bent, weight on right foot, palms up gripping an imaginary giant tray, one knee high. Eyes squeezed shut, teeth clenched and face blushing from strain.
2. THROW! Lunging so hard toward the LEFT that both feet come off the ground a little, both arms and both empty open palms going as far as they can reach toward our LOWER LEFT, jaw open wide in ferocious frontal scream, frightening intense eyes, hair flung backward. Very extreme action, wildly sharp foreshortening.
3. Her follow-through after throwing: twisted, stumbling down to one knee, both hands firmly on ground out to screen LEFT to stop her from falling face-first, head low, eyes shut, mouth gritting teeth, one boot kicks up behind.
4. Delightful character study. Back up on her feet but winded, stands with knees bent and almost knocking into each other, shoulders hunched, leans forward, both hands on her own knees, one eye squeezed shut, panting with her tongue out like an exhausted puppy, angry. Bangs in disarray. No saliva. Four full drawings clean and isolated with comfortable transparent space all around.
```

</details>

<details>
<summary>clicker　·　确认立绘，动作和表情设定，hijack　〔通用要求 + 下文〕</summary>

```text
Reference three for exact same adult girl, proportions, colors and quality. A new ridiculous gag in a LIVE TV studio: she holds a CHUNKY rectangular black television REMOTE CONTROL about as big as her forearm, several tiny white buttons and one big round RED BUTTON on top, in her hand on screen LEFT. NO MIC. Important that the remote is very visible. Four keyframes. Expressive anime hands with 5 digits.
1. Prop in her left hand, standing with feet together, crosses one leg, looking down at the remote with irritation, pointing a right index up ready to press.
2. Slams a gloved palm down on the red button as she bends forward almost over it. Hair pops up. Her face a triumphant smile. Boots wide, elbows up.
3. DOUBLE TAKE. Looks RIGHT AT US over the remote, suddenly realizing her mistake. Huge round eyes with tiny pink DOT irises, mouth like a tiny hole, raised shoulders. Both hands holding the large remote against her chest. Body stiffens and tilts to the left like rigor mortis.
4. Full-on manic panic, sweating, hair wild, screams a shocked rectangle with fangs as she desparately mashes the buttons with many fingers, holding remote in one hand, her knees bent so they knock against each other. No extra hands, no sweat floating separately, no text, no symbols. Exact animation continuity, four clean body silhouettes.
```

</details>

<details>
<summary>fluster　·　确认立绘，动作和表情设定，clicker　〔通用要求 + 下文〕</summary>

```text
FOUR sequential poses of a frantic GLAMOROUS CLOWN trying to dodge the falling props by tiptoeing then sprinting screen LEFT. Still the same grown woman, comedy through body language. Empty hands throughout. Top left: mischievous OOPS, guilty sideways glance up left, head tucked, feet close, hunching shoulders, hiding both hands behind back. Top right: a really extravagant high knee tip-toe to screen left, glancing up in terror, both hands delicately folded in front of her chest, all weight on the very TIP of her other boot. Bottom left: running in a long stride to screen left in the manner of a vintage cartoon, leaning way forward, head turned three quarter view towards camera, one arm pumps ahead and the other behind, terrified huge eyes and wide yelling mouth. Bottom right: the impossible SKID screech to a halt. Arched way backward in a long slant both feet forward to the left, legs straight, bracing on her heels, eyes squeezed, both open hands stretching way out toward screen left. Puffy cheeks. Poses suitable for full body animation. No other elements or props.
```

</details>

<details>
<summary>mishap　·　确认立绘，动作和表情设定，fluster　〔通用要求 + 下文〕</summary>

```text
Four ultra-funny anime freeze frames of different RIDICULOUS FAILED stage tricks. Same character as reference 3. Top left: a little decorative silver magician's throwing card with red diamond is pinned through the floppy TIP OF HER HAT. (No injury.) She is standing ramrod straight, pigeon-toed, quiet horror on her face, huge white deadpan cartoon eyes with pin dot pupils staring up at the card, arms limp, fingers splayed. Top right: an absurd oversized single translucent blue ICE CUBE frost rimmed around her ENTIRE HEAD only, she looks through the bright blue cube towards the viewer, wide anguished open mouth and furious eyebrows. Her gloved hands pressed on sides of ice cube, knees knocking, shivering on her tiptoes. Bottom left: A shiny GIANT upside-down golden trophy cup with two handles completely covers her head like a bucket, entire head hidden, absolutely ridiculous, both arms at her sides sticking out straight as sticks, knees bent, half squat. Let the gold cup be unmistakable, big and upside down, high rectangular base pointing upward. Bottom right: the dejected slow walk back home. No props left. A drooping three-quarter facing screen right with melancholy floppy limp hat and downturned mouth, arms dangling, head bowed looking at the ground, dead inside expression, sad thin line eyes, one foot taking a step and the other one dragging. Stunningly funny and lovely. Full body all four.
```

</details>

<details>
<summary>strangle　·　确认立绘，动作和表情设定，fluster　〔通用要求 + 下文〕</summary>

```text
FOUR consecutive shots of the ringmistress furiously SNATCHING her little microphone, which she hates more than anything. Same character beauty and expression as the third sheet. Empty background, no effects. The microphone prop is still small: a CLASSIC BLACK short shaft with a crimson ribbon and rounded vintage chrome 50s ribbon microphone grille like reference 1, no wire. Top left: fierce sweet strained triumphant business smile, one eye twitching at the camera, left hand holding microphone up to her lips, right hand on waist, ankles crossed. Top right: snaps with rage, looking DOWN at the microphone in one hand in front of her, dryly eyeing it with a pigeon-eyed twitch, at arm’s length. Hunched like an angry cat. Bottom left: she HOWLS into it, pushes her face towards it in mad scream, huge open yelling mouth showing fangs, both hands pressing around the handle, hair flying, feet apart. Bottom right: exhausted by the scream, disgusted snarl, shoulders up, both hands gripping little microphone down by the left of her skirt, wide legged, the small silver grille POINTING DOWN and LEFT where it will grow in another animation. Visible eyes, don't cover her facial features. A mood swing from graceful diva to broken enraged clown.
```

</details>

<details>
<summary>hoist　·　确认立绘，动作和表情设定，strangle　〔通用要求 + 下文〕</summary>

```text
Character action animation of her LIFTING an impossibly heavy prop from screen LEFT. The big prop itself is INVISIBLE in this layer of the animation sheet. In EACH drawing she just has BOTH HANDS CLOSE TOGETHER GRIPPING THE SAME EXTREMELY SHORT BLACK HANDLE (like a baton only two hand-widths long. No microphone, shaft, blade, stick, baton outside hands, ribbon or anything attached to handle. Only draw the two fists closed around each other). Her body weight and distribution of force are crucial, full body dynamic line of action, struggling with real weight. Top left: squat really low, facing and bending over toward screen left, her fists together over the ground to the left of her left foot, one eye squeezed shut, teeth clenched, feet spread. Top right: the tug, open shout, she is leaning WAY back to the right, her fists still together low beside the left knee at screen left full arm stretch, one boot sliding to the left. Bottom left: amazing energetic HEAVE upward, twisted to face screen left, both fists together swung straight out to screen left at chest height, ferocious, cheeks ballooned with air, wide straddle, pushing up on both toes, hair and tails flying out. Bottom right: she has jumped, midair, entire body forming backwards arc, triumphant and yelling, both knees bent behind her, BOTH FISTS GRIPPED TOGETHER ABOVE HER HEAD high over her hat. Those touching fists and their readable locations are essential! Only draw the female character in 4 expressive full length poses. No prop outside her grip.
```

</details>

<details>
<summary>strikeout　·　确认立绘，动作和表情设定，hoist　〔通用要求 + 下文〕</summary>

```text
FOUR animation poses following immediately after the bottom-right jump pose from reference 3. Same anime artist. She is smashing her huge invisible prop down on the floor at screen LEFT in a fit of fury. DO NOT draw the prop, shaft, mic, rope, blade, or anything else in her hands; those are separate layers. Both fists must touch and press tight TOGETHER as in reference 3. Both hands are gripping one short handle, ONLY visible in between the two fists. Every pose faces SCREEN LEFT. Show the whole body with feet and hands clear. Powerful, insane. Upper left: THE APEX! A furious howl, mouth wide two pointy teeth, body stretched to the limit in an upward leap, upwards twist, her costume flying with momentum, both touching fists high and BEHIND head on SCREEN RIGHT. Upper right: the downswing. A dynamic leaping lunge towards LEFT, mouth open eyes gleaming, legs stretched out, both hands gripped close together in the air extended up and LEFT diagonally in front of the face, elbows straight. Hair and skirt tails whipped backward. Lower left: IMPACT. Her back is almost horizontal bent way forward, one knee bending deep, other leg extended way back to right, fists tightly together reach out to screen left at knee level, eyes squeezed shut straining, hair FLYING UPWARD with force. Lower right: a really funny squashed crouch from same impact as bottom left. In an absurdly low squat collapsed knees spread, hair droops in face, eyes looking up through fringe, mouth a mean little pout, arms extending to the LEFT, both fists shut tight together 1 inch above the floor at screen left of boots.
```

</details>

<details>
<summary>buttonhole　·　确认立绘，动作和表情设定，strikeout，strangle　〔通用要求 + 下文〕</summary>

```text
FOUR funny sequential keyframes immediately after breaking her microphone in an insane tantrum. This is a quiet comedy reaction shot. Full body. Top left: no microphone, both fists together as in bottom right pose of third reference. Seated slumped low almost collapsed on her bottom, both boots and knees going out to the sides, two closed fists resting together in front of her near the floor. Disheveled hair, little panting mouth, eyebrows down. Top right: sitting, gazing into space, eyes blank, just catching her breath. In her hand her trademark vintage chrome microphone from ref 1, but now its silver head is dangling from a BROKEN black handle by one coiled spring. She is holding the empty stub, silver end dangling near her knee. Bottom left: Now on her feet, standing with her legs apart and bent slightly inwards for comic effect, looking at her microphone aghast through long lashes, head tilted. The head of the little handheld microphone has been replaced by an innocent single white DAISY with yellow center, upright on a short spring. NO other props. Bottom right: Same daisy on the end of broken microphone handle, she is lurching forward, staring at the viewer OUT OF THE CORNER OF HER EYES, a deeply tired expression of exasperated disappointment, other hand doing a cutting motion under her chin towards the camera operator: please cut this part. Beautiful comic details and face, extremely funny but still pretty.
```

</details>

<details>
<summary>livemask　·　确认立绘和原始动作表，血条与图鉴近景　〔独立〕</summary>

```text
Transparent background, ONE square head-and-shoulders game portrait icon of the adult circus ringmaster in the references. Match the first reference's exact sharp clean anime style, delicate expressive face and costume, crisp precise ink, two-tone flat cel shadows, rose blush and glowing hot raspberry eyes. Her face fills most of the square as in a fighting game avatar HUD, mischievous euphoric laugh, wide eyes looking directly out at me from under her fringe, one clear tiny shark fang, the black diamond under each eye, crossed carmine hair slides on screen LEFT. Dark plum bob with raspberry tips and a WHITE streak on screen RIGHT. Tilt her face just a few degrees, exaggerate the self-satisfied JOY. White ruff and black neck buckle at the bottom. Black and white diamond jester hat with raspberry trim taking up the top edge. The hat's tips can crop, keep her whole face and part of the ruff fully visible. One rotund silver 1950s radio microphone just visible at the lower right of frame. Camera DIRECTLY in front. High face contrast to really read at 70 px in a circular frame. No circular frame in your image, no text, no signature, no border, transparency around silhouette. Do not include any other drawings, effects, hands or graphics.
```

</details>

<details>
<summary>catcalls　·　本场三颗脾气球的面色、轮廓和用色　〔独立〕</summary>

```text
Production art, three clean animation cels and one separate round token on a square 2x2 TRANSPARENT game sprite sheet, one per quadrant, no clipping. The crowd can tell how often a clown has been booed by the little mechanical theatre comedy masks with bells on them. Morbidly entertaining, art deco carnival drawn with Japanese animation appeal, dark thin aubergine ink outline. Use the palette and crisp cel shadows of this game design, simplified to read as small icons. Cel 1,2,3 are the VERY SAME beautifully sculpted ochre and ivory painted COMEDY theatre mask of an anonymous impish laughing clown. JUST THE FACE, front-facing, one full head in each quadrant. A bit shaped like a heart; two small sharp jester bells at the cheekbones. Cream face, wet scarlet painted lips, long wicked eyelashes, little berry-purple diamond below each eye and a red diamond on the forehead. No body, no hair, no neck. IDENTICAL perimeter except stretching vertically on a laugh.
Top left: shut eyes, mouth shut: a faint mocking gold-coloured smile.
Top right: eyes curved and pinched shut with malicious enjoyment, the smile is wider, baring rows of PERFECTLY even white TEETH in a fiendish tight grin.
Bottom left: head thrown slightly back exploding into a belly laugh. Eyes as joyfully arched crescents. Open exaggerated huge laughing burgundy mouth full of teeth and hot pink heart-shaped tongue.
Bottom right: one ROUND raspberry red polished enamel theatre token with an ornate gold frame and a large WARM WHITE DIAMOND suit in the middle. Nothing else.
Only the THREE comedy masks and one token. Center the different items within each quadrant and leave a clear transparent cross down the center. No text, no numbers, no FX, no background, no panels, no dividing lines.
```

</details>

<details>
<summary>cherries　·　丑小狸配色　〔独立〕</summary>

```text
Use case: fantasy-game asset art for an original anime circus diva. Three toy jester firecracker juggling balls and the after-effect, ALL CRISP GAME SPRITES in 4 isolated flat color assets on transparent background. Cute mean comic slapstick. 2x2 square sprite sheet. Small flat shadows, solid silhouettes, THICK dark plum ink outer contour, graphic cel highlights and shade, pop manga, graphic vaudeville. One centered chunky round SPHERE per quadrant, facing the viewer, same size and perspective. Roughly 10 percent breathing room to edges. The first three globes are make-believe animated mischievous little mascots, no arms or feet. TOP LEFT: raspberry red ball with white harlequin diamond on forehead, cute huge evil smile showing white pointy teeth, squeezed shut happy eyes. TOP RIGHT: BLACK colored ball with hot pink harlequin diamond on forehead, has a huge cream jagged FANGED GRIN, slanting hot pink eyes. BOTTOM LEFT: bright warm IVORY yellow ball with dark red harlequin diamond on forehead, comically stupid bucktooth expression with two tiny black eyes. All THREE of the previous spheres wear the same little round gold tassel cap on top and short bouncing black tail with single comic spark star at its end. BOTTOM RIGHT only a giant explosive impact cartoon cloud, white lemony PIERCING jagged burst with dark purple scalloped smoke puffs with pink-orange inner rim eating around it, lots of power, no face, no object. High clarity at 32px icon size. No text, no other items at all, no border or drop shadows. Color and line style related to the character in reference, do NOT draw the human.
```

</details>

<details>
<summary>stooge　·　确认立绘与兔耳动作（仅配色）　〔独立〕</summary>

```text
Original character design, polished 2D ANIME GAME ANIMATION SPRITE SHEET of FOUR separate small magic show props. Transparent square canvas 2x2 grid QUADRANTS. The same IMPISH STUFFED TOY RABBIT playing the role of the magician's evil little assistant in a world of harlequins, pop art horror cabaret and stage comedy. Use the woman's VISUAL STYLE and her COLOR SCHEME only, no humans in the image. White doll with two long pink-lined ears, tiny black and white diamond harlequin ruff, raspberry band around neck, two HUGE black domed button eyes with white crossed stitching, a tiny poker face with an absurdly wide stitched mouth. Crisp ink plum varying-width outlines, confident FLAT big anime shadow shapes, controlled bold graphic shapes for legibility at 90px. No extra effects, NO lettering, no text, no borders, no shadows on ground, absolutely nothing outside the four isolated props. All props about same scale filling their respective quadrant, centered, with transparent margins separating them.
TOP LEFT: ONLY a big heavy theatrical magician's silk black top hat, right side UP, front view with WIDE brim, raspberry red band with one big ivory diamond and gold edging, black and white diamond checkered near the very top. Straight rectangular cylinder body, slightly flared. Elegant and chunky. Can hide a single bunny. No rabbit, no ears.
TOP RIGHT: Entire small cute voodoo bunny plushie sitting up innocently, two ears aloft, teeny arms, face front. No hat.
BOTTOM LEFT: Exactly same bunny sitting, front facing but laughing its crazy little head off with enormously wide open inky black laugh, two little rodent teeth, ears flopped out, both mitten hands up, kicking little feet.
BOTTOM RIGHT: Same bunny HEAD ONLY extreme close up front facing with diabolical jagged toothy grin, gleaming black button eyes crossed out with pink thread, ears stick out to the sides. It holds a small vintage silver microphone with a raspberry bow against one cheek like it's stolen it. Excited! No hat inside the bunny shots. These four elements each fit in their own separate square with no touching, no words or FX.
```

</details>

<details>
<summary>snatch　·　确认立绘、表情与秋千动作　〔独立〕</summary>

```text
Use case identity preserve. A SINGLE extraordinary ANIME KEY DRAWING for a radical POV fisheye shot of our glamorous adult circus ringmistress. Illustrate this EXACT individual from the references from very close, flying on a trapeze directly toward the camera and trying to snatch OUR LENS, a wild fourth-wall break. ONE drawing on a wide transparent background. She hangs by a fist held high ABOVE her on the screen left gripping an invisible device. Her other hand (on screen RIGHT) comes STRAIGHT AT US, perspective enormously enlarged. Anatomically PERFECT beautifully articulated FIVE-fingered black fingerless glove, sharp berry nail polish, distinct thumb on the viewer's LEFT of that palm. In a radical claw shape, fingers curling into the frame from ABOVE and BELOW and RIGHT, around an imaginary small round toy, as if she's going to pluck our very eyeball off the screen. No object, EMPTY palm. Her big face is close on the LEFT half of picture at a strong diagonal, wide toothy unhinged naughty smile, with pointed canine, tongue, deep bright fuchsia pink eyes fixed ferociously right at us, playful raised brow. Beautiful fine inking and rich but restrained cel shadows, dark plum, bright ivory and raspberry. Dynamic wide angle lens distortion, foreground gloved hand fills the RIGHT half. Hair flying behind her. Keep waist or shorts tiny in perspective, no need to show legs, focus on perfect face and hand gesture. Her lifted arm and bell sleeve can crop off the upper left edge because this is a very tight shot. Transparent space around the figure, no pattern, absolutely no text, no motion lines, no props, no ropes, no extra fingers. Exact black diamond face paint, pink crossed hair clips, harlequin hat, ruffled neckline, split black hair with white fringe on viewer's right like source 1, wavy bob tinted magenta ends. Preserve the EXACT striking 2D anime cel aesthetic and character of reference 1 and 2 and dynamic snatching action of 3.
```

</details>

<details>
<summary>producer　·　礼帽里抢过话筒的兔子　〔独立〕</summary>

```text
Use case: identity-preserve. Clean high-end 2D anime game production cel sprite keys of the VERY SAME plush bunny from the provided sheet. Make an animation asset. This evil little TV producer is secretly the puppeteer backstage. Square transparent sprite sheet in 2 by 2 grid of 4 closely registered WAIST-UP views of the SAME adorable white cloth rabbit, black button eyes with large shocking pink X stitches, vertical black seam, floppy long hot-pink lined ears, ivory black pointed collar and hot red bow, tiny pink paw pads, same exact overbuilt head proportions as the reference. Thin clean dark plum linework, big graphic flat shadow shapes, cool cream and magenta. NEW: put huge BLACK over-ear DIRECTOR HEADPHONES with one warm brass ring and a small curved headset mic touching side of its face, in all four panels. No hand-held microphone. NO HAT, no desk, no bodies below chest. Each cel is a waist up front view, arms/paws hanging forward down close together in front of itself as if above an unseen mixing board. Consistent size and placement of eyes across all panels, head fills most of each quadrant. Upper left: leaning forward focused with its stitched demure smile, one paw resting on headphones and other paw pointing down. Upper right: joyous laughing insanely, wide open black mouth, fangs, pumping both arms in the air with delight, long ears bounce. Bottom left: calm, deadpan mouth, both paws mischievously pressing DOWN, watching closely, head tilts to left a little. Bottom right: startled terribly, ears flying back and a beaded sweat drop, paws up near mouth, black X eyes plates tilted, tiny puckered O of shock, headphones slightly askew like caught in the act. Four separate clean drawings of equal size, whole ears and arms visible, no overlap or cropping at edges. Empty transparent space between drawings. No lettering, text, effects, extra frames or other objects.
```

</details>

<details>
<summary>autograph　·　确认立绘右手、指甲和袖口</summary>

```text
Use case: game animation, identity preserve, transparent background. One premium horizontal anime insert cel on a fully transparent background for a very quick hand-drawn comedy gag. The reference is only to match our adult circus host's approved hand, skin color, nail paint, black fingerless glove, cel shading, frilly white bell sleeve and BLACK band, dark contour. Only a SINGLE detached prop + hand + forearm component, seen enlarged as she signs an autograph. Do not draw the rest of her. No face.

Extreme close-up: a normal-sized anatomically beautiful RIGHT hand, five digits only, relaxed confident fountain pen WRITING grip in three-quarter profile, adult fingers with fuchsia painted pointed nails and suntan-pink cel shadows peeking out of the tightly fitting black fingerless leather glove. She is holding a thick opulent THEATRICAL HOT PINK PAINT MARKER with a black-and-white harlequin diamond band and gold edging. This is a large fat autograph marker, with a flared metallic gold ferrule and conspicuous exposed golden-yellow felt tip ready to draw. Important: the tip of the marker is the single most LEFTWARD and LOWEST part of this entire illustration at roughly 6% x, 84% y, completely visible, pointing down-left, no contact patch. Marker slopes UP AND RIGHT across the fingers with its blunt capped back end visible at x 53% y 9%. Her hand is on the image right of the marker tip. The forearm is thrust into shot from the mid RIGHT edge, runs off the right canvas edge only, hidden in a white folded flared wrist cuff with scalloped ends, rose undershading and dark wrist band, the BLACK band is at the wrist. Keep generous empty transparent margin above, below and to left. Medium thick precise wine-black ink outlines, graphic anime highlights, cool white ruffles, bold flat shadow shapes, limited value transitions. No anatomy errors or extra hand. Production-quality cel, large clear stylized design, a sharply drawn prop that matches the illustrated character. No other objects, no writing, no star, no symbols except the harlequin pattern on pen, no paper, no tabletop, NO paint line, no ink flowing, no autograph drawn, no frame or panel, no blur, no background shadows or lighting effects. Compose in wide landscape.
```

</details>
