## 天梯、商店、战斗与滨海城镇之间的统一切场路径。
extends RefCounted
class_name LadderEntry

## 从航海图及任务进入的正式天梯页。
const PAGE_SCENE := "res://scenes/ladder/ladder_page.tscn"
## 仅从天梯独立页进入的正式商店。
const SHOP_SCENE := "res://scenes/ladder/ladder_shop_page.tscn"
## 动态资源路径沿用冒险入场计划。
const BattleResources = preload("res://scripts/ui/transitions/battle_resource_plan.gd")
## 与戴夫对白共用邀请函完成标记。
const Progress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")

## [param state] 听完邀请后有资格进入；已有真实天梯挑战的档案沿用原资格。
static func is_unlocked(state: AdventureState) -> bool:
	return state != null and (state.tutorial_steps.get(Progress.LADDER_INVITATION, false) \
		or state.quests.facts.get("ladder_seen", false) or state.quests.facts.get("ladder_entered", false))

## 航海图和天梯页面共用已加载档案的实时许可。
static func is_available() -> bool:
	return Global.save_service != null and Global.save_service.is_current_profile_loaded() \
		and is_unlocked(Global.global_game_state.adventure_state)

## 构建受当前档案约束的业务仓库；已保存的任务变更通过全局信号通知界面。
static func repository() -> LadderRepository:
	if not is_available():
		return null
	var repo := LadderRepository.new(Global.global_game_state, Global.adventure_inventory,
		Global.save_service.is_current_profile_loaded, Global.save_service.save_now) # 地图面板与战斗共用当前档案的结算入口。
	repo.quest_progress_committed.connect(Global.quests_changed.emit)
	return repo

## 从 [param transition] 所在航海图宿主打开天梯；[param cover_lead_seconds] 用于衔接海图启程。
static func open_page(transition: Node, cover_lead_seconds: float = 0.0, permit: Callable = Callable()) -> bool:
	if not is_available() or transition == null or not transition.is_inside_tree():
		return false
	var source: Node = transition.get_tree().current_scene # 海图和任务都从正式场景进入。
	if not is_instance_valid(source) or source.scene_file_path.is_empty():
		return false
	return transition.change_scene(PAGE_SCENE, Callable(), PackedStringArray(), cover_lead_seconds, true, {}, permit)

## 由天梯 [param transition] 打开商店，携带 [param floor_number] 和 [param show_help]。
static func open_shop(transition: Node, floor_number: int, show_help: bool) -> bool:
	if not is_available() or transition == null or not transition.is_inside_tree():
		return false
	var tree := transition.get_tree() # 导航状态只属于本次切场。
	if tree.current_scene == null or tree.current_scene.scene_file_path != PAGE_SCENE:
		return false
	return transition.change_scene(SHOP_SCENE, _remember_shop_context.bind(tree, floor_number, show_help))

## [param tree] 接纳商店后，通过场景交接信号传递 [param floor_number] 和 [param show_help]。
static func _remember_shop_context(tree: SceneTree, floor_number: int, show_help: bool) -> void:
	tree.scene_changed.connect(_set_shop_context.bind(tree, floor_number, show_help), CONNECT_ONE_SHOT)

## [param tree] 的新商店在揭幕前记住 [param floor_number] 和 [param show_help]。
static func _set_shop_context(tree: SceneTree, floor_number: int, show_help: bool) -> void:
	var shop: Node = tree.current_scene # 只向真实接纳的场景写入导航位置。
	if is_instance_valid(shop) and shop.scene_file_path == SHOP_SCENE:
		shop.set_return_context(floor_number, show_help)

## 从商店的 [param transition] 返回天梯，恢复 [param floor_number] 和 [param show_help]。
static func return_from_shop(transition: Node, floor_number: int, show_help: bool) -> bool:
	return transition.change_scene(PAGE_SCENE, _remember_page_context.bind(
		transition.get_tree(), floor_number, show_help))

## [param transition] 为天梯页切场器，[param number] 为楼层，[param repo] 为当前档案仓库。
static func open_floor(transition: Node, number: int, repo: LadderRepository) -> bool:
	if not is_available() or transition == null or repo == null \
			or Global.global_game_state.adventure_state.cards.is_empty():
		return false
	var state: Dictionary = repo.view() # 不扣次，仅校验可进入。
	if state.is_empty() or int(state.used) >= LadderCheckpoint.DAILY_LIMIT or number > int(state.highest) + 1:
		return false
	var plan: LadderEncounterPlan = LadderEncounterPlan.resolve(number) # 仅当前层加载原生资源。
	if plan == null:
		return false
	var level: ResourceLevelData = plan.build_level()
	if level == null:
		return false
	var profile: AdventureState = Global.global_game_state.adventure_state # 冻结真实档案。
	level.max_choosed_card_num = maxi(level.max_choosed_card_num, profile.shop.card_slots)
	level.battle_policy = LadderBattlePolicy.new(plan, repo, profile, level.max_choosed_card_num)
	var scene: String = plan.stage.battle_scene if not plan.stage.battle_scene.is_empty() else Global.main_scene_registry.MainScenesMap.get(level.game_sences, "")
	if scene.is_empty():
		return false
	var paths: PackedStringArray = BattleResources.paths(level) # 只预热当前敌群、卡组。
	BattleResources.append_phase_paths(paths, [plan.phase], plan.phase.kind)
	for encounter: BossEncounterDefinition in plan.phase.boss_encounters:
		var info: Dictionary = CharacterRegistry.ZombieBossInfo.get(encounter.boss_type, {})
		var path: Variant = info.get(CharacterRegistry.ZombieBossInfoAttribute.BossScenes)
		if path is String and not paths.has(path):
			paths.append(path)
	return transition.change_scene(scene, _commit.bind(level), paths)

## [param level] 只在切场器接纳后成为当前战场参数。
static func _commit(level: ResourceLevelData) -> void:
	Global.game_para = level

## 通过战场的 [param transition] 返回天梯页，成功交接后清理本局状态。
static func return_to_page(transition: Node) -> bool:
	return transition.change_scene(PAGE_SCENE, AdventureSession.commit_map_return.bind(false))

## [param tree] 接纳天梯页后，通过场景交接信号传递 [param floor_number] 和 [param show_help]。
static func _remember_page_context(tree: SceneTree, floor_number: int, show_help: bool) -> void:
	tree.scene_changed.connect(_set_page_context.bind(tree, floor_number, show_help), CONNECT_ONE_SHOT)

## [param tree] 揭幕前还原商店往返时的 [param floor_number] 与 [param show_help]。
static func _set_page_context(tree: SceneTree, floor_number: int, show_help: bool) -> void:
	var page: Node = tree.current_scene # 只使用这一份页面实例。
	if floor_number > 0 and is_instance_valid(page) and page.scene_file_path == PAGE_SCENE:
		page.restore_shop_context(floor_number, show_help)

## 通过 [param transition] 请求返回滨海城镇，返回值表示切场请求是否被接纳。
static func return_to_town(transition: Node) -> bool:
	return transition.change_scene(Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.StartMenu])
