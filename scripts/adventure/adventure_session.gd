## 冒险会话边界：地区状态存放 AdventureState，资产使用同一库存服务、同一玩家存档。
extends Node
const MAP_SCENE := "res://scenes/adventure/zombie_island.tscn"
const Progress = preload("res://scripts/adventure/island_progress.gd")
const RewardService = preload("res://scripts/adventure/adventure_reward_service.gd")
## 终末真击杀写入原阶段结算的存档事务。
const TutorialProgress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
## 只收集本关动态依赖路径，由统一过渡异步准备，不在会话中读取重型资源。
const BattleResources = preload("res://scripts/ui/transitions/battle_resource_plan.gd")
## 审核材料随原选卡与结算事务保存，不另设全局挑战服务。
const ChallengeAudit = preload("res://scripts/adventure/challenges/adventure_challenge_audit.gd")
## 种子规则只读取全局植物目录。美术在真正有掉落或回执时加载。
const BossSeedRules = preload("res://scripts/adventure/stages/boss_seed_drop_rules.gd")
## 战场和结算共享同一份种袋外观。
const BOSS_SEED_ART := "res://scripts/adventure/ui/boss_seed_presentation.gd"
signal battle_finished(stage_id: int, result: String)
## 当前档案的关卡解锁状态已保存或恢复，地图可刷新现有节点。
signal stage_access_changed
## 关卡全程唯一状态机；每个阶段都有独立的胜利事务。
enum ChallengeState {
	NONE, NORMAL_ACTIVE, NORMAL_SETTLING, NORMAL_COMPLETE,
	NIGHTMARE_ACTIVE, NIGHTMARE_SETTLING, COMPLETE, FAILED,
	NIGHTMARE_COMPLETE, TERMINAL_ACTIVE, TERMINAL_SETTLING
}
var challenge_state: ChallengeState = ChallengeState.NONE
var progress: RefCounted
var active_level: ResourceLevelData
var active_stage: StageDefinition
## 当前阶段的唯一可变身份；类型与波次只能从该资源派生。
var active_phase: StagePhaseDefinition
var active_stage_number: int = 0
## 场景制作入口仍使用相同阶段状态机，但不消费正式钥匙、不写通关与奖励。
var is_stage_preview: bool = false
var active_phase_kind: int:
	get:
		return active_phase.kind if active_phase != null else StagePhaseDefinition.Kind.UNSET
var active_wave_profile: WaveProfile:
	get:
		return active_phase.wave_profile if active_phase != null else null
## 本局已冻结的玩家卡数据；不写玩家存档、不反向修改背包。
var battle_loadout: Array[Dictionary] = []
## 确认出战时冻结的角色效果，普通接噩梦沿用；对外只返回副本。
var _player_effects: PlayerEffects
## 快照所属档案，阻止换档后消费上个玩家的效果。
var _player_state: AdventureState
## 正式入场时锁定的每日双倍资格，跨日和续战沿用，重开时重新扣次。
var _double_battle_rewards := false
## 战斗入场时冻结的角色与学习等级，续战不重新读取档案。
var _character_skills: CharacterSkillLoadout
## 本局 Boss 结果，仅供战后掉落判定；明确区分击败与主动撤退。
var boss_exit_results: Dictionary[StringName, int] = {}
## 存档失败后沿用同一次掉落结果，重试不得重新抽奖。
var pending_reward: Dictionary = {}
## 击败时已抽出的本阶段种子，保存重试使用同一份账本。
var _phase_boss_seeds: Dictionary[String, int] = {}
## 各已保存阶段的种子累计，最终奖杯展示整局奖励。
var _victory_boss_seeds: Dictionary[String, int] = {}
## 与阶段常规掉落独立的随机序列，跨续战保持在同一局。
var _boss_seed_rng := RandomNumberGenerator.new()
## 本局唯一的开局、阶段及结束材料拥有者；离场时与战斗态一起释放。
var _challenge_audit: RefCounted = ChallengeAudit.new()
## 只冻结本局选卡提交期间的离场操作，界面和存档轮询继续运行。
var _confirming_selection := false
## 本局各阶段已落盘的胜利展示物品（保底与事件奖励），在最终奖杯统一展示。
var _victory_display_items: Dictionary = {}
## 领奖后返图失败时的唯一重试窗口，由原战场持有。
var _victory_map_retry: AcceptDialog
## 结算结果显示在返回地图后的提示中。
var notice := ""
var battle_failed := false
var adventure_active := false
var entry_error := ""
var error_message := ""
func _ready() -> void:
	Global.user_manager.signal_users_update.connect(_on_profile_changed)
func _on_profile_changed() -> void:
	progress = null
	if owns_battle(Global.game_para):
		Global.game_para = null
	_clear_active_battle()
	adventure_active = false

## 释放场景身份和本局临时状态，供退出战斗与切换档案共用。
func _clear_active_battle() -> void:
	if is_instance_valid(_victory_map_retry):
		_victory_map_retry.queue_free()
	_victory_map_retry = null
	is_stage_preview = false
	active_level = null
	active_stage = null
	active_phase = null
	active_stage_number = 0
	challenge_state = ChallengeState.NONE
	_reset_battle_attempt()

## 将 [param level] 与 [param stage] 绑定为连续阶段预览；只在正式场景入树时调用。
func prepare_stage_preview(level: ResourceLevelData, stage: StageDefinition) -> void:
	_clear_active_battle()
	_capture_character_skill() # 场景预览沿用当前玩家角色，未登录时保持无技能。
	is_stage_preview = true
	active_level = level
	active_stage = stage.duplicate(true) as StageDefinition
	_activate_phase(AdventureStageCatalog.find_phase(active_stage, StagePhaseDefinition.Kind.NORMAL))
	AdventureBattleEnvironmentAdapter.project_phase(active_level, active_phase)

## 仅释放仍属于 [param level] 的制作预览，不干扰已经接纳的新战斗。
func release_stage_preview(level: ResourceLevelData) -> void:
	if is_stage_preview and owns_battle(level):
		_clear_active_battle()

## 只清理本局快照和结算中间态。历史卡组、库存和关卡进度仍归玩家档案所有。
func _reset_battle_attempt() -> void:
	_phase_boss_seeds.clear()
	_victory_boss_seeds.clear()
	_boss_seed_rng.randomize()
	_challenge_audit = ChallengeAudit.new()
	_confirming_selection = false
	battle_loadout.clear()
	_player_effects = null
	_player_state = null
	_double_battle_rewards = false
	_character_skills = null
	boss_exit_results.clear()
	pending_reward.clear()
	_victory_display_items.clear()
	battle_failed = false

## 从当前已载入档案捕获一次角色技能；游客预览保持空技能，不触碰存档。
func _capture_character_skill() -> void:
	if Global.global_game_state == null or not Global.save_service.is_current_profile_loaded():
		return
	var state: AdventureState = Global.global_game_state.adventure_state # 战斗身份只绑定当前已加载档案。
	if state == null:
		return
	_player_state = state
	_character_skills = CharacterSkillLoadout.capture(state.equipment, state.character_skills)

## 初始化冒险会话的合法身份及首次启程标记，但不执行场景切换。
## 首次启程是持久事务，场景资源失败时允许重试且不重复发奖。
func prepare_adventure() -> bool:
	var scene: Node = get_tree().current_scene
	if not Global.save_service.is_current_profile_loaded():
		progress = null
		adventure_active = false
		entry_error = "请先加载有效玩家档案。"
		return false
	if adventure_active and progress != null and progress.owns_state(Global.global_game_state.adventure_state) \
			and is_instance_valid(scene) and scene.scene_file_path == MAP_SCENE:
		return true
	AdventureStageRegistry.begin_map_visit()
	adventure_active = false
	progress = null
	entry_error = ""
	error_message = ""
	var profile: String = Global.user_manager.curr_user_name
	if profile.is_empty() or not Global.user_manager.all_user_name.has(profile) \
			or not DirAccess.dir_exists_absolute("user://" + profile):
		entry_error = "请先从主菜单左上角创建或选择玩家档案。"
		return false
	progress = Progress.new(Global.global_game_state.adventure_state)
	if not progress.started:
		var before: Dictionary = Global.global_game_state.adventure_state.regions.duplicate(true)
		progress.start()
		if not Global.save_service.save_now():
			Global.global_game_state.adventure_state.regions = before
			progress = null
			entry_error = "无法保存冒险初始化状态。"
			return false
	notice = ""
	return true

func open_adventure() -> bool:
	if not prepare_adventure():
		return false
	if get_tree().current_scene != null and get_tree().current_scene.scene_file_path == MAP_SCENE:
		return true
	return_to_map()
	return true

func is_unlocked(stage_id: int) -> bool:
	if progress == null:
		return false
	return AdventureStageCatalog.is_unlocked(stage_id, Global.global_game_state.adventure_state)
## 新手赠卡只检查持久领取标记；重复播放对话、跳过均不重复发放。
## 新手赠卡统一事务：两卡、UID游标、卡组和领取标记一起成功或一起回滚。
func grant_starter_cards() -> bool:
	var state: AdventureState = Global.global_game_state.adventure_state
	var inventory: AdventureInventoryService = Global.adventure_inventory
	if progress == null or not progress.started or not progress.owns_state(state) \
			or not Global.save_service.is_current_profile_loaded() or inventory == null or not inventory.owns_state(state):
		error_message = "冒险档案尚未就绪，请重新进入。"
		return false
	if state.claimed_rewards.get("intro_starter_cards", false):
		return true
	var old_next_id: int = state.next_card_id
	var old_deck: Array[String] = state.selected_card_uids.duplicate()
	var old_discoveries: Dictionary = state.almanac_discoveries.duplicate() # 初始赠卡失败时连同首次收录一起恢复。
	var had_claim: bool = state.claimed_rewards.has("intro_starter_cards")
	var previous_claim: bool = state.claimed_rewards.get("intro_starter_cards", false)
	var sunflower: String = inventory.add_card(CharacterRegistry.PlantType.P002SunFlower)
	var peashooter: String = inventory.add_card(CharacterRegistry.PlantType.P001PeaShooterSingle)
	if not sunflower.is_empty() and not peashooter.is_empty():
		if state.selected_card_uids.is_empty():
			state.selected_card_uids = [sunflower, peashooter]
		state.claimed_rewards["intro_starter_cards"] = true
		if Global.save_service.save_now():
			error_message = ""
			return true
	if not sunflower.is_empty():
		inventory.remove_card(sunflower)
	if not peashooter.is_empty():
		inventory.remove_card(peashooter)
	state.next_card_id = old_next_id
	state.selected_card_uids = old_deck
	state.almanac_discoveries.assign(old_discoveries)
	if had_claim:
		state.claimed_rewards["intro_starter_cards"] = previous_claim
	else:
		state.claimed_rewards.erase("intro_starter_cards")
	error_message = "初始卡牌领取失败，状态已回滚，可重试。"
	return false

func complete_intro() -> bool:
	if not grant_starter_cards():
		return false
	var state: AdventureState = Global.global_game_state.adventure_state
	var before: Dictionary = state.regions.duplicate(true)
	if not progress.complete_intro():
		return false
	if not Global.save_service.save_now():
		state.regions = before
		error_message = "无法保存引导进度。"
		return false
	error_message = ""
	return true
## 冒险战斗强制僵尸预览与可交互 UID 选卡；玩家确认时才冻结战斗快照。
func enter_lawn() -> void:
	enter_stage(1, StagePhaseDefinition.Kind.NORMAL)
## 统一配置入口；场景、卡槽、波次种类均由已验证的 StageDefinition 生成。
func enter_stage(stage_number: int, phase_kind: int = StagePhaseDefinition.Kind.NORMAL,
		transition: Node = null) -> bool:
	var stage_region: String = AdventureStageRegistry.region_for(AdventureStageRegistry.stage_id(stage_number)) # 新手引导只约束僵尸岛的入口。
	var state: AdventureState = Global.global_game_state.adventure_state
	if not Global.save_service.is_current_profile_loaded() or progress == null or not progress.owns_state(state) \
			or (stage_region == AdventureStageRegistry.REGION_ID and not progress.intro_completed):
		error_message = "当前冒险档案或首段引导尚未就绪。"
		return false
	if phase_kind != StagePhaseDefinition.Kind.NORMAL:
		error_message = "只能从普通阶段进入；噩梦在本次普通阶段完成后续战。"
		return false
	var source: Node = get_tree().current_scene
	var guard := Callable()
	var story_policy: Script = load("res://scripts/adventure/quests/quest_onboarding_service.gd")
	error_message = story_policy.battle_entry_error(state, source.scene_file_path if is_instance_valid(source) else "", stage_region)
	if not error_message.is_empty():
		return false
	if is_instance_valid(source):
		var permit: RefCounted = (load("res://scripts/adventure/tutorial/journey_route_permit.gd") as Script).new(source)
		# 闭包持有本次许可直至提交或取消，不借用未来会话的状态。
		guard = permit.guard_for("", stage_number)
		if not guard.call():
			error_message = "当前剧情或关卡权限已变化。"
			return false
	var stage: StageDefinition = AdventureStageRegistry.resolve_for_entry(stage_number) # 本次点击唯一解析结果，校验和构建共用。
	error_message = AdventureStageCatalog.entry_error_for_stage(
		stage_number, stage, phase_kind, Global.global_game_state.adventure_state, Global.adventure_inventory)
	if not error_message.is_empty():
		return false
	var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, phase_kind) # 首次进入从普通阶段开始。
	return _start_battle_attempt(stage_number, stage, phase, transition, guard)

## 重开 [param level] 所属的当前阶段；噩梦继续使用已经取得的本阶段进入资格。
func restart_battle(level: ResourceLevelData) -> bool:
	if _confirming_selection:
		error_message = "选卡正在保存，请稍候。"
		return false
	if not owns_battle(level):
		error_message = "当前关卡不属于冒险会话。"
		return false
	return _start_battle_attempt(active_stage_number, active_stage, active_phase)

## 以 [param stage_number]、[param stage] 和 [param phase] 创建一局全新的战斗。
## 切场失败时保留原会话；成功后在新场景入树前发布本局参数。
func _start_battle_attempt(stage_number: int, stage: StageDefinition, phase: StagePhaseDefinition,
		transition: Node = null, guard: Callable = Callable()) -> bool:
	var level: ResourceLevelData = AdventureBattleEnvironmentAdapter.build(stage, phase)
	if level == null:
		error_message = "无法从本局环境及阶段配置构建战斗。"
		return false
	level.max_choosed_card_num = maxi(stage.max_selected_cards,
		Global.global_game_state.adventure_state.shop.card_slots)
	var scene_path: String = Global.main_scene_registry.MainScenesMap.get(level.game_sences, "")
	if not stage.battle_scene.is_empty():
		scene_path = stage.battle_scene
	if transition == null and is_instance_valid(get_tree().current_scene):
		transition = get_tree().current_scene.get_node_or_null("SceneTransition")
	if scene_path.is_empty():
		error_message = "关卡场景未注册。"
		return false
	if transition != null:
		# 战场只由统一过渡加载，SceneTree 接受资源后才发布本局快照。
		var paths := BattleResources.paths(level, phase) # 当前选卡和敌群准备沿用本阶段的实际参数。
		BattleResources.append_phase_paths(paths, stage.phases, phase.kind)
		AdventureStageRegistry.append_phase_music(paths, stage)
		if not transition.change_scene(scene_path,
				_commit_battle_entry.bind(stage_number, stage, phase, level), paths, 0.0, true, {}, guard):
			error_message = "战斗场景加载请求未被接受。"
			return false
		return true
	if not guard.is_null() and (not guard.is_valid() or guard.call() != true):
		return false
	if get_tree().change_scene_to_file(scene_path) != OK:
		error_message = "关卡场景加载失败。"
		return false
	_commit_battle_entry(stage_number, stage, phase, level)
	return true

## 目标战场入树前提交已接纳的 [param stage_number] 和 [param stage]。
## [param phase] 是本局起始阶段，只有新的 [param level] 扣次，选卡时退出也不返还。
func _commit_battle_entry(stage_number: int, stage: StageDefinition,
		phase: StagePhaseDefinition, level: ResourceLevelData) -> void:
	AdventureStageRegistry.bind_phase_music(stage)
	_reset_battle_attempt()
	_capture_character_skill() # 进入战场前冻结时装能力，无需等待玩家选卡。
	is_stage_preview = false
	active_stage_number = stage_number
	active_stage = stage
	active_level = level
	_activate_phase(phase)
	Global.game_para = active_level
	error_message = ""
	_reset_battle_controls()
	if _player_state != null and progress != null and progress.owns_state(_player_state):
		_double_battle_rewards = AdventureQuestService.consume_daily_double_battle(_player_state, AdventureQuestService.today())
		if _double_battle_rewards:
			Global.save_service.mark_dirty()
			Global.quests_changed.emit()

## 核对 [param attempt]、[param level]、[param phase] 仍对应本次选卡，防止退出、重开或续战后接收旧回调。
func _still_choosing(attempt: RefCounted, level: ResourceLevelData, phase: StagePhaseDefinition) -> bool:
	return attempt == _challenge_audit and owns_battle(level) and Global.game_para == level \
		and active_phase == phase and battle_loadout.is_empty() and is_instance_valid(Global.main_game) \
		and not Global.main_game.is_queued_for_deletion() and Global.main_game.game_para == level \
		and Global.main_game.main_game_progress in [MainGameManager.E_MainGameProgress.CHOOSE_CARD,
			MainGameManager.E_MainGameProgress.RE_CHOOSE_CARD]

## 暂停菜单在点击时和按钮动画结束时都检查本局是否仍在提交选卡。
func is_confirming_selection() -> bool:
	return _confirming_selection

## 从权威库存核对 [param cards]，等待卡组和开局材料正式提交，仍在原局才安装出战配方并返回 true。
func confirm_selected_cards(cards: Array[Card]) -> bool:
	if not owns_battle(Global.game_para) or active_stage == null or active_phase == null or not battle_loadout.is_empty():
		return false
	if _confirming_selection or TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.Menu):
		return false
	var attempt := _challenge_audit # 换局后旧协程不能解锁下一次提交。
	var current: Callable = _still_choosing.bind(attempt, active_level, active_phase) # 同一关重开也会更换审计实例。
	if not current.call():
		return false
	var transition: Node = Global.main_game.get_node_or_null("SceneTransition") # 离场先被接纳时，不再创建开局材料。
	if transition != null and transition.busy:
		return false
	var inventory: AdventureInventoryService = Global.adventure_inventory # 权威库存决定真实卡片身份。
	var selection: Dictionary = AdventureBattleAdapter.selection_for(cards, inventory, active_level.max_choosed_card_num) # 统一原生选卡契约。
	if selection.is_empty():
		return false
	var state: AdventureState = Global.global_game_state.adventure_state # 只允许本次选择所属的玩家提交。
	var chosen: Array[Card] = cards.duplicate() # 固定节点顺序，不把界面数组交给后台。
	_confirming_selection = true
	var committed: bool = await attempt.begin_selection(state, active_stage, active_phase, selection, current) # 拒绝和写入失败也要恢复原菜单。
	if attempt != _challenge_audit:
		return false
	_confirming_selection = false
	if not committed or cards != chosen:
		return false
	for card: Card in chosen: # 面板或槽位若被撤销，不再向旧节点安装配方。
		if not is_instance_valid(card) or card.is_queued_for_deletion():
			return false
	var profiles: Array[PlantSpawnProfile] = selection.profiles # 与核验快照同序的种植配方。
	battle_loadout = selection.snapshots
	_player_effects = PlayerEffects.resolve(state.equipment)
	_player_effects.double_battle_rewards = _double_battle_rewards and _player_state == state
	_player_state = state
	for index: int in chosen.size(): # 只安装本次完成提交的卡片。
		chosen[index].plant_spawn_profile = profiles[index]
	return true
## 重新核验本局冻结卡组的占槽预算；损坏或重复身份返回 -1，不能消费续战钥匙。
func _frozen_loadout_slot_count() -> int:
	var occupied_slots: int = 0 # 真实卡片数可以大于关卡普通槽预算。
	var seen: Dictionary[String, bool] = {} # 免槽也不能复制同一 UID。
	for build: Dictionary in battle_loadout: # 所有配方仍来自开战时的只读快照。
		var profile: PlantSpawnProfile = AdventureBattleAdapter.profile_for(build) # 使用同一合法分支入口。
		var uid: String = str(build.get("uid", "")) # 完整身份不能在续战时丢失。
		if profile == null or seen.has(uid):
			return -1
		seen[uid] = true
		occupied_slots += profile.selection_slot_cost()
	return occupied_slots

## 仅供原版预选卡槽获取对应序号的冻结身份；普通模式不走此入口。
func get_prechosen_battle_data(slot_index: int, reference: ResourceCardReference) -> Dictionary:
	var context: AdventureCombatContext = AdventureCombatAccess.mode_context(Global.game_para) # 独立模式只提供本局卡快照。
	if context != null:
		return context.prechosen(slot_index, reference)
	if active_level == null:
		return {}
	return AdventureBattleAdapter.binding_at(battle_loadout, slot_index, reference)
func owns_battle(level: ResourceLevelData) -> bool:
	return active_level != null and active_level == level

## [param level] 的僵王管理器已经验证真实击败。返回本次种子的物种、品质，零向量表示无掉落。
func roll_boss_seed(level: ResourceLevelData) -> Vector2i:
	if is_stage_preview or not owns_battle(level) or _player_state == null \
			or Global.global_game_state == null or _player_state != Global.global_game_state.adventure_state \
			or challenge_state not in [ChallengeState.NORMAL_ACTIVE, ChallengeState.NIGHTMARE_ACTIVE, ChallengeState.TERMINAL_ACTIVE]:
		return Vector2i.ZERO
	var pool := BossSeedRules.plant_pool() # 所有关卡共用可播种物种，金盏花另行判定。
	var seed := BossSeedRules.roll(pool, _boss_seed_rng) # 抽取与落盘分离，之后只重试保存。
	if seed != Vector2i.ZERO:
		var key := HomePlantingRules.seed_key(seed.x, seed.y) # 胜利后直接写入家园种子库存。
		_phase_boss_seeds[key] = _phase_boss_seeds.get(key, 0) + 1
	return seed

## 从 [param origin] 在战斗掉落层 [param parent] 表现已经抽出的 [param seed]。
func show_boss_seed_drop(parent: Node2D, origin: Vector2, seed: Vector2i) -> void:
	var art := load(BOSS_SEED_ART) as GDScript # 展示无需访问主档或重新抽奖。
	if art != null:
		art.show_drop(parent, origin, seed.x, seed.y)

## 在 [param battle] 的结算界面接替地面种荚。[param stage_only] 只展示本次续战阶段，否则展示整局累计。
## [param trophy] 为需要留出点击区域的奖杯按钮。无入库记录时返回空，不创建预览。
func show_boss_seed_reward(battle: MainGameManager, stage_only := false, trophy: BaseButton = null) -> Control:
	var stock := _phase_boss_seeds if stage_only else _victory_boss_seeds # 读取成功提交后的种子，不再次结算。
	if stock.is_empty():
		return null
	var art := load(BOSS_SEED_ART) as GDScript # 复用战场种荚，避免同一份奖励同时停留在两处。
	if art == null:
		return null
	art.retire_drops(battle)
	return art.show_victory(battle.canvas_layer_ui, HomePlantingRules.seed_rows(stock), trophy)

## 返回 [param level] 对应的本局角色技能快照；跨场景、换档或尚未开战均返回空。
func character_skill_loadout_for(level: ResourceLevelData) -> CharacterSkillLoadout:
	var context: AdventureCombatContext = AdventureCombatAccess.mode_context(level) # 兼容原生技能读取者，不接管独立会话。
	if context != null:
		return context.skills()
	if not owns_battle(level) or _player_state == null or Global.global_game_state == null \
			or _player_state != Global.global_game_state.adventure_state:
		return null
	return _character_skills

## 返回 [param level] 的角色效果和本局双倍资格；非本局或跨档返回中性效果。
func player_effects_for(level: ResourceLevelData) -> PlayerEffects:
	var context: AdventureCombatContext = AdventureCombatAccess.mode_context(level) # 独立模式冻结装备而不写主线。
	var effects: PlayerEffects # 取当前有效装备副本，不污染冻结快照。
	if context != null:
		effects = context.effects()
	elif not owns_battle(level) or _player_effects == null or _player_state != Global.global_game_state.adventure_state:
		return PlayerEffects.new()
	else:
		effects = _player_effects.copy()
	var skills: CharacterSkillLoadout = character_skill_loadout_for(level) # 场内和胜利奖励共用角色倍率。
	if skills != null:
		effects.drop_chance_multiplier *= 1.0 + skills.persistent_value(CharacterSkillRoster.Effect.ITEM_DROP_CHANCE) / 100.0
	return effects

func get_active_wave_profile(level: ResourceLevelData) -> WaveProfile:
	var phase: StagePhaseDefinition = get_active_phase(level) # 统一阶段查询也支持无波次独立模式。
	return phase.wave_profile if phase != null else null

func get_active_phase(level: ResourceLevelData) -> StagePhaseDefinition:
	if level == null:
		return null
	if level.battle_policy != null:
		var context: AdventureCombatContext = AdventureCombatAccess.mode_context(level) # 独立模式按实际策略提供当前阶段。
		if context != null:
			return context.phase
	return active_phase if active_level == level else null # 普通战场实时比较同一会话的资源身份。

## 波次阶段必须清完末波与遭遇；无波次的终末阶段只要求击败博士。
## 历史通关记录与当前能否完成战斗无关。
func can_accept_victory() -> bool:
	return victory_blocker() == &""

## 返回当前阻止胜利的首个条件；空值表示可以结算。判胜与遭遇日志读同一入口。
func victory_blocker() -> StringName:
	if challenge_state not in [ChallengeState.NORMAL_ACTIVE, ChallengeState.NIGHTMARE_ACTIVE, ChallengeState.TERMINAL_ACTIVE]:
		return &"phase_inactive"
	var runtime: AdventureBattleRuntime = _active_runtime() # 当前阶段拥有的战斗实例。
	if runtime == null:
		return &"runtime_missing"
	if runtime.has_pending_bosses():
		return &"encounter_pending"
	if runtime.zombies.has_pending_fungal_rebirth():
		return &"fungal_rebirth_pending"
	for encounter: BossEncounterDefinition in active_phase.boss_encounters: # 撤退只满足无需击败的遭遇。
		if not boss_exit_results.has(encounter.encounter_id):
			return &"encounter_result_missing"
		if encounter.require_defeat and boss_exit_results[encounter.encounter_id] != StageEventDefinition.BossExitReason.DEFEATED:
			return &"encounter_not_defeated"
	if active_phase_kind == StagePhaseDefinition.Kind.TERMINAL:
		return &""
	if runtime.waves.curr_wave != runtime.waves.max_wave - 1 or not runtime.zombies.is_end_wave:
		return &"waves_remaining"
	if runtime.zombies.curr_zombie_num != 0:
		return &"enemies_remaining"
	if runtime.has_pending_bonus_spawns():
		return &"bonus_spawns_pending"
	return &""

## 判断普通完成后是否可询问续战；只依赖当前持有钥匙，无首通要求。
func can_offer_nightmare() -> bool:
	if is_stage_preview:
		return challenge_state == ChallengeState.NORMAL_COMPLETE and AdventureStageCatalog.find_phase(active_stage, StagePhaseDefinition.Kind.NIGHTMARE) != null
	return challenge_state == ChallengeState.NORMAL_COMPLETE and \
		AdventureStageCatalog.continuation_error(active_stage, Global.adventure_inventory).is_empty()

## 噩梦结算落盘后，持有下半钥匙才可选择续战；没有终末阶段的关卡直接完成。
func can_offer_terminal() -> bool:
	if is_stage_preview:
		return challenge_state == ChallengeState.NIGHTMARE_COMPLETE and AdventureStageCatalog.find_phase(active_stage, StagePhaseDefinition.Kind.TERMINAL) != null
	return challenge_state == ChallengeState.NIGHTMARE_COMPLETE and active_stage != null \
		and not active_stage.terminal_key_id.is_empty() \
		and Global.adventure_inventory.get_item_count(str(active_stage.terminal_key_id)) >= 1

## 用户拒绝续战，或没有对应钥匙：已经保存的阶段结算成为整局结算。
func complete_checkpoint_challenge() -> bool:
	if challenge_state not in [ChallengeState.NORMAL_COMPLETE, ChallengeState.NIGHTMARE_COMPLETE]:
		return false
	challenge_state = ChallengeState.COMPLETE
	_publish_battle_victory()
	return true

## 只在整局首次进入完成态时上报胜场。中途检查点已发放阶段奖励，继续挑战后仍以最终胜负为准。
func _publish_battle_victory() -> void:
	if not is_stage_preview and _player_state != null and _player_state == Global.global_game_state.adventure_state:
		Global.record_quest_event("adventure_battle_won", str(active_stage.stage_id))
	battle_finished.emit(active_stage_number, "victory")

## 继续噩梦时重新检查即时库存；钥匙消费和玩家存档必须原子提交。
## 新阶段沿用本局战场与卡组，阶段奖励、Boss 和事件状态重新开始。
func begin_nightmare() -> bool:
	if not can_offer_nightmare():
		error_message = "当前没有可用的噩梦钥匙。"
		return false
	var nightmare: StagePhaseDefinition = AdventureStageCatalog.find_phase(
		active_stage, StagePhaseDefinition.Kind.NIGHTMARE)
	return _begin_followup(nightmare, active_stage.nightmare_key_id, active_stage.nightmare_key_count,
		active_stage.nightmare_key_use == StageDefinition.KeyUse.CONSUME)

## 消耗下半钥匙进入终末阶段，复用相同的存档事务。
func begin_terminal() -> bool:
	if not can_offer_terminal():
		error_message = "当前没有可用的终末钥匙。"
		return false
	var terminal: StagePhaseDefinition = AdventureStageCatalog.find_phase(
		active_stage, StagePhaseDefinition.Kind.TERMINAL) # 已预检的第三阶段快照。
	return _begin_followup(terminal, active_stage.terminal_key_id, 1, true)

## 校验冻结卡组；按 [param key_id]、[param key_count] 和 [param consume] 完成钥匙事务，再进入 [param phase]。
func _begin_followup(phase: StagePhaseDefinition, key_id: StringName, key_count: int, consume: bool) -> bool:
	if is_stage_preview:
		if phase == null or active_level == null:
			return false
		_activate_phase(phase)
		error_message = ""
		return true
	var occupied_slots: int = _frozen_loadout_slot_count() # 续战沿用本局冻结配方，不重读已变化的库存。
	if phase == null or occupied_slots < 0 \
			or active_level == null or not CardSlotRules.can_start(active_level.max_choosed_card_num, battle_loadout.size(), occupied_slots):
		error_message = "下一阶段与当前卡组不兼容。"
		return false
	if consume:
		var key: String = str(key_id) # 库存的钥匙 ID 使用 String。
		if not Global.adventure_inventory.consume_item(key, key_count):
			error_message = "续战钥匙不足。"
			return false
	var state: AdventureState = Global.global_game_state.adventure_state # 钥匙和下阶段材料同一次提交。
	if not _challenge_audit.begin(state, active_stage, phase, battle_loadout):
		if consume:
			Global.adventure_inventory.add_item(str(key_id), key_count)
		error_message = "无法保存续战状态，阶段未切换。"
		return false
	_activate_phase(phase)
	error_message = ""
	return true

## 切换到 [param phase]，清除前一阶段的 Boss 与奖励中间态。
func _activate_phase(phase: StagePhaseDefinition) -> void:
	_phase_boss_seeds.clear()
	active_phase = phase
	boss_exit_results.clear()
	pending_reward.clear()
	match phase.kind:
		StagePhaseDefinition.Kind.NORMAL:
			challenge_state = ChallengeState.NORMAL_ACTIVE
		StagePhaseDefinition.Kind.NIGHTMARE:
			challenge_state = ChallengeState.NIGHTMARE_ACTIVE
		StagePhaseDefinition.Kind.TERMINAL:
			challenge_state = ChallengeState.TERMINAL_ACTIVE

## 权威胜利事务：战斗胜利被接受时执行，独立于奖杯 UI 和玩家是否点击。
## [param skip_combat_checks] 仅供已接受的一键通关及其重试跳过清场；奖励依然读取真实 Boss 击杀记录。
func settle_victory(skip_combat_checks: bool = false) -> bool:
	if challenge_state in [ChallengeState.NORMAL_COMPLETE, ChallengeState.NIGHTMARE_COMPLETE, ChallengeState.COMPLETE]:
		return true
	if is_stage_preview:
		if battle_failed or (not skip_combat_checks and not can_accept_victory()):
			return false
		var runtime: AdventureBattleRuntime = _active_runtime() # 关闭同一套阶段事件和技能运行时。
		if runtime != null:
			runtime.finish_battle(true)
		match active_phase_kind:
			StagePhaseDefinition.Kind.NORMAL:
				challenge_state = ChallengeState.NORMAL_COMPLETE
			StagePhaseDefinition.Kind.NIGHTMARE:
				challenge_state = ChallengeState.NIGHTMARE_COMPLETE
			StagePhaseDefinition.Kind.TERMINAL:
				challenge_state = ChallengeState.COMPLETE
		return true
	if active_level == null or battle_failed or progress == null or active_stage == null or active_phase == null:
		return false
	if challenge_state in [ChallengeState.NORMAL_ACTIVE, ChallengeState.NIGHTMARE_ACTIVE, ChallengeState.TERMINAL_ACTIVE]:
		if not skip_combat_checks and not can_accept_victory():
			error_message = "当前阶段尚未真正清场，禁止提前结算。"
			return false
		match active_phase_kind:
			StagePhaseDefinition.Kind.NORMAL:
				challenge_state = ChallengeState.NORMAL_SETTLING
			StagePhaseDefinition.Kind.NIGHTMARE:
				challenge_state = ChallengeState.NIGHTMARE_SETTLING
			StagePhaseDefinition.Kind.TERMINAL:
				challenge_state = ChallengeState.TERMINAL_SETTLING
	elif challenge_state not in [ChallengeState.NORMAL_SETTLING, ChallengeState.NIGHTMARE_SETTLING, ChallengeState.TERMINAL_SETTLING]:
		return false
	var stage: StageDefinition = active_stage
	var phase: StagePhaseDefinition = active_phase
	var runtime: AdventureBattleRuntime = _active_runtime()
	var defeated_boss := false
	var loot_table: DropTable = phase.drop_table
	for encounter: BossEncounterDefinition in phase.boss_encounters: # 修改器也只根据真实结果发放击杀奖励。
		if boss_exit_results.get(encounter.encounter_id) == StageEventDefinition.BossExitReason.DEFEATED:
			defeated_boss = true
	# 噩梦遭遇全数撤退才回退到普通掉落表。
	if active_phase_kind == StagePhaseDefinition.Kind.NIGHTMARE and not phase.boss_encounters.is_empty() and not defeated_boss:
		var normal: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL) # 普通掉落快照。
		if normal == null:
			return false
		loot_table = normal.drop_table
	if runtime != null:
		runtime.finish_battle(true)
	var state: AdventureState = Global.global_game_state.adventure_state
	if pending_reward.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var event_items: Dictionary = runtime.requested_items if runtime != null else {}
		pending_reward = RewardService.prepare(phase, loot_table, state.claimed_rewards,
			defeated_boss, rng, player_effects_for(active_level), event_items)
	if not pending_reward.get("ok", false):
		error_message = "关卡奖励配置无效，未结算。"
		return false
	var before_items: Dictionary = state.items.duplicate(true)
	var before_claims: Dictionary = state.claimed_rewards.duplicate(true)
	var before_regions: Dictionary = state.regions.duplicate(true)
	var before_coin: int = Global.global_game_state.coin_value
	var reward_items: Dictionary = pending_reward["items"]
	var phase_claim_id: String = RewardService.first_clear_claim_id(phase) # 当前阶段在存档中的稳定领取 ID。
	var claim_id: String = str(pending_reward["claim_id"]) # 非空表示这次结算首次取得奖励资格。
	var first_clear_coins: Dictionary = pending_reward["first_clear_coins"] # 新取得的钱堆，尚未生成实体。
	if claim_id.is_empty():
		first_clear_coins = RewardService.pending_first_clear_coins(state, phase_claim_id)
	# 一键通关直接返回地图，只有这条路径在结算事务内兑现当前阶段的钱堆。
	var reward_coin: int = RewardService.first_clear_coin_total(first_clear_coins) if skip_combat_checks else 0
	if not RewardService.apply(reward_items, reward_coin,
			state, Global.adventure_inventory, Global.global_game_state):
		_restore_reward_snapshot(before_items, before_claims, before_regions, before_coin)
		error_message = "奖励入账失败，请检查库存容量。"
		return false
	# 在写入通关事实前记录事件，避免同一次事件计入刚解锁的后继任务。
	var before_quests: Dictionary = state.quests.to_dict() # 通关存档失败时随奖励一起回滚任务。
	# 结算重试复用同一阶段的种植记录。
	var played_plants: PackedInt32Array = runtime.played_plant_types if runtime != null else PackedInt32Array()
	var quest_day: String = AdventureQuestService.today() # 通关事件与后续前置同步使用同一周期。
	AdventureQuestService.record_event(state, "stage_cleared", "%s/%s" % [stage.stage_id,
		AdventureStageCatalog.phase_slug(active_phase_kind)], quest_day, played_plants)
	if not claim_id.is_empty():
		state.claimed_rewards[claim_id] = true
		if not skip_combat_checks:
			RewardService.set_pending_first_clear_coins(state, claim_id, first_clear_coins)
	if skip_combat_checks and not first_clear_coins.is_empty():
		RewardService.set_pending_first_clear_coins(state, phase_claim_id, {})
	if active_stage_number == 1 and active_phase_kind == StagePhaseDefinition.Kind.NORMAL and not progress.record_victory():
		_restore_reward_snapshot(before_items, before_claims, before_regions, before_coin)
		error_message = "草坪胜利进度无法更新。"
		state.quests = AdventureQuestState.from_dict(before_quests)
		return false
	if stage.stage_id == AdventureStageRegistry.EDGAR_TEMPLE_ID and active_phase_kind == StagePhaseDefinition.Kind.TERMINAL:
		var island: Dictionary = state.regions.get(AdventureStageRegistry.REGION_ID, {}).duplicate(true) # 随结算失败一起回滚。
		island[TutorialProgress.DOCTOR_DEFEATED] = TutorialProgress.temple_doctor_defeated(state) \
			or boss_exit_results.get(AdventureStageRegistry.EDGAR_DOCTOR_ID) == StageEventDefinition.BossExitReason.DEFEATED
		state.regions[AdventureStageRegistry.REGION_ID] = island
	AdventureStageCatalog.mark_cleared(state, stage.stage_id, active_phase_kind)
	AdventureQuestService.synchronize(state, quest_day)
	if runtime != null and not runtime.pending_region_flags.is_empty():
		var region_id: String = AdventureStageRegistry.region_for(stage.stage_id) # 阶段事件归属关卡地区。
		var region: Dictionary = state.regions.get(region_id, {}).duplicate(true)
		var flags: Dictionary = region.get("event_flags", {}).duplicate(true)
		for flag_id: StringName in runtime.pending_region_flags:
			flags[str(flag_id)] = runtime.pending_region_flags[flag_id]
		region["event_flags"] = flags
		state.regions[region_id] = region
	var don_loadout: CharacterSkillLoadout = character_skill_loadout_for(active_level) if not skip_combat_checks else null
	var don_before: Dictionary = DonVictoryProgress.snapshot(state,don_loadout)
	var don_upgrade: Dictionary = {}
	if DonVictoryProgress.eligible(don_loadout):
		if not pending_reward.has("don_upgrade_seed"):
			pending_reward["don_upgrade_seed"] = randi()
		don_upgrade = DonVictoryProgress.record(state, don_loadout, int(pending_reward.don_upgrade_seed))
	var persist := Callable(_challenge_audit, &"save_result").bind(state, "victory", "battle.quick_win" if skip_combat_checks else "") # 家园种子进入原关卡保存。
	if not _save_victory_with_seeds(persist):
		DonVictoryProgress.restore(state,don_before)
		_restore_reward_snapshot(before_items, before_claims, before_regions, before_coin)
		error_message = "奖励或通关记录保存失败，可重试相同掉落。"
		state.quests = AdventureQuestState.from_dict(before_quests)
		return false
	for key: String in _phase_boss_seeds: # 同阶段完成后不会再次计入，续战只清除本阶段账本。
		_victory_boss_seeds[key] = _victory_boss_seeds.get(key, 0) + _phase_boss_seeds[key]
	if not skip_combat_checks:
		var display_items: Dictionary = pending_reward["display_items"] # 仅在事务落盘成功后移交展示份数。
		for item_id: String in display_items: # 连续阶段同种道具合并展示，不参与再次入账。
			_victory_display_items[item_id] = int(_victory_display_items.get(item_id, 0)) + int(display_items[item_id])
	Global.quests_changed.emit()
	error_message = ""
	var phase_name: String # 结算提示中的阶段名称。
	match active_phase_kind:
		StagePhaseDefinition.Kind.NORMAL:
			challenge_state = ChallengeState.NORMAL_COMPLETE
			phase_name = "普通"
		StagePhaseDefinition.Kind.NIGHTMARE:
			challenge_state = ChallengeState.NIGHTMARE_COMPLETE if not stage.terminal_key_id.is_empty() else ChallengeState.COMPLETE
			phase_name = "噩梦"
		StagePhaseDefinition.Kind.TERMINAL:
			challenge_state = ChallengeState.COMPLETE
			phase_name = "终末"
	notice = "%s%s阶段通关！结算获得 %d 种物品。" % [
		AdventureStageRegistry.display_name(active_stage_number), phase_name, reward_items.size()]
	if not don_upgrade.is_empty():
		notice += " 管理员老爷！%s提升至%d级。" % [don_upgrade.name,don_upgrade.rank]
	if challenge_state == ChallengeState.COMPLETE:
		_publish_battle_victory()
	return true

## 使用 [param persist] 原样保存关卡；有种子时让家园仓库在同一笔存档提交并负责撤回。
func _save_victory_with_seeds(persist: Callable) -> bool:
	if _phase_boss_seeds.is_empty():
		return persist.call() == true
	var repository := load("res://scripts/home/persistence/home_repository.gd") as GDScript # 只在本阶段确实有种子时打开家园仓库。
	var home: RefCounted = repository.current_profile(persist) # 失败时原会话继续回滚关卡、任务及其他奖励。
	return home != null and home.grant_seeds(_phase_boss_seeds)

## 一次性移交本局已落盘的胜利展示账本；返回物品 ID 到展示份数的映射。
func take_victory_display_items() -> Dictionary:
	var items: Dictionary = _victory_display_items # 移交显示数据，不修改背包或存档。
	_victory_display_items = {}
	return items

func _active_runtime() -> AdventureBattleRuntime:
	var game: MainGameManager = Global.main_game
	if game == null or not owns_battle(game.game_para):
		return null
	return game.adventure_runtime

## 保存奖杯收取后的钱包和背包，再返回地图；写盘失败时保留本局并重试保存。
func finish_victory() -> void:
	if challenge_state != ChallengeState.COMPLETE:
		return
	if not Global.save_service.save_now():
		error_message = "拾取奖励保存失败，可重试保存。"
		prompt_victory_retry(finish_victory)
		return
	return_to_map(true)

func _restore_reward_snapshot(items: Dictionary, claims: Dictionary,
		regions: Dictionary, coin: int) -> void:
	var state: AdventureState = Global.global_game_state.adventure_state
	state.items.clear()
	for id: String in items:
		state.items[id] = items[id]
	state.claimed_rewards.clear()
	for claim_id: String in claims:
		state.claimed_rewards[claim_id] = claims[claim_id]
	state.regions = regions.duplicate(true)
	Global.global_game_state.coin_value = coin

## 仅在事务失败时弹出重试入口；主游戏自身恢复奖杯演出。
func prompt_victory_retry(retry_action: Callable) -> void:
	var retry := AcceptDialog.new()
	retry.dialog_text = error_message
	retry.ok_button_text = "重试结算"
	retry.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(retry)
	Global.mobile.style_dialog(retry)
	retry.confirmed.connect(func():
		retry.queue_free()
		if retry_action.is_valid():
			retry_action.call_deferred())
	retry.canceled.connect(func():
		retry.queue_free()
		prompt_victory_retry.call_deferred(retry_action))
	retry.popup_centered(Vector2i(520, 150))

func finish_defeat() -> void:
	if active_level == null:
		return
	_challenge_audit.close_without_reward("defeat")
	challenge_state = ChallengeState.FAILED
	var runtime: AdventureBattleRuntime = _active_runtime()
	if runtime != null:
		runtime.finish_battle()
	notice = "%s挑战失败。" % AdventureStageRegistry.display_name(active_stage_number)
	battle_finished.emit(active_stage_number, "defeat")
	return_to_map()
func abandon_battle() -> void:
	if _confirming_selection:
		return
	if active_level != null:
		_challenge_audit.close_without_reward("abandoned")
		var runtime: AdventureBattleRuntime = _active_runtime()
		if runtime != null:
			runtime.finish_battle()
		notice = "已离开%s，本次未结算通关。" % AdventureStageRegistry.display_name(active_stage_number)
		battle_finished.emit(active_stage_number, "abandoned")
	return_to_map()
## [param level] 必须是当前主线尚未确认卡组的普通阶段；返回值只表示请求已被接纳。
## 加载期间不终结运行时、不关闭挑战材料，失败揭幕后仍可使用原卡槽。
func return_from_preparation(level: ResourceLevelData) -> bool:
	if _confirming_selection:
		return false
	var game: MainGameManager = Global.main_game # 只在请求时读取真实场景，不绑定进成功回调。
	if not is_instance_valid(game) or get_tree().current_scene != game or game.game_para != level \
			or not owns_battle(level) or is_stage_preview or active_stage == null \
			or active_phase_kind != StagePhaseDefinition.Kind.NORMAL or challenge_state != ChallengeState.NORMAL_ACTIVE \
			or not battle_loadout.is_empty() or game.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD:
		return false
	if Global.global_game_state == null:
		return false
	var state: AdventureState = Global.global_game_state.adventure_state # 冻结档案身份，防止晚到回调清掉另一个档案。
	if state == null or _player_state != state or not Global.save_service.is_current_profile_loaded():
		return false
	var transition: Node = game.get_node_or_null("SceneTransition") # 无统一过渡时直接拒绝，不走直切后备路径。
	if transition == null or transition.busy:
		return false
	var target: String = active_stage.return_scene if not active_stage.return_scene.is_empty() else MAP_SCENE
	return transition.change_scene(target, _commit_preparation_return.bind(level, state))

## [param level] 与 [param state] 都是引用计数数据；回调属于常驻 Session，不捕获旧场景节点。
## 统一过渡已接受目标并让旧战场退树；未开战运行时随旧场景释放，无需再触发战斗结束事件。
func _commit_preparation_return(level: ResourceLevelData, state: AdventureState) -> void:
	if not owns_battle(level) or is_stage_preview or Global.global_game_state == null \
			or Global.global_game_state.adventure_state != state or _player_state != state or not battle_loadout.is_empty():
		return
	var number: int = active_stage_number # 清理会话后仍按原关卡通知离场。
	_challenge_audit.close_without_reward("abandoned")
	notice = "已离开%s，本次未结算通关。" % AdventureStageRegistry.display_name(number)
	commit_map_return()
	battle_finished.emit(number, "abandoned")

## [param settled_victory] 表示奖杯已收取且奖励已保存，返图失败时给出单独的重试入口。
func return_to_map(settled_victory: bool = false) -> void:
	# 制作预览使用来源地图及同一切场协议；事件失败也不能误回僵尸岛。
	if is_stage_preview and is_instance_valid(Global.main_game) and owns_battle(Global.main_game.game_para):
		Global.main_game.leave_battle_preview()
		return
	var scene: Node = get_tree().current_scene # 只在发起请求的场景恢复重试交互。
	var transition: Node = scene.get_node_or_null("SceneTransition") if is_instance_valid(scene) else null # 正式战场共用的异步切场器。
	var target: String = active_stage.return_scene if active_stage != null and not active_stage.return_scene.is_empty() else MAP_SCENE # 胜利、失败、放弃共用来源地图。
	if transition != null:
		if transition.change_scene(target, commit_map_return):
			if settled_victory:
				var show_retry: Callable = _show_victory_map_retry.bind(scene, active_level) # 揭幕后才显示，保留原战场直至成功交接。
				transition.transition_failed.connect(func() -> void:
					transition.revealed.connect(show_retry, CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)
		elif settled_victory and not transition.busy:
			_show_victory_map_retry(scene, active_level)
		else:
			error_message = "地图切换已经进行中，或目标资源不可用。"
		return
	commit_map_return()
	get_tree().change_scene_to_file(target)

## 只有 [param scene] 和 [param level] 仍是已完成的原战斗时，才允许重试返图。
func _can_retry_victory_map_return(scene: Node, level: ResourceLevelData) -> bool:
	return is_instance_valid(scene) and get_tree().current_scene == scene \
		and owns_battle(level) and challenge_state == ChallengeState.COMPLETE

## 在 [param scene] 上显示 [param level] 的返图重试。奖杯已禁用，重试只重新请求地图。
func _show_victory_map_retry(scene: Node, level: ResourceLevelData) -> void:
	if not _can_retry_victory_map_return(scene, level):
		return
	if not is_instance_valid(_victory_map_retry):
		var retry := AcceptDialog.new() # 由本局战场持有，成功切场后随之释放。
		retry.title = "返回地图"
		retry.dialog_text = "地图暂时无法加载，通关奖励已保存。"
		retry.ok_button_text = "重试返回地图"
		retry.dialog_close_on_escape = false
		retry.process_mode = Node.PROCESS_MODE_ALWAYS
		retry.confirmed.connect(func() -> void:
			if _can_retry_victory_map_return(scene, level):
				return_to_map(true))
		# 从窗口标题栏关闭时保留重试入口，等待原生窗口先完成隐藏。
		retry.canceled.connect(_show_victory_map_retry.bind(scene, level), CONNECT_DEFERRED)
		scene.add_child(retry)
		Global.mobile.style_dialog(retry)
		_victory_map_retry = retry
	_victory_map_retry.popup_centered(Vector2i(420, 130))

## 成功离开战场时清理本局状态；[param resume_adventure] 仅在返回主线地图时开启。
func commit_map_return(resume_adventure: bool = true) -> void:
	AdventureStageRegistry.begin_map_visit()
	adventure_active = resume_adventure
	_clear_active_battle()
	Global.game_para = null
	_reset_battle_controls()

## 离开旧战场时解除暂停、恢复正常速度与鼠标显示。
func _reset_battle_controls() -> void:
	TreePauseManager.end_tree_pause_clear_all_pause_factors()
	Global.time_scale = 1.0
	Engine.time_scale = 1.0
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
