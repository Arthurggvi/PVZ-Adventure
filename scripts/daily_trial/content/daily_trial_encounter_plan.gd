## 每日试炼入场投影：复用原生地图，仅安装专属遭遇，不继承主线波次、剧情和奖励。
extends RefCounted
class_name DailyTrialEncounterPlan

## 开局阳光。
const INITIAL_SUN: int = 1000
## 可种植起点到 Boss 登场的有效秒数。
const PREPARATION_SECONDS: float = 30.0
## 冻结的今日定义。
var spec: DailyTrialBossDefinition
## 仅当前战场的原生环境来源。
var stage: StageDefinition
## 独立阶段投影。
var phase: StagePhaseDefinition

## [param definition] 为已登记且校验通过的独立 Boss；没有具体内容就拒绝进入。
static func resolve(definition: DailyTrialBossDefinition) -> DailyTrialEncounterPlan:
	if definition == null or not definition.is_available():
		return null
	var source: StageDefinition = AdventureStageRegistry.resolve(definition.stage_number, true, false) # 不进入长期地图模板缓存。
	if source == null:
		return null
	var original: StagePhaseDefinition = AdventureStageCatalog.find_phase(source, definition.phase_kind) # 只继承环境。
	if original == null:
		return null
	var result := DailyTrialEncounterPlan.new() # 本局私有快照。
	result.spec = definition
	result.stage = source
	result.phase = _project(original, definition)
	var projected := StageDefinition.new() # 地形校验不引用主线波次。
	projected.environment = source.environment
	projected.phases.append(result.phase)
	if not AdventureBattleEnvironmentAdapter.validate_terrain(projected).is_empty():
		return null
	return result

## [param original] 为原生阶段，[param definition] 为独立强化遭遇。
static func _project(original: StagePhaseDefinition, definition: DailyTrialBossDefinition) -> StagePhaseDefinition:
	var result := StagePhaseDefinition.new() # 不继承主线开场、自然波次或通关掉落。
	result.phase_id = StringName("daily_trial." + definition.trial_id)
	result.kind = original.kind
	result.board_definition = original.board_definition
	result.background_texture = original.background_texture
	result.battle_music = original.battle_music
	result.boss_music = original.boss_music
	result.battle_music_path = original.battle_music_path
	result.boss_music_path = original.boss_music_path
	result.environment_profile = original.environment_profile
	if definition.use_stage_weather:
		result.weather_sequence = original.weather_sequence
	if definition.hold_church_lights_until_boss:
		result.hold_church_lights_until_boss = true
		_project_church_statues(original, result, definition.encounter.skill_summon_tier)
	var encounter: BossEncounterDefinition = definition.encounter.duplicate(true) as BossEncounterDefinition # 不改写任何主线资源。
	result.boss_encounters.append(encounter)
	result.drop_table = DropTable.new()
	result.drop_table.table_id = StringName("daily_trial." + definition.trial_id + ".drops")
	result.drop_table.allow_empty = true
	return result

## 复制 [param original] 的雕像配额到 [param result] 的独立刷新事件，使用 [param tier] 覆盖等阶。
static func _project_church_statues(original: StagePhaseDefinition, result: StagePhaseDefinition, tier: StringName) -> void:
	for event: StageEventDefinition in original.events: # 只继承复光雕像，不带入主线剧情或掉落。
		if event == null or event.trigger != StageEventDefinition.Trigger.LIGHTS_RESTORED \
				or event.action != StageEventDefinition.Action.SPAWN_ZOMBIES \
				or event.action_zombie_type != CharacterRegistry.ZombieType.Z028StoneStatue:
			continue
		var statues := event.duplicate(true) as StageEventDefinition # 保留单次数量、场上上限和分行限制。
		statues.trigger = StageEventDefinition.Trigger.STATUE_REFRESH
		statues.relight_after_first_wave = false # 黑暗中的专用计时从 Boss 登场才开始，没有自然波次。
		statues.relight_pause_at_final_flag = false
		statues.action_tier_id = tier if tier != &"" else event.action_tier_id
		result.events.append(statues)

## 返回真实无自然波次的原生关卡参数。
func build_level() -> ResourceLevelData:
	var level: ResourceLevelData = AdventureBattleEnvironmentAdapter.project_environment(stage.environment, phase.background_texture) # 复用原生环境适配。
	if level == null:
		return null
	AdventureBattleEnvironmentAdapter.project_phase(level, phase)
	for species: CharacterRegistry.ZombieType in spec.skill_reinforcement_types: # 周期池之外的援军也纳入预览及预热。
		if not level.zombie_refresh_types.has(species):
			level.zombie_refresh_types.append(species)
	level.max_choosed_card_num = stage.max_selected_cards
	level.card_mode = ConstLevelData.E_CardMode.Norm
	level.look_show_zombie = true
	level.can_choosed_card = true
	level.game_round = 1
	level.start_sun = INITIAL_SUN
	level.is_day_sun = false # 独立统一自然阳光，不与原生白天随机天降叠加。
	level.zombie_multy = 1
	level.win_on_boss_death = false
	level.boss_type = CharacterRegistry.ZombieBossType.Null
	level.boss_spawn_wave = 0
	level.prechosen_cards.clear()
	level.save_game_data_main_game = null
	return level
