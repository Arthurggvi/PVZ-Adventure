# 不日城 · 深夜公路追拍

## 2026-12-13 — Art contract / depth-continuous projection and surface detail

Stage 201 remains the native 5x9 battle, with original HUD, plant placement, White Duke encounter, news broadcast, 40 m/s travel (420 route units/s), GL Compatibility and FX OFF. This is a construction milestone, not final aesthetic sign-off.

- P0 projection: city, road and truck now write the same main color/depth target; the former city color target is disabled. The near view retains the native board projection. A smooth world-depth blend across z=-63.2..-100 m transfers geometry to a calibrated virtual city lens (focal 790–1060, tilt 7–21.5 degrees), using the actual camera projection matrix for clip Z/W. This is deliberately a hybrid projection, not a single physical pinhole camera. The independent reflected lens and foreground shutter remain. Curved transition surfaces and long triangles are approximated at vertices. The existing geometry verifier checked 361 curb-registration phases, residual 4.583e-13 px.
- P0 visibility: setbacks increased and two slim/promenade building families replace selected broad frontages. 110 blocks, 128 parcels, 25 building families, 195 infrastructure entries, five 410–480 m landmark vistas. No unwanted infrastructure/periodic envelope collisions. Approximate AABB ray analysis across 72 route phases, logical Y=170..335, still gives 84.28% of sampled visible hits to the first two rows (previous ~86.97%), landmark mean 3.13% and 45/72 phases below 1%; this target remains partial.
- P0 architecture: geometry-defined glazing panels, frame/floor registration, interior slabs and selected open atrium structure. Three actual Blender Eevee room studies (office, hotel and reception) baked to a 1536x512 atlas; window material uses approximate view-dependent parallax rather than transparent fully modeled interiors behind every window. Separate stone, metal and glass optical responses remain. Golden and green landmark cores gained visible middle-level structural fins, columns and luminous elements; their localized emitters feed the shared city lighting.
- P0 surface bake: 28 building instances / 12 unique source models / 313578 surface vertices. Directional direct irradiance and near-surface AO are evaluated from actual surface coordinates/normals; shared light atlas retained for remaining buildings. Reflection probe distance atlas adds approximate local parallax correction, not ray-traced runtime reflection. Road field peak 13.1698, zero clipped channels. Surface indexing requires lossless UV2 imports and no generated LOD for indexed meshes. Flat material semantics and quantized fractional seeds prevent high-frequency interpolation artifacts. Source index/offset/import/atlas checks passed via verify_art_contract.py; Godot diagnostic office mesh 14156/14156 distinct indices after fixing compression (before fix 10239/14156).
- P1 vehicle: revised actual truck mesh with structural edge members, braces, hydraulic rods and chassis details, 26 rotating wheels. Updated damp soil material and grid edging. Increased traffic on the connected parallel road.
- P1 shutter: depth-reconstructed city shutter 0.012 s (previous 0.027 s), depth-neighbor rejection, distance fade; near physical exposure remains 0.0333 s. Distant silhouettes are not subject to the same shutter as near objects. Distant shutter-copy transforms culled by route position. Motion A/B is illustrative: sampled horizontal gradient 5.668 off / 3.668 on, live feed can change between frames; not a controlled isolated optical measurement.
- P1 commercial design: integrated commercial screen structure, glass frontages and room functions differentiate districts; existing brand artwork/news system retained. No claim of fully new district-specific brand narrative or bespoke art for every parcel.

Verification: both Python asset and geometry verifiers passed. Native stills at 21 positions and six diagnostics, native news/White Duke and FX OFF/restoration observed; battle released. Main buffer desktop 2133x1200, reference city target update disabled. Native movie 48 s / 1440 frames / 1066x600, 1920 m (route units 1700..21860), no recorded distance discontinuity, 362 feed frames, 383 screen frames, released battle. Separate 48.016486 s realtime test (RTX 5060 Laptop GPU, GL Compatibility) 2867 frames / 59.71 fps, p50 16.632 ms, p95 18.549 ms, p99 20.089 ms, max 126.216 ms, eight frames above 33.3 ms; median draw calls 1307 (previous 880). Largest stall at 12.137944 s, just after encounter request; another 110.204 ms at 36.812011 s. Physics monitor reported 102.832 ms around 13.18 s. Monitor timings are correlated observations, not definitive root attribution. Peak remains unacceptable; no claim of a full fix. Verbose exit: 14 leaked objects and 7 resources listed, all audio streams/packets/playback; render-specific leak not observed in that list, absence of other leaks not established. Android, long-run memory behavior and unmodified natural progression remain unverified. Art samples still have limited skyline exposure, repetitive midground and insufficient monumental atmospheric depth compared with the target; no final art acceptance.

Evidence: D:/Dev/PvZ/_review/midnight_city_art_20261213/ (stills_1797130730, realtime_1797130751, movie_1797130813, artifact_diag_1797130579). Desktop: PVZ_MidnightCity_Art_Preview.mp4, PVZ_MidnightCity_Art_Stills.jpg, PVZ_MidnightCity_Art_Motion_AB.jpg, PVZ_MidnightCity_Art_{Gold,Green,Media}.png.


## 2026-12-13 — Film / unified lighting and photographic staging

Stage 201 retains the native battle, 5x9 deck, HUD, live news, White Duke encounter and 40 m/s travel (420 route units/s). The implementation remains GL Compatibility compatible. The nine approved work items are implemented in the formal scene; aesthetic final acceptance is not asserted.

- Unified lighting: 724 authored emitter records feed the offline city transport and periodic road irradiance field (600 longitudinal samples, 8 cross-road samples, 5 directions, 2 heights). Architecture, road, vehicles, actor adapter, rain, spray and near atmosphere use the same source model/field. Static ad colors are sampled from actual artwork; live video spill on the screen's facade is GPU sampled, while additional near-object spill is a bounded average approximation.
- Composition and direction: five smooth route beats vary the city lens (focal 890–1060, tilt 6.5–7 degrees) with synchronized reflection projection. Three modeled skywalks join actual facade wall intersections. The verifier checked four attachment corners, non-anchor intersections, periodic building bounds, and 361 registered curb phases (maximum residual 4.583e-13 px). 110 blocks, 128 building parcels, 195 infrastructure entries. Curb registration does not prove universal cross-camera projection.
- Materials: localized geometric luminaires and distinct facade optical treatments, 16x32 directional irradiance tiles, 32x32 reflection tiles with real screen geometry in the offline BVH; decoded linear interpolation. City air atlas 240x96x12, improved geometric exclusion, localized volumetric scattering and corrected near-road fill.
- Optical pipeline: rational sqrt companded radiance on RGB8 compatibility targets, linear headroom 64 instead of 12, decoded filtering, broad bloom and film mapping. This is not a native floating-point HDR framebuffer or full ray tracing. Road light field clips 19/144000 channels (max pre-encoding 17.7373).
- Exposure: depth-reconstructed city shutter (0.027 s) and matching reflection pass cover new/old materials, silhouettes and screens, with existing three geometric near exposures and road travel integration. Removed duplicate legacy per-window motion term. Road and traffic disocclusion/per-object motion remain approximations; HUD and native deck are excluded.
- Actors: stage-owned shared surface/contact materials, 30 Hz CPU field sampling with interpolated visual updates, directional rim from sprite gradients. Preserve native custom materials, combat/status logic, weak ownership and detach lifecycle. This is not full normal-mapped relighting. Rain/spray share irradiance, wetness and puddle response were revised, with metric ripples and restrained reflections. Optional FX OFF restores actor materials and bypasses extra optical passes.

Verification: Godot import and geometry verifier completed. Native stills at 21 route positions + 6 diagnostics, including FX OFF/restoration, motion A/B, news and White Duke. Motion A/B sampled city region horizontal gradient mean 6.29 (off) vs 2.94 (on) in display units; frames are two apart, so live content can vary. Native movie 48 s / 1440 frames / 1066x600, 1920 m, 0 recorded distance discontinuities; feed 539 frames, screen 572 frames; battle released. Realtime independent 48.016782 s, 2842 frames (59.19 fps), p50 16.597 ms, p95 19.266 ms, p99 22.924 ms, max 322.349 ms, median draw calls 880, RTX 5060 Laptop GPU / GL Compatibility. Peak stall is unresolved. Verbose movie exit shows 24 leaked objects / 11 resources, all identified as MP3/Ogg audio/packet/playback objects; no new rendering resource is identified in that list. This does not prove absence of other leaks. Android and complete natural battle progression remain untested; prepared combat and forced native encounter are not a normal full playthrough. Scene retains narrow skyline exposure and simplified facade/lighting detail, so final reference-image quality is not signed off.

Evidence: D:/Dev/PvZ/_review/midnight_city_film_20261213/ (bake_final.log, stills_1797128452, realtime_1797128503, movie_1797128566, final_movie_sheet.jpg). Desktop: PVZ_MidnightCity_Film_Preview.mp4, PVZ_MidnightCity_Film_Stills.jpg, PVZ_MidnightCity_Film_Motion_AB.jpg.

## Metropolitan Core / 2026-12-13 — current art and geometry contract

Supersedes the previous Urbanism building selection, camera and lighting parameters. Stage 201 remains the native battle scene; no change to the gameplay entry, default travel speed (40 m/s), board projection or news/boss/FX contracts.

- The same 1800 m periodic street plan now contains 110 blocks, 128 building parcels, 23 used model families, 192 infrastructure entries and 50 rail supports. All 23 front-row parcels use premium commercial high-rise models, minimum actual height 108 m. Five monumental landmarks are 410–480 m high. Five designated vista corridors widen with depth, preserving the street walls while revealing the landmark faces.
- metropolitan_architecture.py generates premium office, hotel, civic, deco and media complexes, monument families, near occluders and twelve skyline families. metropolitan_media.py generates five dedicated commercial ad designs. GLBs and textures are imported assets, not runtime Python dependencies. urban_block_plan.py supplies the parcel selection and dimensions to build_metropolis.py and the runtime cinematic_layout.gd.
- City camera focal setting 1060, tilt +7 degrees. Existing board lens unchanged. Near architecture uses actual geometry and motion exposure. Commercial materials distinguish glass, metal, stone, structural framing and window emission. The new facade reflection atlas uses approximate static ray-intersection probes against the city geometry, not full runtime ray tracing. Directional irradiance, volume and reflection atlases were rebuilt for the final layout.
- Geometry verifier passed: 0 building/infrastructure envelope conflicts, 0 periodic building envelope conflicts, 0.45 m minimum roadside clearance, curb registration residual 4.547e-13 px. The registration check is limited to the curb.
- Native stills: 21 route positions, including five landmark vistas, and four diagnostic shots for news, windows off, FX OFF and White Duke. FX OFF and restoration confirmed. Fixed-step movie: 48 s, 1440 frames, 1066x600 at 30 FPS, 1920 m travel, 0 recorded spatial discontinuities, 536 feed frames, 569 screen frames, native boss encounter and released battle. The prepared battle is not a normal playthrough.
- Separate realtime run, RTX 5060 Laptop GPU / GL Compatibility, 1192 frames in 20.013617 s (~59.6 FPS); p50 16.666 ms, p95 18.412 ms, p99 19.444 ms, max 129.468 ms; median draw calls 839. No movie-mode or fixed-step flag. Long-session and Android performance not validated.
- Visual review: premium high-rise frontage and monumental green/gold facade vistas now read as a core metropolitan district rather than low-rise outskirts. Repeated facade rhythms, hard depth transitions and framing of towers behind the HUD still require further art review. The long movie exit reports 32 ObjectDB instances and 15 resources in use; ownership has not been established. Do not claim leak-free operation or final visual acceptance.
- Evidence: D:/Dev/PvZ/_review/midnight_city_metropolitan_core_20261213/ (bake_final.log, stills_1797092054, movie_1797092127, realtime_1797092184). Desktop: PVZ_MidnightCity_Metropolitan_Preview.mp4 and PVZ_MidnightCity_Metropolitan_Stills.jpg.

## Urbanism / 2026-12-12 — current geometry and verification contract

Supersedes earlier Metropolis geometry counts and camera settings below. The formal stage 201 still uses city_pursuit.gd and city_world_3d.gd; the existing combat, news, boss and optional FX entry points remain unchanged.

- Layout: urban_block_plan.py -> urban_plan.json -> build_metropolis.py -> cinematic_layout.gd and GLB assets. A periodic 1800 m street plan defines 110 blocks, 133 building parcels (a parcel may hold a building group), 16 model families, 6 cross avenues, 3 collector roads, 5 landmark vistas and plazas, and 177 infrastructure entries. The periodic railway separately uses 50 spans and 50 supports. Buildings must fit their parcels without collision-driven relocation.
- The 40 m/s travel speed is unchanged. City lens focal setting 900 and tilt +8 degrees; board lens unchanged. Crossings and their cars share the foreground camera. The mathematical registration check applies to the road edge, not every point of the dual-camera composite. Hero and media geometry are scaled uniformly. Repeated rail/parallel viaduct geometry is statically instanced.
- Masonry, brick, glazing, zinc, concrete, shopfronts, and landmark materials are distinguished from window emission. windows_enabled is an architectural diagnostic. Directional indirect lighting and eight volume slices were rebaked against the final layout, using 632 source entries; this is an approximate baked light transport solution, not full runtime ray tracing.
- Geometry verifier: 0 building/infrastructure envelope conflicts; 0 periodic envelope conflicts; minimum roadside clearance 0.45 m; curb registration residual 5.68e-14 px. These checks do not prove visual quality.
- Native stills: 16 positions over the full route plus news, windows-off, FX OFF and boss diagnostics. Native fixed-step movie: 48 s / 1440 frames / 1066x600, 1920 m travel, zero recorded distance discontinuities, 503 feed frames, 536 visible screen frames, native White Duke encounter and released battle instance. The prepared combat arrangement and fixed-step export are not a normal playthrough or a realtime FPS benchmark.
- Separate realtime measurement, RTX 5060 Laptop GPU / GL Compatibility / 1066x600 / prepared combat including a White Duke encounter: 1193 rendered frames in 20.011571 s (~59.6 FPS), frame time p50 16.084 ms, p95 29.263 ms, p99 32.215 ms, max 147.14 ms; median reported draw calls 854. No fixed FPS or movie capture flags. Not a mobile, stress, or long-session benchmark.
- Outstanding: strong turquoise atmospheric saturation, planar podium facades, some repetitive mid-distance window patterns, and large temporary board occlusion by crossings need additional art/readability review. Full spatial continuity outside the curb registration line is not mathematically established. The long movie exit reports 18 ObjectDB instances and 9 resources still in use; ownership is not yet established. Android performance and normal end-to-end play remain unverified. Do not mark all acceptance criteria passed.
- Local evidence: D:/Dev/PvZ/_review/midnight_city_urbanism_20261212/ (bake_verified.log, stills_1797090204, movie_1797090247, realtime_1797090300, movie_sheet.jpg); desktop PVZ_MidnightCity_Urbanism_Preview.mp4 and PVZ_MidnightCity_Masterplan.png.


## Metropolis / HighSpeed 渲染契约（2026-12-12）

不夜城必须具有激进的高速追逐感。近景实体快速掠过、具有实际遮挡和定向快门残影；禁止用全屏模糊、均匀横移楼墙、速度线或过量雨丝替代空间速度。远景保持较慢、稳定的运动，战斗棋盘与 HUD 始终清晰。正式演出继续使用原有战斗、新闻、追逐和探照灯接口。

- 城市空间由 build_metropolis.py 生成：108 栋建筑、19 个建筑族、100 个交通及基础设施模块，1200 米路线周期。包括独立地标、低层街区、纵深大道、交叉高架、并行路网、曲线匝道与建筑集成式媒体屏幕。
- city_world_3d.gd 的默认 420 行程单位/秒对应 40 m/s（144 km/h）。近景快门 1/30 秒；中心及前后两个真实几何曝光缓冲共同积累线性辐射度与覆盖率。建筑窗灯和道路标线按各自物理曝光足迹采样，不模糊棋盘或 HUD。
- bake_cinematic_transport.py 使用新城市实际几何重新求解方向性间接照明及八层体积散射。verify_cinematic_assembly.py 验证实际 GLB 边界、建筑与设施包围盒、轨道落地、路缘注册。
- FX OFF 保留实际城市、近景遮挡和基础演出，按已有兼容性开关停用额外快门缓冲、反射及光学效果；默认画质不得为性能借口删减城市层次与动势。
- 本轮实机验收：36 秒、1080 帧、1066×600、30 FPS；连续行程无跳变，覆盖 1440 米。新闻信号与白爵士遭遇已实测。包围盒校验未发现建筑或建筑/设施冲突。短程 verbose 退出诊断剩余音频播放资源警告，未发现此次快门渲染资源的泄漏项；长程普通日志仍有未细分的退出警告，Android 实时性能和全部视觉细节仍需进一步验证。定帧录像不作为实时帧率证明。

以下旧版本记录仅供历史追溯；以本节正式契约为准。


## Urban 渲染重构（2026-12-12，当前正式入口）

正式第 201 关仍使用 \`midnight_city_battle.tscn → city_pursuit.gd\`；本次以这一条实际运行路径为准，保留原生战斗、新闻节目导演、转播、探照灯、下洗与轨道交通。旧 \`midnight_city_environment.gd\` 的本地未提交工作未被覆盖，也未重新接入正式关卡。下文 Cinema 与 0.2.0 的参数和验收记录为历史资料；如与本节冲突，以本节为准。

- \`city_projection.gd\` 集中定义固定 5×9 棋盘、视野、路缘、路面近远倍率与反投影。临街、高架、道路、直播挂点共享行程相位；FX OFF 车道标线由相同地面投影派生。
- \`city_canyon.gd\` 替代旧的成品街景双全景：far / middle / street / near 四个有界渲染平面。每层使用周期纹理的连续世界采样；楼体材质、发光窗与多尺度散射分别独立生成。近景的三点横向快门采样按屏幕速度计算；种植区不使用运动模糊。
- \`urban_layer.gdshader\` 使用兼容渲染器的预乘合成、独立发光及分层散射，不依赖 Forward+、HDR 2D、SSR 或全屏模糊。FX OFF 保留建筑/窗灯/视差，禁用额外散射和快门取样；道路和车辆沿用正式可选渲染开关。
- \`cinema_asphalt.gdshader\` 不再采样成品街景估算发光；按相位取样临街发光、远端发光与低分辨率散射，配合粗糙水膜、桥体遮挡和探照灯。\`street_light.webp\` 是共享路线空间光场，车辆 GPU 材质与 CPU 战斗主体照明都从该纹理取样。
- 玩家车台由原始美术按四点单应性重投影，底盘保持等比缩放；车头采用轴线校正并与底盘轮胎接地高度对齐。它仍是固定镜头的弱透视 2.5D 资产，不声称已替换为真实统一相机的 3D 车辆模型。
- 运行时资产位于 \`assets/adventure/midnight_city/urban/\`，16 张 WebP，共约 3.94 MB 磁盘体积；各资产及 Godot 导入侧文件纳入 Git。最大纹理宽度为 4096。基础和发光图启用 mipmap；散射图降为四分之一宽高。无需运行时 Python 或 Blender。
- 可重建源：\`tools/adventure/midnight_city/pipeline/bake_urban_canyon.py\`（确定性程序化立面几何、发光/散射图）；\`bake_urban_vehicle.py\`（既有美术的车台/底盘/车头重投影）。使用 Python + Pillow + NumPy，从任意目录运行均基于项目根目录定位输入输出。

### 本轮实机验收

GL Compatibility、原正式场景、隔离 user://，7 张原生战斗截图覆盖四个行程位置、新闻、FX OFF、白爵士；FX OFF 与恢复均成功，战斗实例释放。15 秒 1066×600 / 30fps 录像连续行程 10700→17000，共 450 帧，逐帧增量恒定 14，行程跳变 0；跨过临街相位一次与近景相位两次。抽查回卷前后帧未发现整层消失或位置突跳。录像使用定帧导出，不能当作设备实时 FPS 成绩。录像退出记录 6 个 ObjectDB 实例和 3 个资源仍占用的警告；资源归属未进一步定位，未宣称零泄漏。Android 实机耗时、显存与长时间稳定性仍需独立验证。

验收工作区：\`D:/Dev/PvZ/_review/midnight_city_v030_urban_20261212\`。资产尺寸、摘要和两份原生运行报告见本轮 \`urban_verification.json\`。


正式入口是航海图的第 201 关。战斗场景 `scenes/adventure/midnight_city_battle.tscn` 使用 `city_pursuit.gd`。平板车在高架、酒店和新闻广场之间穿行，玩家始终使用原生五行九列、卡槽及战斗镜头。

- **街区与车台。** 远塔随弯道缓慢横移，低矮酒店的透明楼缝露出后面的天际线。中景酒店与路面反射共用行程，近处的高架投影到车台，高速护栏擦过画面下边缘。种植床按棋盘投影，轮胎与底盘单独按原比例安装。远城、酒店和 M-07 车台为本次生成的专用美术，位于 `assets/adventure/midnight_city/cinema/`。车头和敞篷车取自 v2 图集，画廊沿用 AFTER HOURS 广告。
- **开播。** 首次真实发射或正数扣血引来新闻机，未触发常规交火的阵容在第八波进入节目。白爵士出场直接接管镜头。真实种植、发射和命中决定取景大小与灯手瞄点；光斑会略微扫过目标再回正。普通落子、选卡与新闻镜头互不影响。
- **画外新闻机。** 飞机全程位于视野上方。专属八秒无缝旋翼声经本关立体声混音组送往 SFX，车旁听点和同一条航线决定左右声像、滤波和音量。轨道投影到近墙、车床和沥青时各有不同的半影。旋翼正下方的雨线分向两侧，路面水雾和湿纸向外翻卷。机腹灯独立瞄准，最初扫过建筑，随后穿过雨幕压到交火点。可选视觉特效与音量设置独立。
- **巨幕。** 画廊内屏位于牌栏下方，正面与右侧折面播放同一个镜头。初始显示雕塑广告，直播约有三分之一秒传输延迟。五张 320×180 的 GPU 画面轮转，每秒至多提交十二次拍摄；所有楼屏共享同一条信号，仅在直播屏入画时拍摄。机身、卡槽和电视都处在取景之外。关闭可选渲染会释放拍摄缓冲，街景和广告仍可见。
- **定位。** `set_preview_distance()` 和 `set_preview_time()` 是独立的美术拍摄入口。正式战斗只用行程推进空间，交火、波次和 Boss 仅切换节目。

## 0.2.0 历史设计与验收

本关直接集成在正式PVZ-Adventure工程，发行版本继续由全局版本流程管理。0.2.0重做雨夜城市美术、严格拆层、局部光照、道路透视及连续行驶；战斗使用原生系统。

## 正式入口与规则

海滨城镇 → 航海图 → 不日城。沿用既有远航许可，由 `AdventureSession.enter_stage(201)` 和 `SceneTransition` 进入 `scenes/adventure/midnight_city_battle.tscn`。

- 数字编号201，稳定身份 `midnight_city.boulevard`，地区存档命名空间 `midnight_city`。
- 进入资格沿用神殿终末通关及戴夫对话，不改旧存档和通关记录。
- 普通20波、噩梦30波，200初始阳光，首波保护25游戏秒，夜间不自然落阳光。
- 末波清场后通过原生遭遇控制器生成白爵士，必须击败并结束死亡演出才可结算；返回既有海滨城镇。
- 原生卡牌、种植、弹道、敌人技能、暂停、续战、掉落与保存事务继续使用公共实现。
- 普通追加一把本关噩梦钥匙；没有免费升级或存档补发。首版数值、白爵士75000HP及配卡经济仍需独立实玩校准。

## 摄影机与共同坐标

世界视野约1421.33×800，镜头左上(0,0)、zoom0.75，对应1066×600逻辑录像。母图与临街透明层均为1774×887，严禁紧边裁切后仍套用旧坐标。

| 项目 | 当前值 |
| --- | --- |
| 棋盘 | 5行×9列 |
| 棋盘左上 | (230,336) |
| 单格/格距 | 80×72 |
| 行脚点 | 396 / 468 / 540 / 612 / 684 |
| 路缘世界Y | 322 |
| 临街母图路缘 | 第347像素行 |
| 临街世界宽 | 1900 |
| 临街等比系数 | 1900/1774 |
| 临街世界上缘 | 322−347×1900/1774 |
| LED内屏母图区域 | Rect2(1151,133,310,113) |
| 白爵士初始中路 | (1120,540) |
| Home败北中心/GoHome脚点 | (145,516) / (170,540) |

棋盘相对0.1整体下移56世界像素，给城市保留更多高度。格子脚点由BoardDefinition派生，未修改公共棋盘。车架悬挂只影响附件，格子与点击范围固定。车头、敞篷车、直升机全部按审核后的图集区域等比缩放。

## 空间分层与职责

| 层 | 位置/速度 | 表现职责 |
| --- | --- | --- |
| 远城 | 背景画布，相对z−30；行程×0.13 | 高楼体量、城市密度、低对比雾化；运动最慢 |
| 公路 | 相对z−28；同一地面逆投影 | 沥青、六条等宽车道；路缘倍率0.48，近处增至1.14 |
| 湿路反光 | 相对z−26；严格跟随中景 | 只取真实灯窗亮部，粗糙扰动、衰减，不画清晰倒立楼 |
| 临街透明带 | 相对z−24；行程×0.48 | 统一建筑、人行道、灯具和LED，稳定的街区关系 |
| 车台与座驾 | 背景画布前部 | 规则种植面、接触阴影、悬挂、实际Boss座驾 |
| 原生主体 | 原战斗画布 | 植物、僵尸、弹道及Boss原有状态 |
| 局部光 | CanvasLayer2 | 探照灯与少量环境反照，避开全屏染色 |
| 新闻屏 | CanvasLayer4 | 一次BackBufferCopy，共享材质，实际战斗等比显示 |
| 极近建筑/飞行器 | CanvasLayer7；近楼行程×1.32 | 近距离裁切的雨棚与玻璃立面，细柱网、强局部灯带、轻微横向快门残影 |
| HUD | 本关牌条8、悬停/前景卡条10、拖拽20、原生UI50 | 卡槽、阳光、菜单及Boss血条 |

近景由已有玻璃纹理和引擎几何组成。第一轮整齐的通长檐口因读成横挡板被退回，现改为640与430世界像素宽的两种固定檐角，间隔1600、整组周期3400；屋面分别从y724/y707开始，保留大片路面间隔。放大的玻璃、粗柱、湿屋面、金属接缝与紧固件提供近距离尺度，暖白强光只集中在每块檐口的一处灯具。体量自然延伸出画框，经过时可遮住轮轴，但不覆盖y336–696的种植范围。先画不透明实体，再用速度决定的小位移采样柔化材质与边缘，避免整栋楼透底；FX OFF只绘制一次中心样本。动态模糊由引擎计算，战斗与HUD保持清晰。

## 连续行驶与透视

`_distance` 是唯一行程源。临街的正反两块组成3800世界像素周期；远景和近景各有有界实例池。相邻边界使用同一列像素，循环身份固定，不在视野内随机换楼。临街、内屏、倒影共用 `_street_tiles` 原点、镜像标记与等比缩放。

道路的投影倍率为 `s=lerp(0.48,1.14,depth)`，横坐标使用 `x/s−distance`；纵向使用 `H×(1/0.48−1/s)/(1/0.48−1/1.14)`。六条车道在反求的地面坐标中等宽，纹理和标线使用同一投影。路缘速度因此与临街楼脚一致，近处地面逐渐变快、变大。

0.1录像曾在第12秒调用 `set_preview_time(62)` 并同时改写 `_distance`，造成约3990世界像素的可见跳场。0.2将两者拆开：

- `set_preview_time(seconds)` 只定位节目，不改公路行程或运动时钟。
- `set_preview_distance(distance)` 仅供静帧或开拍前定位。
- 正式旗波和Boss事件只推进节目；直升机、旋翼、悬挂使用连续运动时钟。
- 连续录像开始后禁止使用上述定位接口；只请求真实Boss encounter。

## 新闻、光照与兼容

正常第8波开启新闻，随后直升机入场和电视转播；选卡等待不消耗节目。屏幕世界矩形来自母图内屏像素，取消旧版与楼体不同速的漂移。没有直播、FX OFF、无效拍摄或shader失败时，覆盖层完全隐藏，露出母图内的雕塑广告和真实边框。

直播只复制一次主视口。使用实际裁切后的capture像素尺寸和每块屏的世界宽高比做等比fit，余下填暗边；文字和LIVE标识同样补偿非等比外框，不能横向拉宽植物或Boss。电视晚于复制绘制，HUD位于更高层，避免递归取景与拍入HUD。原生牌条脚本在开战和鼠标离开时会把CanvasLayer降到 `battle_layer`，其默认值为−1；静帧验收曾捕获直播盖住牌条下沿。本关仅在继承场景中覆盖 `CanvasLayerCardSlot.battle_layer=8`、`raised_layer=10`，没有修改公共HUD脚本。头像、菜单与Boss条仍使用原生UI50。

主体受光通过现有 `body.set_environment_color()`，保留受击、冰冻及技能色。蓝灰环境为主，强光集中在局部灯具、屏面、近景雨棚和新闻探照灯。远城另外覆盖独立的低强度垂直雾层，中景与近景不共用这层降对比。资源表随本场景加载，不进入全局启动预载。

FX OFF通过现有ConfigService入口切换：解绑公路自定义材质，关闭湿路反光、直播和探照灯，使用普通纹理与五组原生车道线段。车道仍按同一地面单应变换和行程投影。回调立即重绘并刷新主体环境色，暂停菜单内切换也不会暂留旧追光。这里的五组是五次 `draw_multiline` API调用，不等于五个GPU draw call。

## 素材与审核

正式素材位于 `assets/adventure/midnight_city/v2/`，来源、尺寸、SHA、退回原因及抠层误差见同目录 `SOURCES.md`，生产提示词见 `PROMPTS.md`。RGB纹理为WebP quality94，透明层无损，保留Alpha；五张纹理均启用mipmaps并使用线性mipmap过滤。

第一张新母图因道路空间不足被退回；第一轮车辆因粉尘状高光与留白不足被退回。原生合成审稿又发现车辆俯角不足，最终使用V3重新渲染车头和敞篷车的顶面，并按新轮廓更新裁切、等比尺寸、轮胎接触影、车头连接及Boss脚下支撑。没有把非等比缩放当成透视修复。临街抠层与母图的几个固定区域位移为0或1像素；图像不是像素无损提取，最终曝光以引擎合成为准。素材已逐张目视审核，合成后还必须检查近景体量、透视、接地、屏幕挂点和循环接缝。

## 验证记录

0.1的八项加载/导航/图形过渡回归曾全部通过，详见上一版本文档与 `D:\dev\PvZ\_review\midnight_city_20261212\validation_summary.md`。这属于历史版本记录，不能视作0.2重新执行了整套用例。

0.2的检查记录在 `D:\dev\PvZ\_review\midnight_city_v020_20261212`，全部为有界进程，录制采用独立用户目录，正式玩家存档未参与。

- 正式纹理导入完成，五张V2纹理均为 `mipmaps/generate=true`、`process/fix_alpha_border=true`。最后一次V3车辆增量导入17.23秒，校验车辆SHA为 `86f5df48364ae12769f5793a311d73c91a6c11959aa4eb11ecbb60da01fa955a`。
- 首轮实际图形运行发现条件数组的GDScript类型错误，已改成固定整数循环；没有以导入成功代替运行检查。
- 第二轮原生审图退回通长近檐与偏侧视车辆，采用当前两型近景和V3车辆。又从News截图发现直播覆盖牌条，使用本关CanvasLayerCardSlot属性覆盖修复。
- 最终R3四帧运行11.40秒，实际牌条8、前景卡片10、UI50，`diagnostics=[]`、`battle_released=true`。截图覆盖自然街景、新闻、FX OFF与白爵士。
- FX OFF通过正式 `set_optional_rendering_disabled(true/false)` 入口切换，两次返回OK。关闭时道路网格仍可见、自定义路面材质已解绑、反光隐藏；恢复后ShaderMaterial与反光重新生效。

连续影片为18.000秒、540帧、1066×600、30fps。开拍前行程和节目各定位一次；第300帧仅请求正式白爵士遭遇，没有在途中调用定位接口。行程从6206.66666666667连续增至11336.6666666667；每帧增量9.5至9.50000000000091，逆行/大跳变计数0。near第159–162帧覆盖近景回卷，street第179–181帧覆盖临街回卷；检查这些连续原生帧中的楼体、柱网、灯具、电视挂点及反光，没有出现身份突换、整块消失或突然重排。

最终MP4为H.264/yuv420p、AAC双声道，10,167,117字节，SHA256 `26844a9106158bd9f9ca132d4dc14ec3a3bd9f139fa0704b61de89c58f922783`。faststart已验证，6个退出清理帧不在交付影片内。录像按固定帧导出，不是设备实时帧率成绩。

影片期间没有脚本/Shader错误，战场释放确认 `battle_released=true`；但录制进程退出仍报告12个ObjectDB实例、6个资源未释放。现有非verbose日志没有对象或资源明细，无法据此判定来自本关、共享运行时还是录制工具；该项保留在 `movie_console.log`，不把影片运行写成“零全部诊断”。本轮没有为这项退出诊断修改公共战斗或重复录制。

## 尚未覆盖

完整玩家通关与数值平衡、Android实机持续性能仍需独立验收；现阶段BGM复用原夜间与白爵士曲目。短片预置演员并提前请求后段遭遇，仅用于画面和连续性展示，不是自然通关录像或实时设备性能成绩。

## 2026-12-13 ? Reveal, directional atmosphere and foreground composition

- Layout: 108 blocks, 120 parcels, 16 front towers (minimum tower height 108 m), 3 selected front viewing terraces, five landmark vistas and three retained skywalks. Four physical halo works behind the gold monuments, 36 emitter samples. AABB ray sampling in the logical y=170..335 band at 72 route phases: front+inner 84.28% -> 62.33%; landmark average 3.13% -> 9.63%; phases below 1% landmark coverage 45 -> 19. This is an envelope estimate, not actual rendered pixel coverage.
- Projection: fixed base focal 950 and tilt 14 degrees, local range 890..950 and 14..17 degrees; horizon excursion 35.239 logical pixels, maximum sampled vertical movement 0.931 logical pixels at 30 fps (analytical, not optical flow). The near board projection is unchanged.
- Lighting: real world backlights, separate near-media and deep haze response, baked incident-direction atlas and approximate anisotropic scattering. Integrated the rainy skybox from 5ab701cc into the new atmosphere. Dedicated surface data covers 242322 vertices; road field clip 0/144000. No blanket framebuffer hue change.
- Media: two designated live parcels, independent materials for ordinary ads, luma compression for live signal, new commercial marquee. Runtime feed/rect activity recorded, but the new movie's sampled frames do not prove readable live content on the selected panels; visible live composition remains pending, not a passed visual criterion.
- Foreground: far bridge approach and portal in the depth-tested city; local crossing and moving actors still use near shutter geometry. Composite partial coverage in display-linear space against actual battle with localized highlight bloom, HUD above it. Retained the three-position shutter; 153 registered sources in final capture. Added independent adjacent sedan traffic and narrow motorcycle/rider asset with wheel animation; modeled lateral clearance to truck 0.750 m / 0.407 m respectively.
- Tests: verify_cinematic_assembly.py, verify_art_contract.py and verify_reveal_contract.py passed. Final stills include 21 route positions plus news, boss and FX OFF. Original battle, boss and capture cleanup checked. Native recording 48 s / 1440 frames / 1066x600 / 30 fps, 1920 m at 40 m/s, zero recorded route discontinuities. Prepared combat and forced native boss encounter; not a natural full clear. Independent realtime run on RTX 5060 Laptop, GL Compatibility: 2870 frames / 48.00628 s, 59.78 fps, p50 16.643 ms, p95 18.399 ms, p99 19.8 ms, peak 118.126 ms, six frames above 33.3 ms, median draw calls 1275. Peak stalls remain. Exit report lists 18 objects / 9 resources, audio-related; not a leak-free claim. Android not tested.
- Final visual audit: stronger openings and localized gold backlighting, but tower tops still frequently cropped, gold emitter columns can read as panels and green/gold district separation needs refinement. Background composition and live-screen visual acceptance remain partial. No final art sign-off.
- Evidence: D:/Dev/PvZ/_review/midnight_city_reveal_20261213/{stills_1797132261,realtime_1797132283,movie_1797132344}; Desktop PVZ_MidnightCity_Reveal_Preview.mp4, PVZ_MidnightCity_Reveal_Stills.jpg, PVZ_MidnightCity_Reveal_Comparison.jpg, PVZ_MidnightCity_Reveal_{Gold,Green,Media}.png.

## 2026-12-13 — Horizon, corrected rectilinear projection and live media

- Stage 201 remains the original 5x9 battle and interaction coordinates; the continuous 1800m route travels at 40m/s. Layout retains 108 blocks, 120 building parcels, 16 front towers and three front plazas, five distinct landmarks and three skywalks. Added elevated pedestrian concourses with lift cores, new narrow terraced frontage, opaque district separators, a distinct twin-tower civic gateway and two recessed light courts behind the remaining golden monument. The second repeated gold monument and its two light courts are removed. Geometry envelope checks pass; these are not pixel-perfect occlusion tests.
- Corrected a long-standing hybrid projection defect: homogeneous depth was scaled by board_focal/city_focal, then the vertical view coordinate was scaled by that ratio again. Both GPU projection and CPU proxy are corrected so x/y share the same city focal length. Sky ray reconstruction uses the same inverse lens. Base focal 730 / tilt 5.5 degrees; local focal 700..730 / tilt 5.5..6.5. Horizon excursion 9.464 logical px, maximum sampled vertical movement 0.366 px at 30 fps (analytical). 361 curb phases pass; actual native panel positions agree with independent projection within 0.002 logical px. The near camera and city camera remain a depth-continuous hybrid, not a single physical pinhole.
- Lower visible city and transport levels: deep ground projected y=305.61..324.03, formerly behind the curb. Geometry-envelope estimate at the same 72 route phases is front+inner 65.03% (prior 62.33%), landmark mean 6.05% (prior 9.63%), phases with <1% landmark coverage 19. This is deliberately not optimized for continuously visible luminous landmarks. The visibility threshold is <70%; it is not a claim of improved visible area over the previous layout. Actual bridge/ground occlusion remains dependent on the route.
- Material/lighting: 713 authored sources, 225900 actual surface vertices on 24 building instances / 12 indexed model families, same volume resolution and no road field clipping (0/144000). Gold light courts consist of smaller recessed luminous strips instead of full-height continuous panels; blue mid-depth aerosol and directional scattering retain actual light locations. The different districts still share part of the same distant skyline, and gold/green separation remains partial.
- Media: raised the two physical broadcast surfaces with matching backing geometry; primary curved screen and elevated transit screen have their own content roles, visible-band bounds, luminance and supporting frames. Staged native captures verified both actual live viewport images, no vertical stretch, surrounding independent ads. Runtime visible rects (logical): primary (557.722,169.124,306.560,138.356), transit (611.252,162.132,199.497,75.007). The independent geometry check plus optional native report comparison detects the aspect regression (old GPU and CPU both had the same wrong vertical factor). Recorded feed remains intentionally a directed close-up rather than always the full board.
- Road/foreground: one projected mirror buffer replaces the mismatched two-camera reflection blend. The wetness response now favors rough asphalt and localized puddles with reduced wave perturbation, retaining road markings, near cars and motorbikes. Two crossing variants have narrower spans, differentiated roof and rib silhouettes; near three-position physical shutter remains and reconstruction kernel narrows. Stage-local actor light and overhead shadow retained. Strong near occlusions and the broad right-hand roadway still warrant art review.
- Verification: Godot import, verify_cinematic_assembly.py, verify_art_contract.py and verify_reveal_contract.py --capture-report all pass, including FX OFF and restoration, native battle and boss encounter. Final native stills at 23 route positions and 5 selected diagnostics; additional live/ad/source image pairs and native mirror buffer retained. Native movie 48s / 1440 frames / 1066x600 / 30fps, 1920m, zero recorded travel discontinuities, 344 feed frames / 377 screen frames, original battle released. Prepared actors and forced native encounter; no full natural playthrough claim.
- Independent realtime (RTX 5060 Laptop / GL Compatibility, 2133x1200 internal): 2852 frames in 48.022284s, ~59.39fps, p50 15.361ms, p95 29.717ms, p99 32.832ms, max 148.496ms, 26 frames above 33.3ms, median draw calls 1008. Prior p95 18.399ms and peak 118.126ms: despite reduced draw calls, tail latency regressed. The peak occurs near White Duke registration; monitor timing correlates but does not establish root attribution. No performance sign-off. Earlier pre-correction run (420.887ms max) is not the final result. Movie exit lists 28 objects / 13 resources, all listed audio stream/packet/playback objects, not a leak-free claim. Android and long duration play untested.
- Visual audit: corrected geometric proportions, clearer multi-depth silhouettes, visible actual live content and more restrained asphalt highlights. Gold and green can still compete in the same shot; horizontal expressway/board separation persists; some bridges obscure substantial screen area, distant monument tops frequently lie outside HUD-safe view, atmospheric contrast and commercial density remain below final art target. No final art sign-off.
- Evidence: D:/Dev/PvZ/_review/midnight_city_horizon_20261213/{stills_1797138832,realtime_1797138903,movie_1797138965}; Desktop PVZ_MidnightCity_Horizon_Preview.mp4, PVZ_MidnightCity_Horizon_Stills.jpg, PVZ_MidnightCity_Horizon_Comparison.jpg, PVZ_MidnightCity_Horizon_Live_AB.jpg and Gold/Green/Media PNGs.
