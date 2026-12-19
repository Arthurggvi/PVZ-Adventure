## 本层专属战斗配置快照，与主线 StageDefinition 的连续阶段及钥匙契约严格分离。
extends RefCounted
class_name LadderEncounterPlan

## 独立遭遇的入场校验，不调用主线阶段续战校验。
const Validation = preload("res://scripts/ladder/content/ladder_encounter_validator.gd")

## 当前轻量楼层规则。
var floor: LadderFloorDefinition
## 原生环境来源；仅进入所选楼层时加载。
var stage: StageDefinition
## 本局阶段投影，保留原生环境和机制的读取接口。
var phase: StagePhaseDefinition
## Boss 无波次自然刷新规则，普通层为空。
var continuous: LadderContinuousSpawnDefinition
## Frozen per-encounter admission settings, not persisted in the player profile.
var aid_config: Dictionary = {}
var event_limits: Dictionary = {}

## [param number] 为楼层，[param music] 决定是否解析实际音轨；不缓存所有楼层。
static func resolve(number: int, music: bool = true) -> LadderEncounterPlan:
	var spec: LadderFloorDefinition = LadderFloorCatalog.floor_at(number) # 稳定元数据。
	if spec == null or not spec.is_available():
		return null
	var source: StageDefinition = AdventureStageRegistry.resolve(spec.stage_number, music) # 原生场景、地形和机制。
	if source == null:
		return null
	var kind: int = StagePhaseDefinition.Kind.NIGHTMARE if spec.is_boss() or spec.band >= 3 else StagePhaseDefinition.Kind.NORMAL
	var original: StagePhaseDefinition = AdventureStageCatalog.find_phase(source, kind) # 原生波段来源。
	if original == null or original.wave_profile == null:
		return null
	var data := preload("res://scripts/ladder/content/ladder_calibrated_catalog.gd").row_at(number)
	if data.is_empty() or int(data.stage) != spec.stage_number or int(data.waves) != spec.waves:
		return null
	var result := LadderEncounterPlan.new() # 不将天梯注册为主线关卡。
	result.floor = spec
	result.stage = source
	result.phase = _project_phase(original, spec)
	if spec.is_boss():
		result.phase.boss_encounters = LadderBossProjection.build(source, spec, data)
		result.continuous = LadderContinuousSpawnDefinition.build(data.natural)
		# 博士复用其真正终末战场地形，但不继承原生开局触发与主线掉落。
		if spec.bosses.has(CharacterRegistry.ZombieBossType.ZB001Doctor):
			var terminal: StagePhaseDefinition = AdventureStageCatalog.find_phase(source, StagePhaseDefinition.Kind.TERMINAL)
			if terminal != null:
				result.phase.board_definition = terminal.board_definition
				result.phase.background_texture = terminal.background_texture
				result.phase.boss_music = terminal.boss_music
		if result.phase.boss_encounters.size() != spec.bosses.size() or result.continuous == null:
			return null
	else:
		result.phase.wave_profile = LadderWaveProjection.build(original.wave_profile, spec, data.wave)
		if result.phase.wave_profile == null:
			return null
	result.event_limits = LadderEventProjection.apply_calibrated(result.phase, spec, data.events)
	if spec.is_boss():
		result.aid_config = {"total": int(data.support), "live": int(data.live), "giant_tier": StringName(data.get("giant_tier", "elite")), "formation_count": int(data.get("formation_count", 0))}
	var errors: PackedStringArray = Validation.errors(source, result.phase, result.continuous) # 实际入场与目录检查使用同一契约。
	if not errors.is_empty():
		push_warning("天梯第%d层配置无效：%s" % [number, errors[0]])
		return null
	return result

## [param source] 的只读环境投影，不复制主线首通奖励与阶段剧情。
static func _project_phase(source: StagePhaseDefinition, spec: LadderFloorDefinition) -> StagePhaseDefinition:
	var phase := StagePhaseDefinition.new() # 模式拥有该投影，不进入主线整关阶段校验。
	phase.phase_id = StringName("%s.ladder_%d" % [source.phase_id, spec.number])
	phase.kind = source.kind # 兼容依赖正常/噩梦身份的原生环境机制。
	phase.board_definition = source.board_definition
	phase.background_texture = source.background_texture
	phase.battle_music = source.battle_music
	phase.boss_music = source.boss_music
	phase.battle_music_path = source.battle_music_path
	phase.boss_music_path = source.boss_music_path
	phase.environment_profile = source.environment_profile
	phase.weather_sequence = source.weather_sequence
	phase.gravestone_rules = source.gravestone_rules if not spec.is_boss() else null
	phase.events = LadderEventProjection.build(source, spec)
	phase.drop_table = DropTable.new() # 空表阻断原生阶段掉落，无奖励事件。
	phase.drop_table.table_id = StringName("%s.drops" % phase.phase_id)
	phase.drop_table.allow_empty = true
	return phase

## 构建本局原生战场参数；Boss 模式保持真正 max_wave=0。
func build_level() -> ResourceLevelData:
	var level: ResourceLevelData = AdventureBattleEnvironmentAdapter.project_environment(stage.environment) # 仅环境投影。
	if level == null:
		return null
	AdventureBattleEnvironmentAdapter.project_phase(level, phase)
	level.max_choosed_card_num = stage.max_selected_cards
	level.card_mode = ConstLevelData.E_CardMode.Norm
	level.look_show_zombie = true
	level.can_choosed_card = true
	level.game_round = 1
	level.start_sun = floor.initial_sun
	level.zombie_multy = 1 # 天梯波次下限已经按原生战力成本生成。
	level.win_on_boss_death = false
	level.boss_type = CharacterRegistry.ZombieBossType.Null
	level.boss_spawn_wave = 0
	level.prechosen_cards.clear()
	level.save_game_data_main_game = null
	if continuous != null:
		for candidate: Dictionary in continuous.candidates:
			var species: CharacterRegistry.ZombieType = candidate.species # 预览包含真实连续刷怪池。
			if not level.zombie_refresh_types.has(species):
				level.zombie_refresh_types.append(species)
	return level
