## 每日试炼档案与战斗入口，负责原生场景预热和选卡事务。
extends RefCounted
class_name DailyTrialEntry

## 独立试炼大厅。
const LOBBY: String = AdventureToolbarFeatures.DAILY_TRIAL_LOBBY
## 现有战场资源预热路径计算。
const BattleResources = preload("res://scripts/ui/transitions/battle_resource_plan.gd")
## 使用原生场景的连续画面交接。
const Travel = preload("res://scripts/daily_trial/ui/daily_trial_travel.gd")
const DukeEntrance := preload("res://scripts/character/zombie_boss/sky_duke/sky_duke_entry_assets.gd")

## 通过当前档案的正式试炼解锁条件判断入口许可。
static func is_available() -> bool:
	return AdventureToolbarFeatures.can_open_daily_trial()

## 仅限制 [param profile] 当前出战的角色，持有狸狸子不影响查看悬赏或使用其他角色。
static func can_challenge_with_character(profile: AdventureState) -> bool:
	return profile != null and CharacterSkillLoadout.equipped_character(profile.equipment) != &"lilizi"

## 创建绑定当前档案的业务入口。
static func repository() -> DailyTrialRepository:
	if not is_available():
		return null
	return DailyTrialRepository.new(Global.global_game_state, Global.adventure_inventory,
		Global.save_service.is_current_profile_loaded, Global.save_service.save_now)

## [param transition] 是宿主切场器，[param repo] 当前档案仓库，[param data] 已保存的当天快照。
## [param definition] 为真实 Boss。[param replay] 来自暂停的结报，接纳后才清除本局暂停。
static func open_trial(transition: Node, repo: DailyTrialRepository, data: Dictionary, definition: DailyTrialBossDefinition,
		replay: bool = false) -> bool:
	if transition == null or repo == null or data.is_empty() or not data.active.is_empty() or data.offer.is_empty() \
			or definition == null or definition.trial_id != data.offer.boss or definition.revision != data.offer.revision:
		return false
	if not DailyTrialRewards.valid_books(int(data.offer.plant), data.offer.books):
		return false
	var profile: AdventureState = Global.global_game_state.adventure_state # 大厅挑战与结报再战共用本次出战档案。
	if not can_challenge_with_character(profile):
		return false
	var plan: DailyTrialEncounterPlan = DailyTrialEncounterPlan.resolve(definition) # 当前独立遭遇和环境。
	if plan == null:
		return false
	var level: ResourceLevelData = plan.build_level() # 原生无波次关卡。
	if level == null:
		return false
	# 本次卡槽同时受关卡、档案扩容与试炼上限约束。
	level.max_choosed_card_num = mini(DailyTrialBattlePolicy.MAX_SELECTED_CARDS,
		maxi(level.max_choosed_card_num, profile.shop.card_slots))
	level.battle_policy = DailyTrialBattlePolicy.new(plan, repo, data.offer, profile, level.max_choosed_card_num)
	var scene: String = plan.stage.battle_scene if not plan.stage.battle_scene.is_empty() else Global.main_scene_registry.MainScenesMap.get(level.game_sences, "") # 原生场景路径。
	if scene.is_empty():
		return false
	var paths: PackedStringArray = BattleResources.paths(level, plan.phase) # 仅预热本场依赖。
	BattleResources.append_phase_paths(paths, [plan.phase], plan.phase.kind)
	# Android reads these pages synchronously. Use the existing opaque scene transition,
	# not the playable 30-second countdown or the first teleport frame.
	if definition.encounter.boss_type == CharacterRegistry.ZombieBossType.ZB007SkyDuke:
		paths.append_array(DukeEntrance.paths())
	var info: Dictionary = CharacterRegistry.ZombieBossInfo.get(definition.encounter.boss_type, {}) # 角色权威注册表。
	var path: Variant = info.get(CharacterRegistry.ZombieBossInfoAttribute.BossScenes) # Boss 场景路径。
	if not path is String or path.is_empty():
		return false
	if not paths.has(path):
		paths.append(path)
	var origin := Travel.REPORT if replay else Travel.HALL # 接续结报或大厅的实际画面。
	var lead := Travel.REPORT_FOLD_SECONDS if replay and not Global.config_service.optional_rendering_disabled else 0.0 # 预热可在木托合拢时进行。
	return transition.change_scene(scene, _commit.bind(level, replay), paths, lead, true,
		Travel.between(origin, Travel.FIELD))

## [param level] 只在统一切场接纳后提交。[param replay] 接纳时才离开上一局暂停。
static func _commit(level: ResourceLevelData, replay: bool) -> void:
	if replay:
		TreePauseManager.end_tree_pause_clear_all_pause_factors()
	Global.game_para = level
