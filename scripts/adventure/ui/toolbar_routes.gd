## 工具栏功能注册与公开窗口入口，资源仍按请求经原加载器构造。
extends "res://scripts/adventure/ui/toolbar_entry_host.gd"

## 普通背包窗口。
const Inventory = "res://scripts/adventure/ui/inventory_window.gd"
## 研究室场景外壳。
const Research = "res://scripts/adventure/ui/research_lab_stage.gd"
## 角色窗口接入同一模态生命周期。
const Player = "res://scripts/adventure/ui/player_window.gd"
## 设置窗口参与工具栏模态互斥。
const Settings = "res://scripts/ui/game_settings_window.gd"
## 任务面板复用工具栏模态窗口入口。
const Quests = "res://scripts/adventure/ui/quest_window.gd"
## 冒险图鉴复用同一模态生命周期，独立于原版图鉴场景。
const Almanac = "res://scripts/adventure/ui/almanac_window.gd"
## 图书馆建筑使用独立书籍面板，复用相同模态生命周期。
const Library = "res://scripts/adventure/ui/library_window.gd"
## 戴夫全屏商店复用建筑入口与统一模态生命周期。
const Shop = "res://scripts/adventure/shop/shop_window.gd"

## 任务导航协调器只在点击前往时构造。
var _quest_navigation: Node

## 注册窗口提供的功能，地图注册由宿主控制器持有。
func _register_windows() -> void:
	register_feature("inventory", Callable(self, "_can_open_inventory"), Callable(self, "_open_inventory"))
	register_feature("research", Callable(self, "can_open_research"), Callable(self, "_open_research"))
	register_feature("quests", Callable(self, "_can_open_quests"), Callable(self, "_open_quests"))
	register_feature("almanac", Callable(self, "_can_open_inventory"), Callable(self, "_open_almanac"))
	register_feature("library", Callable(self, "_can_open_library"), Callable(self, "_open_library"))
	register_feature("player", Callable(self, "_can_open_player"), Callable(self, "_open_player"))
	register_feature("shop", Callable(self, "_can_open_shop"), Callable(self, "_open_shop"))
	register_feature("settings", Callable(self, "_can_open_settings"), _open_settings)

func _can_open_inventory() -> bool:
	return Global.save_service != null and Global.save_service.is_current_profile_loaded() \
		and Global.adventure_inventory != null and Global.global_game_state != null \
		and Global.global_game_state.adventure_state != null

## 首关普通阶段通关前不能打开任务；与灰显图标共用同一个入口条件。
func _can_open_quests() -> bool:
	return _can_open_inventory() and AdventureQuestService.quests_unlocked(Global.global_game_state.adventure_state)

## 背包入口复用统一窗口管理，不自行维护其他窗口的互斥列表。
func _open_inventory() -> void:
	_toggle_modal("inventory", Inventory)

## 研究室解锁与当前加载档案共用权威任务条件。
func can_open_research() -> bool:
	return _can_open_inventory() and AdventureQuestService.feature_unlocked(Global.global_game_state.adventure_state, "research")

## 教学和普通按钮使用同一研究室入口，不绕过宿主与模态校验。
func open_research() -> void:
	request_feature("research")

## 研究室窗口的构造由此唯一指定。
func _open_research() -> void:
	_toggle_modal("research", Research)

## 任务窗口的构造由此唯一指定。
func _open_quests() -> void:
	_toggle_modal("quests", Quests)

## 图鉴按当前已加载档案的发现记录展示，不增加任务或阶级门槛。
func _open_almanac() -> void:
	_toggle_modal("almanac", Almanac)

## 当前档案完成千锤百炼后才允许通过建筑和教学入口打开图书馆。
func _can_open_library() -> bool:
	return _can_open_inventory() and AdventureQuestService.feature_unlocked(Global.global_game_state.adventure_state, "library")

## 图书馆窗口复用统一模态生命周期。
func _open_library() -> void:
	_toggle_modal("library", Library)

## 商店需要当前档案完成开店剧情，且当前不在冒险战斗中。
func _can_open_shop() -> bool:
	return _can_open_player() and AdventureQuestService.feature_unlocked(Global.global_game_state.adventure_state, "shop")

## 主菜单商店建筑进入全屏戴夫页面。
func _open_shop() -> void:
	_toggle_modal("shop", Shop)

## 角色无需独立解锁进度；有效档案且不在冒险战斗时可以访问。
func _can_open_player() -> bool:
	return _can_open_inventory() and not AdventureCombatAccess.owns_combat(Global.game_para)

## 角色窗口的构造由此唯一指定。
func _open_player() -> void:
	_toggle_modal("player", Player)

## 支持工具栏的宿主均可打开设置，无需加载档案。
func _can_open_settings() -> bool:
	return _host_allowed

## 打开、切换或关闭设置，直接调用也经过统一功能入口。
func toggle_settings() -> void:
	request_feature("settings")

## 设置窗口的构造由此唯一指定。
func _open_settings() -> void:
	_toggle_modal("settings", Settings)

## 导航按需创建；Bootstrap 不预载任何目标界面或关卡。
func _quest_router() -> Node:
	if not is_instance_valid(_quest_navigation):
		_quest_navigation = (load("res://scripts/adventure/quests/quest_navigation.gd") as Script).new()
		add_child(_quest_navigation)
	return _quest_navigation

## [param return_path] 必须为现有退出策略即将返回的地图；登记本身不退出战斗。
func resume_quest_after_battle(destination: Dictionary, return_path: String) -> bool:
	return _quest_router().after_battle(destination, return_path)

## 实际退出请求被取消时同步撤销导航。
func cancel_quest_navigation() -> void:
	if is_instance_valid(_quest_navigation):
		_quest_navigation.cancel()
