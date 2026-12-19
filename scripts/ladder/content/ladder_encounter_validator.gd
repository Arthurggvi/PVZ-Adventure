## 天梯独立遭遇的入场校验。沿用原生地形、资源及事件契约，不要求主线钥匙或续战阶段。
extends RefCounted

## [param stage] 为来源关卡，[param phase] 为本局投影，[param continuous] 为可选无波次出怪定义。
static func errors(stage: StageDefinition, phase: StagePhaseDefinition, continuous: LadderContinuousSpawnDefinition) -> PackedStringArray:
	var result := PackedStringArray() # 返回完整错误，不在校验过程中修改任何内容。
	var tiers: Array[StringName] = AdventureZombieTierCatalog.tier_ids() # 原生稳定等阶目录。
	if stage == null or stage.environment == null or phase == null:
		result.append("天梯战斗环境缺失。")
		return result
	var projected := StageDefinition.new() # 仅持有当前阶段，无须加载或复制完整主线。
	projected.environment = stage.environment
	projected.phases.append(phase)
	result.append_array(AdventureBattleEnvironmentAdapter.validate_terrain(projected))
	if continuous == null:
		result.append_array(phase.validate(tiers))
		return result
	# 讨伐不适用主线 NORMAL/NIGHTMARE/TERMINAL 的波次和博士专属条件。
	if phase.wave_profile != null or phase.boss_encounters.is_empty():
		result.append("讨伐层必须为无波次独立遭遇。")
	var ids: Array[StringName] = [] # 只使用本层真实遭遇身份。
	for encounter: BossEncounterDefinition in phase.boss_encounters:
		if encounter == null or ids.has(encounter.encounter_id):
			result.append("讨伐遭遇缺失或重复。")
			continue
		ids.append(encounter.encounter_id)
		result.append_array(encounter.validate(0, tiers))
	for event: StageEventDefinition in phase.events:
		if event == null:
			result.append("讨伐事件为空。")
		else:
			result.append_array(event.validate(0, tiers, ids, true))
	# 连续自然刷怪不属于 StagePhaseDefinition 波段，因此单独校验真实场景物种兼容。
	var environment: AdventureBattleEnvironment = stage.environment
	var rows: Array[CharacterRegistry.ZombieRowType] = environment.terrain_rows.duplicate()
	var board: BoardDefinition = phase.board_definition if phase.board_definition != null else environment.board_definition
	if board != null:
		rows.clear()
		for lane: BoardLaneDefinition in board.lane_definitions():
			rows.append(lane.spawn_type)
	if rows.is_empty():
		rows = Global.main_scene_registry.get_legacy_spawn_rows(environment.scene)
	var terrain: CharacterRegistry.ZombieRowType = ResourceLevelData.resolve_terrain_type(environment.scene, rows)
	for candidate: Dictionary in continuous.candidates:
		var species: CharacterRegistry.ZombieType = candidate.species # 预览和实际出生使用同一物种。
		var kind: CharacterRegistry.ZombieRowType = Global.character_registry.get_zombie_info(species, CharacterRegistry.ZombieInfoAttribute.ZombieRowType)
		if not ZombieRow.supports_spawn(kind, terrain):
			result.append("连续刷怪物种与战场地形不兼容：%d" % species)
	return result
