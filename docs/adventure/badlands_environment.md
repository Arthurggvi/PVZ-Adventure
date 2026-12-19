# 恶地环境接入（2026-12-02）

## 当前边界
- 战场场景：scenes/adventure/badlands_battle.tscn；环境资源：resources/adventure/stages/environments/wonderland_badlands.tres。
- 5 行 11 列均使用独立透视交互多边形。坐标由用户给出的 1774×887 地面图人工测量；地面原点 (-40,117)，等比缩放 0.71。脚点统一距每行底边 17px，右侧出怪 x=1260。
- CanvasLayerSky=-12（1536×768 背景，等比 0.9765625），CanvasLayerBG=-10（地面上部 1774×766），CanvasLayerFG=5（地面底部 1774×121，位于所有种植格下方）。底边从原图 y=766 切出；原图像素无损，未重新生成美术。
- 环境预览独立，不配置正式波次、Boss、掉落或恶地 BGM；不变更注册表、解锁、存档和其他地图。
- 仅在实际进入场景时读取纹理，缺少素材时拒绝无关贴图回退。素材尚未传入 Windows，正式入口保持未注册。

## 资源交付
将 badlands_art.zip 解压到项目根目录，保留 assets/adventure/wonderland/battle/badlands/ 路径（skybox.webp、board.webp、foreground.webp）。
SHA256: 9d8aa1f78c5a05f874f7627924471220f1e90c0e0b3267f4599b0fa5345ebb9f

## 验收
- test_badlands_board.tscn：Godot 4.7.2，55 cells / 5 lanes / errors=[]，exit 0。
- test_badlands_environment.tscn：场景实例化、管理器绑定、分层与底边接缝、前景不覆盖有效种植格；首次测试 layers=-12/-10/5，assets_ready=false，errors=[]，exit 0，仅证明结构正确。
- 导入纹理后以 -- --require-art 执行 test_badlands_environment.tscn，强制校验素材和尺寸；随后运行 badlands_battle.tscn 作图层、植物/僵尸、触控、相机、显存和退出释放的实机检查。
- 未完成：纹理导入、实机预览、正式关卡难度、音乐及入口登记。
## 环境动效加强与 GPU 实测（2026-12-02）
- 首次阵风从第 26 秒提前到第 6 秒，后续仍为 25–45 秒间隔；持续 8–12 秒。风沙锋面从左向右传播。加大沙带尺寸、速度、色差、局部卷动；战斗格沙尘仍位于单位下层，近景沙尘限定底边。
- 保留 43 个固定 MultiMesh 实例；云影移动加快、热浪折射仅天空背景。退出时还原宿主 Sprite 原材质，不改公共资源。
- Godot 4.7.2 OpenGL Compatibility，RTX 5060 Laptop GPU：140 秒模拟 5 次阵风，暂停、恢复、退场、材质还原全部通过。test_badlands_fx exit=0。
- 新增 test_badlands_gpu_visibility：真实 GPU 渲染比较同一时刻开关沙尘的帧像素。中性色测试板内平均 RGB 增量 >8/255 的采样像素占比：平静 8.85%，峰值 20.47%，消退 6.32%；测试通过。此数据不能外推为正式原画实测。
- 实际 Godot Movie Maker 录制 1066×600@30fps，17.03 秒，独立测试板而非正式战场；本地输出 C:/Dev/PvZ/_review/badlands_fx_20261202/gpu_fx_fixture_v2.mp4。
- 正式场景原画仍未传入 Windows，未完成完整战场录制、正式美术验收及移动端性能验证；不以测试板冒充实机战斗。

## 正式接入更新（2026-12-02）
- 贴图已传入 Windows，原始 ZIP SHA256 核验一致；Godot 4.7.2 导入及 --require-art 场景结构测试通过，assets_ready=true，errors=[]。
- 恶地编号 110 已登记，正式波次及阶段校验记录见 badlands_wave_config.txt；不再以历史的未导入/未登记状态为准。
- 专属 BGM、完整实战和移动端渲染性能尚未验收。
