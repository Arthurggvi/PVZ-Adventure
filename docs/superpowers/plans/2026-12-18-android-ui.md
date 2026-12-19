# Android 横屏与触控适配实施计划

实际覆盖与待真机复核的项目见 [Android 整备](../../adventure/android.md#本轮验收范围和边界)。

**目标** 让手机、平板上的城镇、地图、系统窗口、战斗及衍生玩法有可读的文字、可操作的控件和完整画幅。

**架构** 沿用 Godot 4.7.2 的 Window、Control、Theme、CanvasLayer、输入与生命周期通知，Global 提供移动显示服务。能扩展的场景按窗口排版，旧战场保持棋盘投影。接入现有业务入口、ConfigService 和 SceneTransition。

**技术栈** GDScript、Godot GL Compatibility、现有安卓标准模板

**范围** 包含全屏构图、主题美术衔接、字号、手势、生命周期和发行包验证。性能、画质档位和功耗调优留给独立任务。

## Global Constraints

保留桌面布局、原存档、加载器与战斗数值。在指定 D 盘工作区逐项本地提交。按 AGENTS.md 不新增测试，启动相关使用既有隔离清单，预览不使用正式档。

## Review Focus

1. 横向或纵向留边变化时避免棋盘触点与掉落物漂移。
2. 超宽机、挖孔和系统栏变更时给功能区留安全边距。
3. 大字、长描述和输入法弹出时提供换行、滚动或完整阅读入口。
4. 长按、拖动、系统返回键和退后台应释放当前手势，杜绝误购或误触。
5. 异步加载、切档和切场不得遗留窗口、交互锁和其他存档的偏好。

### Task 1: 设备布局与配置
**主要文件** scripts/autoload/global/global.gd、scripts/autoload/global/config_service.gd、scripts/ui/mobile/、export_presets.cfg
- [x] 建立 Global.mobile、安全区、文字与控件比例、触觉开关和配置加载。兼容旧档。
- [x] 让支持扩景的场景调用 use_wide，保留老场景的逻辑宽高，填充剩余画幅。检查切场与窗口变化。
- [x] 按 docs/adventure/startup_loading.md 第五节核对启动与切场。本地提交基础层。

### Task 2: 设置和手机通用控件
**主要文件** scripts/ui/game_settings_window.gd、scripts/ui/mobile/、scripts/start_menu/user.gd
- [x] 让设置使用 Godot 容器分组排版，加入文字、界面、振动及技能位置选项。接入档案选择、软键盘、返回键和暂停恢复。
- [x] 复用现有滚动与 GUI 事件，提供大字全文阅读、长按取消及重要操作反馈。核对控件边界并提交。

### Task 3: 海滨、工具栏、地图
**主要文件** scripts/ui/start_menu/coastal/coastal_menu.gd、scripts/ui/start_menu/building_entry_badge.gd、scripts/adventure/ui/adventure_profile_hud.gd、scripts/adventure/ui/toolbar_view.gd、scripts/adventure/world_map/、scripts/adventure/adventure_destination_picker.gd
- [x] 延续原画且保留点击轮廓、光照和航行动效，扩大存档点击区域及工具栏可读性。
- [x] 地图适配真实窗口宽度与安全区。核对选择器、海图和回城，运行已有导航验收并提交。

### Task 4: 物品与功能窗口
**主要文件** scripts/adventure/ui/ 下 inventory、research、almanac、library、quest、player 相关窗口和 scripts/adventure/shop/
- [x] 背包减少列数，保证分页、拖动和长按行为，详情可读。扩大研究、商店、图鉴及公共窗口的高频文字和触点。
- [x] 局部采用原生滚动和安全布局，保留业务、解锁及教程。核对主界面模态流程并提交。

### Task 5: 战斗与其他玩法
**主要文件** scripts/manager/main_game_manager.gd、scripts/battle/input/、scripts/ui/、scripts/rift/ui/、scripts/home/ui/、scripts/ladder/ui/、scripts/daily_trial/
- [x] 复用战斗输入与技能栏，衔接暂停、选卡、说明与提示。保证战场和 HUD 各自的投影，接入衍生玩法的布局和阅读能力。
- [x] 核对地图到战斗及返回路线，复核点击与退后台边界并提交。

### Task 6: 发行与验收
**主要文件** docs/adventure/android.md、scripts/adventure/player/、tests/adventure/test_threaded_battle_route.gd 和已有的验收场景
- [x] 复跑仓库规定的启动、切场、工具栏与导航用例，检查图形帧。检查本地 Android 工具链并用独立应用身份验证可行的发行路径，禁止覆盖玩家安装。
- [x] 汇总实际覆盖、边界和维护入口并提交交接文档。交付前审阅改动并清理临时产物。
