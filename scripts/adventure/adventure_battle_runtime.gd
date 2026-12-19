## 冒险关卡事件及 Boss 触发；原版模式不实例化此节点。
## 监听自然波次信号，不按帧遍历僵尸或植物实例。
extends Node
class_name AdventureBattleRuntime

## 独立模式监听真实遭遇结果，不访问主线结果账本。
signal mode_boss_exited(encounter_id: StringName, reason: int)
## 实际击败时锁定竞速成绩，不等待死亡演出。
signal mode_boss_defeated(encounter_id: StringName)
## 指定遭遇无法创建，交由独立模式终止挑战。
signal mode_boss_failed(encounter_id: StringName)

## 记录同一实例的登场、死亡、离场和阶段清场条件。
const BossTrace = preload("res://scripts/manager/zombie_manager/boss_lifecycle_trace.gd")
## 雪山两阶段复用独立滑雪配额，并在凯莱赫存活期间持续半量自然刷新。
const SnowMountainWaves = preload("res://scripts/adventure/snow_mountain_wave_support.gd")
## 教学只解释已发生的玩家用卡和地形事件，不参与战斗结算。
const JourneyEvents = preload("res://scripts/adventure/tutorial/battle_journey_events.gd")

var waves: ZombieWaveManager
var zombies: ZombieManager
var phase: StagePhaseDefinition
var _boss_director: AdventureBossDirector
var boss_runtime: AdventureBossEncounter:
	get:
		return _boss_director.current if is_instance_valid(_boss_director) else null
var elapsed_seconds := 0.0
## 开场事件只触发一次；无波次模式可在正式开始时主动调用。
var _phase_started: bool = false
var _fired: Dictionary[StringName, bool] = {}
var _threshold_states: Dictionary[StringName, bool] = {}
var _cleared_waves: Dictionary[int, bool] = {}
## 旗帜波附加墓碑批次已登记的波次，防止开波同步清理提前判定。
var _started_waves: Dictionary[int, bool] = {}
var _ordered_events: Array[StageEventDefinition] = []
var _gravestones: AdventureGravestoneDirector
var _cooldown: AdventureCardCooldownRuntime
var _sunflower_skills: AdventureSunflowerPromotionRuntime
## 豌豆射手场上协同由本阶段运行时结算；主动射击控制器归原株持有。
var _pea_synergy: AdventurePeaSynergyRuntime
## 只有出战卡带逆时草二转时才安装历史或死亡监听。
var _thyme_deck: Node
var requested_items: Dictionary[String, int] = {}
var pending_region_flags: Dictionary[StringName, bool] = {}
## 本阶段成功使用过的植物卡物种，胜利结算读取；场上植物离场不清除此记录。
var played_plant_types := PackedInt32Array()
var _reward_rng := RandomNumberGenerator.new()
var _battle_ended := false
var _battle_won := false
var _ending_requested := false
var _last_zombie_count := -1
## 雪山专属的额外自然出怪，非雪山关卡不实例化。
var _snow_waves: SnowMountainWaveSupport
## 仅真实主线阶段创建，独立模式和预览不接管此提示。
var _journey_events: JourneyEvents

## 只在实际胜/负判定时发一次 BATTLE_END；战斗事件不允许自行落盘。
func finish_battle(victory: bool = false) -> void:
	if _battle_ended:
		return
	_battle_ended = true
	_battle_won = victory
	if is_instance_valid(_journey_events):
		_journey_events.clear()
	if is_instance_valid(zombies):
		zombies.set_encounter_zombie_damage_factor(1.0) # 结算或失败均撤销本阶段全场敌方易伤。
	_fire(StageEventDefinition.Trigger.BATTLE_END)
	if is_instance_valid(_cooldown):
		_cooldown.clear()
	if is_instance_valid(_gravestones):
		_gravestones.clear()
	if is_instance_valid(_snow_waves):
		_snow_waves.clear()

## 返回仍未生成的雪山配额或墓碑旗帜批次，统一供胜利条件查询。
func has_pending_bonus_spawns() -> bool:
	return (is_instance_valid(_snow_waves) and _snow_waves.has_pending()) \
		or (is_instance_valid(_gravestones) and _gravestones.has_pending()) \
		or (is_instance_valid(waves) and has_pending_grave_wave(waves.curr_wave + 1))

## 开波信号尚未到达时也要保护已经开始的旗帜波，避免同步清理敌人时提前判胜。
func has_pending_grave_wave(wave_number: int) -> bool:
	if _battle_ended or not is_instance_valid(_gravestones) or phase.wave_profile == null or wave_number < 1:
		return false
	return _gravestones.has_pending(wave_number) or (not _started_waves.has(wave_number) \
		and phase.gravestone_rules != null and phase.gravestone_rules.flag_summons_one_per_grave \
		and (phase.wave_profile.is_flag_wave(wave_number) or wave_number == phase.wave_profile.wave_count))

func setup(wave_manager: ZombieWaveManager, zombie_manager: ZombieManager,
		stage_phase: StagePhaseDefinition) -> void:
	waves = wave_manager
	zombies = zombie_manager
	phase = stage_phase # 共享 AdventureSession 已冻结的本局阶段快照，不重复读取资源文件。
	if phase.wave_profile != null and str(phase.wave_profile.profile_id).begins_with("wonderland.snow_mountains."):
		_snow_waves = SnowMountainWaves.new() # 只由雪山波次资源启用专属生成器。
		_snow_waves.setup(waves, zombies, phase)
		add_child(_snow_waves)
	_reward_rng.randomize()
	_ordered_events = phase.events.duplicate()
	_ordered_events.sort_custom(func(a: StageEventDefinition, b: StageEventDefinition) -> bool:
		return a.order < b.order)
	var requires_tick := false
	for event: StageEventDefinition in _ordered_events:
		if event.trigger in [StageEventDefinition.Trigger.ELAPSED_TIME,
				StageEventDefinition.Trigger.ZOMBIE_COUNT]:
			requires_tick = true
			break
	set_process(requires_tick and AdventureCombatAccess.mode_context(zombies.main_game.game_para) == null)

func _ready() -> void:
	if AdventureSession.owns_battle(zombies.main_game.game_para) and not AdventureSession.is_stage_preview:
		_journey_events = JourneyEvents.new()
		_journey_events.name = "JourneyEvents"
		_journey_events.setup(zombies.main_game)
		add_child(_journey_events)
	waves.adventure_battle_started.connect(start_phase)
	waves.adventure_wave_before.connect(_on_wave_before)
	waves.adventure_wave_started.connect(_on_wave_started)
	_gravestones = AdventureGravestoneDirector.new()
	_gravestones.configure(phase.gravestone_rules,
		zombies.main_game.plant_cell_manager.tomb_stone_manager, waves)
	add_child(_gravestones)
	_gravestones.wave_summons_finished.connect(_on_grave_summons_finished)
	_cooldown = AdventureCardCooldownRuntime.new()
	_cooldown.setup(zombies)
	add_child(_cooldown)
	_sunflower_skills = AdventureSunflowerPromotionRuntime.new()
	_sunflower_skills.setup(zombies.main_game)
	add_child(_sunflower_skills)
	_pea_synergy = AdventurePeaSynergyRuntime.new()
	_pea_synergy.setup(zombies.main_game)
	add_child(_pea_synergy)
	_boss_director = AdventureBossDirector.new()
	_boss_director.setup(waves, zombies)
	add_child(_boss_director)
	_boss_director.exited.connect(_on_boss_exit)
	_boss_director.defeated.connect(func(id: StringName) -> void: mode_boss_defeated.emit(id))
	_boss_director.hp_changed.connect(_on_boss_hp_changed)
	_boss_director.idle.connect(_on_boss_idle)
	_boss_director.failed.connect(_on_boss_failed)
	zombies.signal_natural_wave_count_change.connect(_on_natural_count)
	var slots: CardSlotBattle = zombies.main_game.card_manager.card_slot_battle # 冒险使用普通出战卡槽。
	if is_instance_valid(slots):
		slots.signal_card_committed.connect(_on_card_committed)
		slots.battle_cards_ready.connect(_bind_deck_passives)
		if zombies.is_game_running():
			_bind_deck_passives() # 普通转噩梦保留原卡槽，不会再次经过选卡。
	# 已初始化的格子才连接种植信号，关卡卸载自动断开。
	for row: Array in zombies.main_game.plant_cell_manager.all_plant_cells:
		for cell: PlantCell in row:
			cell.signal_plant_create.connect(_on_plant_placed)

## 正式出战后只查实卡。靶场重新配卡时先撤销旧观察者，防止同一次死亡重复减冷却。
func _bind_deck_passives() -> void:
	if is_instance_valid(_thyme_deck):
		_thyme_deck.free()
		_thyme_deck = null
	var slots := zombies.main_game.card_manager.card_slot_battle # 当前阶段使用的真实出战栏。
	for card: Card in slots.curr_cards: # 只为有关物种解析被冻结的分支。
		if card.plant_spawn_profile == null or not card.plant_spawn_profile.matches_plant_type(CharacterRegistry.PlantType.P065ThymeWarp) \
				or card.promotion_tier() < 2:
			continue
		if _thyme_deck == null:
			_thyme_deck = load("res://scripts/adventure/research/thymewarp_deck.gd").new(zombies.main_game)
			add_child(_thyme_deck)
		_thyme_deck.bind_card(card)

## 正式战斗中 [param card] 成功结算后记录物种；[param _consumed_followup] 不影响任务判定。
## [param _paid_sun] 为实际扣款，不影响任务判定。
func _on_card_committed(card: Card, _consumed_followup: bool, _paid_sun: int) -> void:
	if _battle_ended or not zombies.is_game_running() \
			or card.card_reference.card_type != ResourceCardReference.CardType.Plant:
		return
	var plant_type: int = card.card_reference.content_id # 来源是玩家用卡，预种植和技能召唤不会触发。
	if not played_plant_types.has(plant_type):
		played_plant_types.append(plant_type)
	if is_instance_valid(_journey_events):
		_journey_events.card_committed(plant_type)

## 开始本阶段的开场事件和遭遇；终末阶段直接调用，无需生成第一波。
func start_phase() -> void:
	if _phase_started:
		return
	_phase_started = true
	_fire(StageEventDefinition.Trigger.BATTLE_START)
	_begin_matching_boss(BossEncounterDefinition.Timing.PHASE_START, 0)

## 自然复光的全黑帧触发一次场景出怪；自然波次挂起时为待登场的 Boss 保留空位。
func on_lights_restored() -> void:
	if zombies.is_game_running() and not waves.is_advancement_suspended:
		_fire(StageEventDefinition.Trigger.LIGHTS_RESTORED)

## 圣堂全程熄灯的战斗按原周期单独派发雕像刷新。
func on_church_statue_refresh() -> void:
	if zombies.is_game_running() and not waves.is_advancement_suspended:
		_fire(StageEventDefinition.Trigger.STATUE_REFRESH)

func _on_wave_before(wave_number: int) -> void:
	_fire(StageEventDefinition.Trigger.WAVE_BEFORE, wave_number)
	_begin_matching_boss(BossEncounterDefinition.Timing.WAVE_BEFORE, wave_number)

func _on_wave_started(wave_number: int) -> void:
	if _battle_ended or _started_waves.has(wave_number):
		return
	if is_instance_valid(_snow_waves):
		_snow_waves.on_wave_started(wave_number)
	_fire(StageEventDefinition.Trigger.WAVE_STARTED, wave_number)
	if is_instance_valid(_gravestones):
		_gravestones.on_wave_started(wave_number, phase.wave_profile.flag_wave_numbers().has(wave_number))
	_begin_matching_boss(BossEncounterDefinition.Timing.WAVE_STARTED, wave_number)
	_started_waves[wave_number] = true
	if zombies.get_natural_wave_count(wave_number - 1) == 0:
		_on_natural_count(wave_number, 0)
		# 无任何有效出怪行也必须触发末波胜负检查，避免等待不存在的死亡信号。
		if waves.curr_wave == waves.max_wave - 1 and zombies.curr_zombie_num == 0:
			zombies._try_finish_wave.call_deferred(zombies.main_game.camera_2d.get_screen_center_position())

## 延迟召唤批次完成后重新检查原波；无有效墓碑时也必须解除判胜阻塞。
func _on_grave_summons_finished(wave_number: int) -> void:
	if _battle_ended or not zombies.is_game_running():
		return
	_on_natural_count(wave_number, zombies.get_natural_wave_count(wave_number - 1))
	if zombies.curr_zombie_num == 0:
		zombies._try_finish_wave.call_deferred(zombies.main_game.camera_2d.get_screen_center_position())

## 每只僵尸按出生波分别登记，前波残敌晚死也要触发属于前波的清波事件。
## [param wave_number] 的敌方 [param count] 首次归零时，旗帜波判定一次配方掉落。
func _on_natural_count(wave_number: int, count: int) -> void:
	if _battle_ended or not zombies.is_game_running() or count != 0 \
			or wave_number < 1 or _cleared_waves.has(wave_number) \
			or waves.is_wave_spawning(wave_number) or has_pending_grave_wave(wave_number):
		return
	_cleared_waves[wave_number] = true
	if phase.wave_profile != null and phase.wave_profile.flag_wave_numbers().has(wave_number):
		var recipe_id: StringName = AdventureRewardService.roll_flag_recipe(phase.drop_table, _reward_rng) # 只抽当前阶段的配方。
		if not recipe_id.is_empty():
			var game: MainGameManager = zombies.main_game # 使用当前战场的掉落层和相机。
			game.drop_item_manager.spawn_flag_recipe(recipe_id, game.camera_2d.get_screen_center_position())
	_fire(StageEventDefinition.Trigger.WAVE_CLEARED, wave_number)
	_begin_matching_boss(BossEncounterDefinition.Timing.WAVE_CLEARED, wave_number)

func _on_plant_placed(_cell: PlantCell, plant_type: CharacterRegistry.PlantType) -> void:
	if not zombies.is_game_running():
		return
	_fire(StageEventDefinition.Trigger.PLANT_PLACED, 0, {"plant_type": plant_type})

func _process(delta: float) -> void:
	if not zombies.is_game_running():
		return
	_advance_events(elapsed_seconds + delta)

## [param seconds] 由独立模式的有效战斗时钟提供。
func advance_mode_time(seconds: float) -> void:
	if not _battle_ended and zombies.is_game_running():
		_advance_events(seconds)

## [param seconds] 为当前阶段累计有效秒数。
func _advance_events(seconds: float) -> void:
	elapsed_seconds = seconds
	_fire(StageEventDefinition.Trigger.ELAPSED_TIME)
	var count: int = zombies.curr_zombie_num
	if count != _last_zombie_count:
		_last_zombie_count = count
		_fire(StageEventDefinition.Trigger.ZOMBIE_COUNT, 0, {"count": count})

func _fire(trigger: int, wave_number: int = 0, payload: Dictionary = {}) -> void:
	if _battle_ended and trigger != StageEventDefinition.Trigger.BATTLE_END:
		return
	for event: StageEventDefinition in _ordered_events:
		if event.trigger != trigger or (_fired.has(event.event_id) and
			(event.repeat_rule == StageEventDefinition.RepeatRule.ONCE_PER_PHASE or
			trigger == StageEventDefinition.Trigger.ELAPSED_TIME)):
			continue
		# 冒险末波始终有旗帜；预警结束、开始分帧出怪时，当前波号才会前进。
		if trigger == StageEventDefinition.Trigger.LIGHTS_RESTORED and event.relight_pause_at_final_flag \
				and phase.wave_profile != null and waves.curr_wave + 1 >= phase.wave_profile.wave_count \
				and zombies.get_living_bosses().is_empty():
			continue
		if trigger in [StageEventDefinition.Trigger.WAVE_BEFORE, StageEventDefinition.Trigger.WAVE_STARTED,
			StageEventDefinition.Trigger.WAVE_CLEARED] and event.wave != wave_number:
			continue
		if trigger == StageEventDefinition.Trigger.ELAPSED_TIME and elapsed_seconds < event.elapsed_seconds:
			continue
		if trigger == StageEventDefinition.Trigger.PLANT_PLACED and event.plant_filter == StageEventDefinition.PlantFilter.SPECIFIC \
			and event.plant_type != payload.get("plant_type", CharacterRegistry.PlantType.Null):
			continue
		if trigger == StageEventDefinition.Trigger.ZOMBIE_COUNT:
			var matched: bool = _compares(int(payload.get("count", 0)), event.zombie_count, event.comparison)
			var previously: bool = _threshold_states.get(event.event_id, false)
			_threshold_states[event.event_id] = matched
			if not matched or previously:
				continue
		_fired[event.event_id] = true
		_apply_action(event)

func _compares(actual: int, limit: int, comparison: int) -> bool:
	return actual <= limit if comparison == StageEventDefinition.Comparison.LESS_OR_EQUAL else actual >= limit

func _apply_action(event: StageEventDefinition) -> void:
	var policy: BattleModePolicy = zombies.main_game.game_para.battle_policy
	if policy != null and not policy.admit_stage_event(event):
		return
	match event.action:
		StageEventDefinition.Action.SPAWN_ZOMBIES:
			if not event.action_transport_stations.is_empty():
				preload("res://scripts/adventure/stages/transport_station_deployment.gd").deploy(zombies.main_game, event)
				return
			var count: int = event.action_count # 常规事件为固定数量，有自然波次的复光事件将它作为单次上限。
			var relighting: bool = event.trigger == StageEventDefinition.Trigger.LIGHTS_RESTORED # 复光时按波次调整数量并静置石像。
			var statue_refresh: bool = relighting or event.trigger == StageEventDefinition.Trigger.STATUE_REFRESH # 两种刷新都让石像直接就位。
			if relighting and event.relight_after_first_wave and waves.curr_wave < 0:
				return
			if relighting and phase.wave_profile != null:
				var wave_index: int = clampi(waves.curr_wave, 0, waves.max_wave_one_round - 1) # 首波前与末波后分别沿用两端的压力。
				count = 1 + floori(float(wave_index) * count / waves.max_wave_one_round)
			count = zombies.available_zombie_slots(count)
			# 蹦极需要真实植物格和原生下降动画，不能经过普通行走僵尸生成入口。
			if event.action_zombie_type == CharacterRegistry.ZombieType.Z021Bungi:
				waves.zombie_wave_create_manager.spawn_bungi_zombies(count, event.action_tier_id)
				return
			var parameters: Dictionary = {}
			if event.action_statue_live_cap > 0 or event.action_statue_lane_cap > 0:
				parameters = {"statue_live_cap": event.action_statue_live_cap,
					"statue_lane_cap": event.action_statue_lane_cap}
			for _i: int in range(count): # 在场名额充足时实例化计划数量的支援敌人。
				var spawned: Zombie000Base = waves.zombie_wave_create_manager.spawn_stage_support(
					event.action_zombie_type, event.action_tier_id, parameters) # 本次事件实际登记的援军。
				if statue_refresh and spawned is ZombieStoneStatue:
					spawned.stone_visual.finish_arrival()
		StageEventDefinition.Action.SPAWN_TOMBSTONES:
			zombies.main_game.plant_cell_manager.tomb_stone_manager.create_pvz2_tombstone(event.action_count)
		StageEventDefinition.Action.BEGIN_BOSS_ENCOUNTER:
			for candidate: BossEncounterDefinition in phase.boss_encounters:
				if candidate.encounter_id == event.action_target_id:
					_begin_boss(candidate)
					break
		StageEventDefinition.Action.MODIFY_CARD_COOLDOWN:
			_cooldown.apply(event)
		StageEventDefinition.Action.REQUEST_DROP, StageEventDefinition.Action.SET_REGION_FLAG:
			if event.trigger == StageEventDefinition.Trigger.BATTLE_END and not _battle_won:
				return
			if not AdventureBattleEventLedger.apply(event, requested_items, pending_region_flags, _reward_rng):
				push_error("关卡事件结算失败：" + str(event.event_id))
		StageEventDefinition.Action.FINISH_BATTLE:
			if not _battle_ended and not _ending_requested \
					and event.action_battle_result == StageEventDefinition.BattleResult.DEFEAT:
				_ending_requested = true
				zombies.main_game.request_adventure_event_result.call_deferred(event.action_battle_result)

## 返回 [param wave_number] 是否必须先清空该波，才能触发配置在清场边界的 Boss。
func has_wave_clear_encounter(wave_number: int) -> bool:
	for encounter: BossEncounterDefinition in phase.boss_encounters: # 每条配置属于当前阶段。
		if encounter.timing == BossEncounterDefinition.Timing.WAVE_CLEARED and encounter.wave == wave_number:
			return true
	return false

## 批量开始符合 [param timing] 和 [param wave_number] 的遭遇，让同组 Boss 同时入场。
func _begin_matching_boss(timing: int, wave_number: int) -> void:
	var matching: Array[BossEncounterDefinition] = [] # 一次提交同一个触发点的全部配置。
	for encounter: BossEncounterDefinition in phase.boss_encounters: # 保留资源声明的入场顺序。
		if encounter.timing == timing and (wave_number == 0 or encounter.wave == wave_number):
			matching.append(encounter)
	if not matching.is_empty():
		_boss_director.enqueue_batch(matching)

func _begin_boss(encounter: BossEncounterDefinition) -> void:
	_boss_director.enqueue(encounter)

func _on_boss_hp_changed(encounter_id: StringName, ratio: float) -> void:
	for event: StageEventDefinition in _ordered_events:
		if event.trigger != StageEventDefinition.Trigger.BOSS_HP_THRESHOLD or event.encounter_id != encounter_id:
			continue
		if _fired.has(event.event_id) and event.repeat_rule == StageEventDefinition.RepeatRule.ONCE_PER_PHASE:
			continue
		var matched: bool = ratio <= event.boss_hp_ratio if event.comparison == StageEventDefinition.Comparison.LESS_OR_EQUAL else ratio >= event.boss_hp_ratio
		var previous: bool = _threshold_states.get(event.event_id, false)
		_threshold_states[event.event_id] = matched
		if matched and not previous:
			_fired[event.event_id] = true
			_apply_action(event)

## 记录 [param encounter_id] 的 [param reason]；仅当前冒险的真实击败计入指定 Boss 任务。
func _on_boss_exit(encounter_id: StringName, reason: int) -> void:
	if not AdventureSession.owns_battle(zombies.main_game.game_para):
		mode_boss_exited.emit(encounter_id, reason)
		return
	AdventureSession.boss_exit_results[encounter_id] = reason
	BossTrace.result(zombies, encounter_id, reason)
	for encounter: BossEncounterDefinition in phase.boss_encounters: # 必杀遭遇不可用撤退完成。
		if encounter.encounter_id == encounter_id and encounter.require_defeat and reason != StageEventDefinition.BossExitReason.DEFEATED:
			push_error("必须击败的 Boss 提前离场：" + str(encounter_id))
			zombies.main_game.request_adventure_event_result.call_deferred(StageEventDefinition.BattleResult.DEFEAT)
			return
	for event: StageEventDefinition in _ordered_events:
		if event.trigger != StageEventDefinition.Trigger.BOSS_EXITED or event.encounter_id != encounter_id:
			continue
		if event.boss_exit_reason != StageEventDefinition.BossExitReason.ANY and event.boss_exit_reason != reason:
			continue
		if event.repeat_rule == StageEventDefinition.RepeatRule.ONCE_PER_PHASE and _fired.has(event.event_id):
			continue
		_fired[event.event_id] = true
		_apply_action(event)
	if reason == StageEventDefinition.BossExitReason.DEFEATED and not _battle_ended \
			and AdventureSession.get_active_phase(zombies.main_game.game_para) == phase:
		Global.record_quest_event("adventure_boss_defeated", str(encounter_id))

func has_pending_bosses() -> bool:
	return is_instance_valid(_boss_director) and _boss_director.has_pending()

func _on_boss_idle() -> void:
	if not AdventureSession.owns_battle(zombies.main_game.game_para):
		return # 独立模式自行判胜，不请求主线奖杯。
	var blocker := AdventureSession.victory_blocker() # 等待本阶段全部遭遇退出后读取最终清场条件。
	BossTrace.victory(zombies, blocker)
	if blocker == &"" and zombies.is_game_running():
		var game: MainGameManager = zombies.main_game # 普通及噩梦仍须清场，终末在博士击败后立即进入结算。
		game.create_trophy.call_deferred(game.camera_2d.get_screen_center_position())

func _on_boss_failed(id: StringName) -> void:
	if not AdventureSession.owns_battle(zombies.main_game.game_para):
		mode_boss_failed.emit(id)
		return
	push_error("Boss 遭遇无法启动：" + str(id))
	zombies.main_game.request_adventure_event_result.call_deferred(StageEventDefinition.BattleResult.DEFEAT)

## 独立讨伐模式达到登场点时调用；组内同步提交。
func begin_mode_bosses() -> void:
	if AdventureCombatAccess.mode_context(zombies.main_game.game_para) != null and not _battle_ended:
		_boss_director.enqueue_batch(phase.boss_encounters)
