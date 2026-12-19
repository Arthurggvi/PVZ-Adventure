# 乔死亡重构：隔离预览源码

本目录提供真实炉膛关卡中的独立 `preview.tscn` 演出入口，包含身体骨架、刚性机械臂、腿甲与鞋、同源机械碎片、世界受光、局部光学层及两条音轨。**当前没有接入生产死亡钩子**，没有在本次入口中处理血量归零、击杀计数、奖杯、通关或正式战斗接续。`continue` 在预览里保留约翰和棋盘；这不等同于已经完成生产流程接线。

当前工程依赖 Godot **4.7.2** 与原 PVZ-Adventure 项目。**V6 final/continue 已完成录制，独立关键帧审片无剩余 blocking 项，两份 AV 报告均 passed=true。** 具体观察、实测数值与边界见 [QA_NOTES.md](QA_NOTES.md)。这是隔离预览的交付状态，生产死亡 hook 和战斗性能未验收。

## 安装范围与运行前提

将本目录的预览源码与资源放在原项目的 `res://tests/adventure/joe_death_reconstruction/`。入口为 `res://tests/adventure/joe_death_reconstruction/preview.tscn`。运行时至少保留 `preview.gd`、`score.gd` 和 `assets/`、`rig/`、`stage/`、`vfx/`、`fragments/`、`audio/` 的必要文件；具体清单与排除建议见 [SOURCE_MANIFEST_notes.md](SOURCE_MANIFEST_notes.md)。

制作目录里的 `project.godot`、`rig_review.tscn` 和 `rig_review.gd` 是独立骨架审查小工程，已排除在源码安装白名单之外。源码 ZIP 的 `install/tests/adventure/joe_death_reconstruction/` 对应原项目同名目录；独立 `source_assets/` 保存原素材，不放入运行目录。包中不包含可以覆盖原工程的 `project.godot`。

预览直接依赖原项目现有接口：

- `tests/adventure/joe_acceptance_stage.gd` 的 `Stage.open/close`、正常选卡与舞台准备流程。
- `MainGameManager`、`ZombieManager`、`ZB000Base`、`CharacterRegistry`、原 Joe/John presentation、炉膛导演和主相机。
- `scripts/character/zombie_boss/joe/phase_two/` 的相机、灯光与 `joe_light.gdshaderinc`；该 shader 继续包含原项目炉膛技能光函数。

必须沿用原项目的隔离启动方式，使 `OS.get_user_data_dir()` 包含 `furnace-review`。`stage/environment.gd` 会检查这一条件，失败时不打开舞台。本适配器不自行修改项目全局 userdata 配置。无人值守录制使用 Godot 的 `--audio-driver Dummy`，最终声音由打包工具直接合入现成 OGG。

## 两档时序

`score.gd` 是动作时钟的唯一入口；`audio/timeline.json` 保存对应音轨事件。时间均从演出第一个有效帧算起，不包含出生等待与 0.70 秒静态准备。

| 事件 | final | continue |
| --- | ---: | ---: |
| 承重、负荷失速 `brace` | 0.30 s | 0.25 s |
| 断路接头拉开 `coupling_open` | 2.05 s | 1.05 s |
| 电弧跨隙重燃 `restrike` | 2.20 s | 1.10 s |
| 肩部脱开 `shoulder_release` | 2.55 s | 1.40 s |
| 脊柱失撑 `spine_release` | 3.40 s | 2.00 s |
| 胸舱主爆 `main_at` | **4.40 s** | **2.65 s** |
| 最大肩罩接地 `bodyresolved` | **5.80 s** | **3.85 s** |
| 余电停机 `poweroff` | 6.20 s | 4.40 s |
| 演出结束 | **8.00 s** | **5.00 s** |

continue 通过分段事件表压缩主爆前动作；主爆后的碎片使用实际秒数。为使落地与声音一致，continue 的六件首触地延迟分别在 final 的基础上提前 0.20 秒，并重新解算初始竖向速度。重力、自转与反弹并未对整段统一加速。`fragments/physics.gd` 的 final `LAND_AT` 保持不变。

## 技术实装

| 模块 | 当前职责 |
| --- | --- |
| `preview.gd` | 绑定真实舞台，创建身体/能量/碎片/光学层，选择音轨，统一推进秒表并导出帧，最后恢复借用状态。 |
| `rig/skeleton.gd` | pose01–04 只提供骨架动作目标；源表面坐标固定在 pose04，解算身体关节与双脚 IK，并输出实际世界锚点。 |
| `rig/skin.gd` | 整段固定使用 canonical pose04，`skin=4`；保留 13 个骨 ID 的四张 RGBA 数据布局，只有 1/2/3/8/9 五类柔性权重有效。 |
| `rig/parts.gd` | pose04 同源的四段机械臂、四段大腿/小腿甲与两只 boots 共十份刚性表面。腿甲沿骨轴处理投影，靴子绕独立踝轴定尺寸旋转。 |
| `rig/underbody.gd` | 胸腹暗部的局部遮挡清理层；主爆分离后及时收掉底板，不参与外表面的姿态换源。 |
| `fragments/player.gd`、`physics.gd` | 从 pose04 同源像素提取六件机械壳体，冻结主爆时的实际骨轴映射，计算飞行、接地、一次反弹与有限滚动。 |
| `stage/` | 借用原关卡、角色、相机及世界照明；管理暂停、光源接收和恢复。`compositor.gd` 只负责本次独立光学层。 |
| vfx/ | 身体实时锚点上的前后景能量几何、有限烟层、世界光源与局部读屏；V6压力面和退光关键帧观察见QA_NOTES。 |
| `audio/` | 已完成的 48 kHz 立体声 OGG、素材来源与许可、事件表、确定性分层生成及测量脚本。 |

图像来自已有原画与既有姿态板的裁取、透明化和语义标点，制作来源见 [assets/POSE_ASSET_NOTES.md](assets/POSE_ASSET_NOTES.md)。当前演出以 **pose04 为整段唯一身体源表面**：身体、机械臂与靴子保持同源04，主爆碎片也来自04；运动由骨架目标和连续变形产生。此前的源皮肤切换已取消。其他姿态及其烘焙数据保留供骨架目标、设计和复现使用，不能据资源库有五套图像便描述为运行时在五种皮肤之间换源。

不同备用姿态存在源素材本身的发色、面部和服饰细节差异；它们不是同一原画的精确三维重投影。固定 pose04 表面避免将这些源图差异带入逐帧表面切换。主皮肤只保留头、胸腹、骨盆、衣摆、脊柱五类有效权重；机械臂腿全部由刚性表面承担。`assets/rig_hinges.json` 记录源04可见踝圈的实际铰接点，原UV坐标架还原源像素后再重基准，保证踝口与鞋轴相接。权重图通过 `Image.load_from_file` 读取，避免整数/权重数据被当作普通显示色彩处理。

六件碎片是胸框弧、肩罩、前臂护环和脊柱外支架的可见部分。它们保持源像素、透明洞与紧裁尺寸，通过正面、暗侧壁、暗背面三层表达厚度；没有补画被遮挡的真实背面。接地依据可见 alpha 的外包络及侧壁偏移，不能用图片矩形中心代替。残件留在地面至结尾，不以中途淡出掩盖接触。

### 世界照明与舞台合同

`await environment.bind(owner, continuing)` 返回 `game`、`joe`、`john`、`furnace`、`origin`、`native_body`、`fx_owner`、`disk`。`origin` 是原身体的世界脚点；`fx_owner` 是 game 直属、世界变换为 identity 的独立身份，使用 `z_as_relative=false`，并从原 `native_body` 读取累计 Canvas Z。当前正式 Joe 的层级为 BossRoot 3600 + lane2 的 140 = 3740；代码读取实际累计值，不写死3740。身体在其下用局部 `z_index=0`、`global_position=origin`，保留原 Joe/John 的前后关系，continue 无需换 lane。

原 Joe presentation 仅隐藏，生产演员与援军的处理暂时暂停；continue 保留 John，final 才隐藏 HUD 并使用近景镜头。两名普通演员被临时安排到原 lane 的 col7/6，为乔的胸腰动作让出可见窗口；租约记录原 `global_position`，结束后归还。植物与普通移动也被冻结。因此这段受控审片不能用于下战斗性能、自然 AI 或实际关卡负载的结论。

continue 保持棋盘机位和缩放，仅有有限短震；final 的主动拉近上限为 24%，主爆后先跟住失撑残体，到 `main_at+0.65` 才开始拉回，并受原地图边界约束。

身体的 `body_scene.gdshader` 和碎片的 `surface.gdshader` 引入原 `joe_light.gdshaderinc`。`configure_body(materials)` 登记实际表面，`publish_lights(sources, strain, color)` 将世界坐标光源交给炉膛，随后 `sample(t, main_at, continuing)` 同步当前环境。当前为 12 份身体材质与 1 份碎片共用材质，按原生接收器上限拆成 8+5 两组。单独更新全局灯而不登记这些 unshaded 表面，不足以使它们受光。

`restore()` 幂等归还灯光租约、材质、相机、HUD 与演员状态并释放独立 FX owner。由于它会恢复原 Joe 的可见性，应在录制最后有效帧之后调用。完整接口见 [stage/README_environment.md](stage/README_environment.md)。

## 音频与许可

两条 OGG 可直接安装播放，不依赖下载缓存。源 WAV 母版、素材缓存与 MP3 试听保留在远程制作备份，本源码包不重复包含它们。下载素材采用已核实的 CC0 来源，项目既有两份派生音效的来源链也已记录；许可范围仅按各素材声明解释，不将整套图像或项目源码重新声明为 CC0。

音轨按负荷失速、接头动作、电弧重燃、结构失撑、一次胸舱主爆、厚壳接地、断电组织。母版测量来自 [audio/audio_metrics.json](audio/audio_metrics.json)：

| 指标（WAV 母版） | final | continue |
| --- | ---: | ---: |
| 时长 / 采样帧 | 8.000 s / 384000 | 5.000 s / 240000 |
| 采样峰值 / true peak | -1.80 dBFS / -1.75 dBTP | -1.80 dBFS / -1.75 dBTP |
| 综合响度 | -18.51 LUFS | -15.88 LUFS |
| RMS / crest | -22.62 dBFS / 20.82 dB | -20.67 dBFS / 18.87 dB |

OGG 属于有损编码，解码峰值不应直接冒充上述 WAV 母版测量。来源、许可证、重建命令与传输校验分别见 [audio/sources.json](audio/sources.json)、[audio/README_audio.md](audio/README_audio.md)、[audio/INSTALL_audio.md](audio/INSTALL_audio.md)、[audio/audio_transfer_manifest.json](audio/audio_transfer_manifest.json)。

## 录制与视频打包

预览读取 `JOE_VARIANT`：值为 `continue` 时使用 5 秒版，其他值使用 8 秒版。`JOE_CAPTURE_FRAMES` 指向已创建、干净的 PNG 帧目录时，导演用 `frame/30` 推进，并输出 `frame_0000.png` 起的 240 或 150 帧。此路径通过原项目隔离启动器运行；本 README 不代替该启动器。30 fps 下 2.65 秒处于两个帧采样点之间，continue 主爆首个可见采样在 2.6667 秒，声音仍在 2.6500 秒。

`tools/package_video.py` 仅需要 Python 标准库及 PATH 中的 FFmpeg/ffprobe。它不调用声卡或播放器，也不启动 Godot。最终帧录制完成后，在本目录执行，例如：

```powershell
python tools/package_video.py --frames "C:\final_frames" --audio "audio\joe_death_final.ogg" --output-dir "C:\final_delivery" --variant final --contacts
python tools/package_video.py --frames "C:\continue_frames" --audio "audio\joe_death_continue.ogg" --output-dir "C:\final_delivery" --variant continue --contacts
```

上述 `C:\...` 为待替换的最终录制/输出目录。工具拒绝缺帧、混入多余同前缀帧、音轨时长不符及未显式允许的同名覆盖。

| 输出 | 参数 |
| --- | --- |
| `*_full.mp4` | H.264、1066×600、yuv420p、CRF 18，AAC 128 kbit/s、48 kHz 立体声，faststart。 |
| `*_mobile.mp4` | H.264、854×480、两遍平均码率编码，AAC **96 kbit/s**、48 kHz 立体声；默认总预算约 0.9 MB/8 s、0.5625 MB/5 s。 |
| `*_ffprobe.json` | 输入与输出探测记录、实际字节数、帧率、帧数、时长、码率预算，以及可选关键帧信息。 |
| `*_contacts/` | 开启 `--contacts` 后最多 9 张 JPEG。每张从左到右为原 PNG / full 编码 / mobile 编码，各栏 534×300；文件名与 `CONTACTS.txt` 使用英文标记。 |

文件大小为预算目标，最终以报告中的实际字节数为准。可用 `--mobile-mb` 指定十进制 MB 预算；`--force` 是主动覆盖同名输出的唯一入口。编码与 ffprobe 检查先在临时目录完成，成功后再发布输出。

final 关键接触时刻为 `0, 2.4, 4.3, 4.5, 4.7, 5.0, 5.2, 5.8, 7.5` 秒；continue 明确乘 `5/8`，得到 `0, 1.5, 2.6875, 2.8125, 2.9375, 3.125, 3.25, 3.625, 4.6875` 秒。每个时刻取最近的实际帧，并把请求时刻、落定时刻、源文件及帧号写入 JSON。JPEG 仅辅助比较，原 PNG 才是像素参考。

## 检查边界

源码包由 [tools/package_source.py](tools/package_source.py) 按 [tools/source_whitelist.json](tools/source_whitelist.json) 生成，清单记录实际文件、SHA-256、源码行数和原工程引用。它校验包内依赖、200 行上限及 ZIP 字节一致性；这些是交付完整性检查，不是最终画面验收。

V6原生日志分别记录240/150有效帧，final相机guard为violations=0；四份编码音轨五事件窗相对源OGG均为0采样偏移，样本削波与4倍采样间过载计数均为0。AV对齐不等于视觉“0毫秒同帧”：continue事件2.6500秒，30 fps首次可见采样2.6667秒。完整数值及尚存的少量源像素瑕疵见 [QA_NOTES.md](QA_NOTES.md)。原始 [D1设计蓝图](docs/DESIGN_BLUEPRINT_D1.txt) 与 [复建说明](docs/REBUILD.md) 随包保存；不把初始设计或旧QA当作当前验收。
