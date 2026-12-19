# 奇境大陆水体：致幻洋流与河流

2026-11-16：用户已明确通过当前水体动效，验收基线为提交 `093e707f`。后续地图工作保留这套水面效果；尚未实装的瀑布单独列入剩余清单，不因水面通过而记为完成。

当前致幻洋流以整片水体的极光体色平流为主：翠绿、青蓝、紫罗兰和玫红的连续介质沿流线迁移，以光谱增益调制原水纹。启用体色时，三深度 Beer–Lambert 混合、同波面焦散、法线受光、Fresnel 天光和 GGX 反射在同一线性光路径中合成，最后只做一次显示压缩；不另叠独立薄膜珠光层。它是二维原画的伪物理光学，不是完整流体求解、真实三维体积光线追踪或原生 HDR 显示输出。

地图固定可见世界高度为 336，一屏纵向包含约 1551.58 个源像素，主体比高度 312 时缩小约 7.14%。底图沿用已修复的 8K SDR 显示映射，飞艇及鼠标导航行为保持原状，运行画面不增加指引文字。

## 物理场与图集

`tools/art/bake_wonderland_shallow_water.py` 预计算有边界的**局部线性浅水波**，不是完整 Navier–Stokes 流体模拟，也不包含深水重力波色散。

此前 EXR 重烘使用从原 AVIF 临时重建的旧 Mobius 分类输入，以保持水岸湿域与上一版完全一致；该文件只用于模拟分类，完成后已清理。游戏底图仍使用已接受的 BT.2390 色彩版本，本次体色改动复用现有状态图集。重建命令为 `python tools/art/bake_wonderland_shallow_water.py --source CLASSIFICATION.png --ffmpeg PATH/ffmpeg.exe`，输入重建和有界作业命令保存在同一任务目录的 `spectral_physics_source.job.json`、`spectral_bake.job.json`。

- 网格 384×360，每格 2 世界单位；世界原点 `(0,168)`，覆盖 768×720，包含海洋及河流。
- 水深由岸距估计为 0.7～6 世界单位，`g=18`，传播速度为 `sqrt(gH)`。面系数使用调和平均，固体面为零通量；桥下在物理域连通，桥面显示仍由原蒙版遮挡。
- 背景缓流沿岸切向投影，以半拉格朗日回溯输运波高和波高变化率；湿邻点归一化防止插值混入陆地零值。开口设吸收层，低频风压和入射源使用 2～5 次谐波。
- 预热 8 个周期，记录第 9 个 18 秒周期的 64 帧。运行时对相邻帧插值，最后一帧与第一帧衔接；烘焙是近周期稳态，不宣称严格首尾相等。
- `masks/water/runtime/water_state_atlas.exr` 为 3104×2912 RGBA half 浮点图集，采用 ZIP 无损压缩，8×8 排列，每帧四边各有 2 像素留边。RG 编码坡度 ±0.45，B 编码波高 ±1.5，A 编码同场聚光强度 0.4～2.2，仍归一化存储为 0～1。关闭 mipmap、透明边缘修复和 HDR→sRGB 转换，技术通道不参与底图调色。
- 新图集沿用原算法和输入重烘，仅将输出从 RGBA8 PNG 改为半浮点 EXR，保留尺寸、周期、量程和边界，减少光学亮脊的块状台阶。FFmpeg 以 G、B、R、A 浮点平面输入、half/ZIP16 输出；`setparams=alpha_mode=premultiplied` 仅标记数据，防止独立焦散 A 被误乘到技术 RGB；`setsar=1` 写入 TinyEXR 必需的像素宽高比。无 mipmap 的 RGBA half 理论纹理存储为 68.96 MiB，非驱动实际显存测量。

历史 RGBA8 物理场烘焙记录：最大波高 1.220737、最大单轴坡度 0.305184、二维 CFL 数 0.51659、相隔一个周期同相位的湿域波高 RMS 差 0.001998。原 PNG 为 2157878 字节；当时无 mipmap 的 RGBA8 理论纹理存储为 34.48 MiB。这些生成诊断作为原模型记录保留，不充当新 EXR 文件大小或新增光效验收数据。

变深度浅水传播速度及反射原理可参考 [Clawpack 大陆架波浪示例](https://www.clawpack.org/gallery/_static/apps/tsunami/shelf1d/Shelf_1d.html)。本项目使用上述局部简化离散与自有烘焙工具。

## 光学、岸线与原画采样

- `water_dream.gdshaderinc` 使用连续多色介质覆盖安全湿域。介质场采用固定尺度的主流横向、纵向线性投影坐标，再经多尺度噪声折叠；翠绿、青蓝、紫罗兰、玫红以连续权重混合。该坐标替代非均匀的流函数坐标，避免低速旋流中心的采样范围被压成大块近似纯色。
- 介质的解析平流速度由主流、绕 `(170,760)` 的旋流和两组无散度扰动组成。每个相位执行两个中点回溯步，近似追踪介质特征线；它只搬运程序介质的采样坐标，不改原画、技术流场或烘焙波面。
- 体色复用现有十八秒显式周期和相差半周期的双相混合。每相先完整计算介质颜色和浓度，再按已有余弦权重混合；回卷相位的权重及其导数为零，没有新增色相时钟或独立动画时间。
- 沿同波面法线折射的视线，在美术深度 2、7、12 处读取三份介质。每个样点依据岸距和介质浓度计算 Beer–Lambert 指数透射，并以折射光线方向近似入射光衰减。近岸样点偏移由 0～14 世界单位岸距平滑减小；体色内部不再额外乘 G 覆盖，完整湿域覆盖只在最终合成使用一次。浓度、消光系数、光程及光源强度均为二维原画的美术尺度，这不是完整三维散射积分。
- 三份介质分别调制原折射水纹的线性 RGB：先归一介质光色亮度，再以 `base / (0.70,1.0,1.10) × source^0.82` 做参考水色适应及光谱增益，并将结果归一回该原像素亮度。随后通过 Beer–Lambert 权重混合原水与染色水，保留像素之间的原有通道差异，不以同一纯调色板颜色替换整片水纹。
- 法线由同一高度场的坡度重建。为适应原画俯视投影，显示坡度放大 6.0 倍；它是美术尺度，不是额外模拟出的波高。
- RGB 分别使用折射率 `1.333 ± aurora_strength × 0.06` 和中间值，通过 Snell 折射计算原画采样偏移；Schlick 反射使用 `F0=0.0204`。光学深度是二维原画上的视觉近似。
- 焦散仍来自烘焙高度场的近轴折射落点 Jacobian，对 `shift=bend(x)×grad(h)` 求完整梯度并包含变水深项。统一分支将同场聚光值的变化放大 4 倍后限制为 0.76～1.30，与法线方向受光共同乘到同一份线性水体颜色；不再另画分通道焦散亮条或只沿聚光脊出现的珠光贴片。该算法含美术增益，不是完整光线追踪；聚光原理可参考 [NVIDIA GPU Gems：Rendering Water Caustics](https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-2-rendering-water-caustics)。
- Fresnel 天光和 GGX 反射也在这份线性水体颜色上完成能量混合。反射仅借用当前水体归一色度的弱色偏，权重为 `spectral_strength×0.25`，不再读取第二份薄膜颜色场；`spectral_strength` 同时调节反射能量。中性反射与体色共享受光、覆盖和最后的显示压缩。
- 光学法线保留三组小振幅重力—毛细短波，世界波长为 4.8、7.5、3.3；以 `omega²=g*k+(sigma/rho)*k³`、美术单位 `g≈1.2` 和 `sigma/rho≈0.1` 估计频率，再取十八秒周期的 4、3、5 次整数谐波。统一分支仅以 0.16 权重混入短波坡度，并使用 `GGX alpha²=0.038`，限制规则交叉格纹和过窄闪光；它只微扰受光，不改变原画位移，也不代表真实水体的 SI 单位参数。
- 体色、焦散、天光及反射完成后，统一分支只执行一次软肩部和一次 sRGB 输出转换。软肩部起点为 `max(0.78, base_peak)`，超过起点的 RGB 等比例压缩以保持色相，避免无介质处重新压暗原图高光；没有逐层反复压色，也不重调地图底图。
- `dream_strength=0` 完全回退到既有水面路径；0～0.12 使用 `smoothstep` 交接两套结果，达到 0.12 后只执行统一光学。旧路径保留分通道焦散、Belcour/Barla 两阶薄层谱积分和虚构 `n=1.62` 介质；`film_thickness_nm` 只影响该兼容路径。其理论参考仍为 [Khronos KHR_materials_iridescence](https://github.com/KhronosGroup/glTF/tree/main/extensions/2.0/Khronos/KHR_materials_iridescence)，默认 `dream_strength=0.9` 的致幻洋流不执行独立薄膜叠加。
- 8192×4096 原图仍分为八块无损纹理。内部边界留边扩大至 24 原图像素，覆盖合成位移最大 4 世界单位所需的 `ceil(4 × 8192 / 1774) + 2 = 21` 像素预算。半开核心区独占绘制，留边仅供跨块采样。
- `runtime/ocean_mask.png` 仍为 1774×887，改为 RGB 通道封装：R 逐像素保留既有运动蒙版，G 为完整湿域内的海洋体色覆盖，B 为截断到 64 世界单位的岸距除以 64。G/B 从既有 `water_flow_field_rgba.png` 的 B 通道恢复完整湿域与海河份额生成，不从内缩运动蒙版反推岸线；G 在距岸 0.5～2 世界单位平滑建立覆盖并乘海洋份额。河流蒙版及原流场不变，没有新增纹理路径或加载步骤。
- 位移与表面反光继续使用原 R 蒙版及流场 A 的保护，保留 2.5 世界单位零效果带、4.5 世界单位渐变带和入海口原海河运动权重。体色用 B 岸距按 `1-exp(-岸距/(17+9×浓度))` 增加参与量；当前浓度 0.6～1 对应约 22.4～26 世界单位的渐变尺度。G 只参与最终覆盖，体色内部不再乘一次 G，也不套用运动安全带；岸石仍由完整湿域覆盖隔离。
- 输运、波高投影、折射和各色散通道合并后分别限幅；每次最终采样检查安全水域及图块边界，不安全时回到原位置。物理网格的湿域边界与用于保住岸石像素的内缩水面显示蒙版分开处理。
- `python tools/art/build_wonderland_water.py --refresh-color-shore` 仅重建同一海洋蒙版的 G/B 通道，R 原值直接复制。此次岸边修正没有重新分类底图、修改流场或重烘物理 EXR；渲染按 `max(R,G)` 选择覆盖，再将位移和表层光按原 R 权重合成，保证静水安全带可连续着色而运动范围不扩大。

## 参数与控制

参数位于 `assets/adventure/wonderland/config/fx_regions.json`；图集路径和 `surface_state_info` 描述物理网格，不属于运行时动效参数白名单。

| 参数 | 致幻洋流 `ocean` | 河流 `river` |
| --- | --- | --- |
| 默认状态周期 | 18 秒 | 18 秒 |
| 合成采样位移上限 | 3.2 世界单位 | 1.7 世界单位 |
| 光学亮度参数 `shimmer_strength` | 0.045 | 0.032 |
| 色散参数 `aurora_strength` | 0.38 | 0 |
| 极光体色强度 `dream_strength` | 0.9 | 0 |
| 反射色偏及能量 `spectral_strength` | 0.42 | 0 |
| 兼容薄层基准厚度 `film_thickness_nm` | 520 纳米（默认统一分支不读取） | 520 纳米（旧分支谱域反射关闭） |
| 介质场尺度 `aurora_scale_world` | `(90,38)` 世界单位 | `(90,38)` 世界单位（体色及谱域反射关闭） |

`dream_strength` 和 `spectral_strength` 均接受 0～1。前者控制体色参与量及统一光学分支交接；后者在统一分支控制反射色偏和能量，取 0 时仍保留基础中性反射，在旧分支才作为薄层谱域强度。`film_thickness_nm` 接受 120～1400 纳米，仅供旧分支使用；`aurora_scale_world` 两轴均至少 8 世界单位。参数沿用完整校验后统一提交的接口，非法值不能部分更新材质。

`aurora_scale_world` 在统一分支控制连续体色介质的空间尺度，在旧分支控制薄层厚度场尺度。`swirl_strength`、`swirl_center_world` 仍仅兼容已有参数接口；体色解析速度场的中心及扰动由着色器确定，不由这两个旧字段驱动。这些参数不动态重塑烘焙波面，改变物理场形态需要重烘图集。`wavelength_world` 仅保留给既有径向涟漪模式，默认流动模式读取物理状态。

主菜单的参数校验与显式周期入口继续复用，主菜单本身未修改；地图根节点经现有效果总线提供时间，不使用 Shader `TIME`。全局运动暂停冻结当前画面，区域关闭恢复静态底图；原区域独立冻结语义保留，因此单独关闭再开启一个区域会改变它与另一水域的相对相位。

资源仍通过既有 SceneTransition 和地图纹理缓存准备。首屏清单只纳入已存在的状态图集；适配器验证路径、元数据、帧容量、量化范围和图集实际尺寸，失败只拒绝该水域，保留静态地形，不新增全局加载器或缓存。

## 历史物理场检查与当前边界（2026-11-16）

当前沿用此前验收的 5933161 字节 half EXR；当时运行确认 `Image.FORMAT_RGBAH`，尺寸 3104×2912。烘焙诊断与旧模型保持一致：最大波高 1.2207372189、最大坡度 0.3051843047、CFL 0.5165905083、跨周期同相位 RMS 0.0019981922。旧 RGBA8 图集已由 EXR 替换，本次体色改动没有重烘波面或加载第二套状态。

历史谱域反射版的实景预览为 `D:/Dev/PvZ/_review/wonderland_8k_20261116/water_spectral.mp4`（18秒、1280×720、30帧/秒，1915150字节）；代表原始画面为 `water_spectral_240.png`。该版游戏捕获视口为 2728×1536，录像为便于查看缩小编码。当时检查了三个代表相位，图形运行及编码正常退出，无脚本或着色器错误；没有运行自动测试或性能基准。对应日志为 `water_spectral.godot.log`、`spectral_import.godot.log` 与 `spectral_bake.log`。这些记录不包含本次整片极光体色，不能作为体色版本的成功结论或游戏性能测量。

当前统一光学版本的正式地图预览为同目录下的 `water_dream.mp4`：18 秒、1280×720、30 帧/秒、540 帧、1795250 字节。实际捕获视口为 2728×1536，代表原始画面保留为 `water_dream_240.png`。已核对代表相位，最终图形运行与编码正常退出，日志无脚本或着色器错误；`water_dream.godot.log` 同时确认仍读取原 RGBAH 状态。与 HEAD 旧蒙版逐像素比较，海洋运动 R 通道完全相同。未新增或运行自动测试、性能基准；录像帧率不是实际游戏性能测量。重建过程只保留最终录像、一个原始代表帧及必要命令和日志，已清理本次隔离存档与中间画面。

已完成的上一版 RGBA8 物理场只做资源导入与短图形预览，没有运行自动测试、性能基准或重复导航交互检查。烘焙数值是生成过程的诊断记录，不等于流体模型验证或性能验收。

该历史版本的预览位于 `D:/Dev/PvZ/_review/wonderland_8k_20261116/`：`water_physical.mp4`、`water_physical_40.png`、`water_physical_river.png`；图形预览日志为 `water_physical.godot.log`。这些文件不包含新增谱域水光及半浮点图集，不能作为当前版本的视觉验收证据。

新增光效继续遵循用户“避免过度测试”的要求，采用少量有界图形预览，不扩展自动测试或基准范围。每次导入及图形作业限制时长和日志，只保留必要画面；图集文件大小、实际显存和性能结论必须分别依据对应产物或测量记录，不能从理论纹理字节数推断。

历史记录：提交 `9d3c05c7` 的宽光带版本曾做 0/16.8 秒像素一致性对照及 60 FPS 限制下的绘制调用采样。那些结果只适用于旧版本；新图集的近周期性、纹理成本及光学采样已经改变，不能沿用旧版“首尾像素完全一致”或性能结论。

瀑布、特殊区域、天气及正式关卡入口仍属于后续阶段。

### Release atlas storage (v1.2.0)

The EXR is retained as the authoring source. Runtime map declarations use `water_state_atlas.res` (Godot ImageTexture, ResourceSaver.FLAG_COMPRESS). Rebuild it with Godot 4.7.2 using `--headless --path <project> --script res://tools/art/pack_wonderland_water_atlas.gd`; the shallow-water bake calls this step automatically via `--godot`. The packer checks dimensions, format and every decoded pixel byte before replacing the runtime resource. Both export presets exclude the authoring EXR; the original RGBA half data, sampling and mipmap settings are unchanged. The imported source measured 72,310,836 bytes, the compressed runtime resource 12,523,094 bytes. Disk/package savings do not imply lower GPU texture memory.
