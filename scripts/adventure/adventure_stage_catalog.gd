## 冒险关卡配置门面：地区默认值 + 单关覆盖，解锁/战斗/奖励统一使用阶段身份。
extends RefCounted
class_name AdventureStageCatalog

const REGION_ID := AdventureStageRegistry.REGION_ID
const LAWN_ID: StringName = &"zombie_island.lawn"
const BASE_TIER: StringName = &"base"

static func tier_ids() -> Array[StringName]:
	return AdventureZombieTierCatalog.tier_ids()

static func tier_threat_costs() -> Dictionary:
	return AdventureZombieTierCatalog.threat_costs()

static func key_ids() -> Array[StringName]:
	var result: Array[StringName] = [] # 普通续战和终末续战都使用物品目录的钥匙定义。
	for item_id: String in ItemRegistry.ITEMS: # 跳过配方、道具等非钥匙物品。
		if ItemRegistry.ITEMS[item_id].get("category", "") == "key":
			result.append(StringName(item_id))
	return result

static func load_stage(stage_number: int) -> StageDefinition:
	return AdventureStageRegistry.resolve(stage_number)

static func find_phase(stage: StageDefinition, kind: int) -> StagePhaseDefinition:
	if stage == null:
		return null
	for phase: StagePhaseDefinition in stage.phases:
		if phase != null and phase.kind == kind:
			return phase
	return null

static func is_cleared(state: AdventureState, stage_id: StringName, kind: int) -> bool:
	if state == null:
		return false
	var region: Dictionary = state.regions.get(AdventureStageRegistry.region_for(stage_id), {}) # 按关卡身份隔离地区进度。
	if stage_id == LAWN_ID and kind == StagePhaseDefinition.Kind.NORMAL:
		if region.get("stage_1_cleared", false) == true:
			return true
	var cleared: Dictionary = region.get("cleared_phases", {})
	return cleared.get(_clear_id(stage_id, kind), false) == true

static func mark_cleared(state: AdventureState, stage_id: StringName, kind: int) -> void:
	var region_id: String = AdventureStageRegistry.region_for(stage_id) # 通关事实所属地区。
	if AdventureStageRegistry.WONDERLAND.has_node(str(stage_id)):
		AdventureStageRegistry.WONDERLAND.migrate(state.regions) # 新图首次记录前冻结旧档兼容资格。
	var region: Dictionary = state.regions.get(region_id, {}).duplicate(true)
	var cleared: Dictionary = region.get("cleared_phases", {}).duplicate(true)
	cleared[_clear_id(stage_id, kind)] = true
	region["cleared_phases"] = cleared
	if stage_id == LAWN_ID and kind == StagePhaseDefinition.Kind.NORMAL:
		region["stage_1_cleared"] = true
	state.regions[region_id] = region

## 将 [param kind] 投影为通关记录和任务事件使用的稳定阶段后缀。
static func phase_slug(kind: int) -> String:
	match kind:
		StagePhaseDefinition.Kind.NORMAL:
			return "normal"
		StagePhaseDefinition.Kind.NIGHTMARE:
			return "nightmare"
		StagePhaseDefinition.Kind.TERMINAL:
			return "terminal"
	return ""

static func _clear_id(stage_id: StringName, kind: int) -> String:
	return "%s/%s" % [stage_id, phase_slug(kind)]

## 终末真实击败的权威判定；旧档缺失显式博士记录时保留原必杀契约。
static func temple_doctor_defeated(state: AdventureState) -> bool:
	if not is_cleared(state, AdventureStageRegistry.EDGAR_TEMPLE_ID, StagePhaseDefinition.Kind.TERMINAL):
		return false
	var island: Dictionary = state.regions.get(REGION_ID, {})
	return island.get("temple_doctor_defeated", true) == true

## 大陆航线唯一权限：新档须真正击败神殿博士并完成逃跑对白。
## 旧版已经实际通关大陆节点的档案保留资格；仅有默认迁移节点不是进度证据。
static func wonderland_unlocked(state: AdventureState) -> bool:
	if state == null:
		return false
	if state.all_stages_unlocked_by_cheat:
		return true
	if state.tutorial_steps.get("edgar_escape", false) and temple_doctor_defeated(state):
		return true
	return has_wonderland_progress(state)

## 真实地区通关事实，可供纯数据旧档迁移复用；不采信默认根节点或开发解锁开关。
static func has_wonderland_progress(state: AdventureState) -> bool:
	if state == null:
		return false
	for number: int in AdventureStageRegistry.STAGES:
		var id: StringName = AdventureStageRegistry.stage_id(number)
		if AdventureStageRegistry.region_for(id) == "wonderland" and is_cleared(state, id, StagePhaseDefinition.Kind.NORMAL):
			return true
	return false

## 判断当前版本的 [param stage_number] 是否对 [param state] 开放，档案覆盖仅跳过前置通关。
static func is_unlocked(stage_number: int, state: AdventureState) -> bool:
	if AdventureStageRegistry.stage_id(stage_number) == &"":
		return false
	if state != null and state.all_stages_unlocked_by_cheat:
		return true
	if stage_number in [AdventureStageRegistry.MIDNIGHT_CITY, AdventureStageRegistry.CARNIVAL, AdventureStageRegistry.CLOCK_TOWER]:
		return wonderland_unlocked(state) # 新地区首关沿用已取得的远航许可，不更改旧档与奇境节点。
	var id: String = str(AdventureStageRegistry.stage_id(stage_number)) # 正式身份而非编号顺序。
	if AdventureStageRegistry.WONDERLAND.has_node(id):
		if not wonderland_unlocked(state):
			return false
		var parents: PackedStringArray = AdventureStageRegistry.WONDERLAND.parents(id) # 任一前置普通通关即可。
		if parents.is_empty():
			return true
		if state == null:
			return false
		var region: Dictionary = state.regions.get("wonderland", {}) # 仅保留迁移前已开放资格。
		if id in region.get(AdventureStageRegistry.WONDERLAND.LEGACY_UNLOCKS, []) or is_cleared(state, StringName(id), StagePhaseDefinition.Kind.NORMAL):
			return true
		for parent: String in parents:
			if is_cleared(state, StringName(parent), StagePhaseDefinition.Kind.NORMAL):
				return true
		return false
	if stage_number in [1, AdventureStageRegistry.SUNLIT_STREAM, AdventureStageRegistry.HAZE]:
		return true # 独立关卡保留海图直达，仍需校验当前存档、剧情和背包。
	return is_cleared(state, AdventureStageRegistry.previous_stage_id(stage_number),
		StagePhaseDefinition.Kind.NORMAL)

## 按 [param stage_number] 解析配置并校验 [param kind]，保留外部调用入口。
## [param state] 与 [param inventory] 始终实时检查；返回空字符串表示允许进入。
static func entry_error(stage_number: int, kind: int, state: AdventureState,
		inventory: AdventureInventoryService) -> String:
	return entry_error_for_stage(stage_number, load_stage(stage_number), kind, state, inventory)

## 使用同一次解析的 [param stage] 校验，不再次读取或深拷贝关卡资源。
## [param stage_number] 必须对应配置身份；[param kind]、[param state]、[param inventory]
## 保持原入口动态校验，空字符串表示配置与当前玩家都允许进入。
static func entry_error_for_stage(stage_number: int, stage: StageDefinition, kind: int,
		state: AdventureState, inventory: AdventureInventoryService) -> String:
	if state == null or inventory == null:
		return "玩家冒险数据未就绪。"
	if AdventureStageRegistry.region_for(AdventureStageRegistry.stage_id(stage_number)) == "wonderland" and not wonderland_unlocked(state):
		return "击败神殿终末的埃德加并完成戴夫对话后开放。"
	if not is_unlocked(stage_number, state):
		return unlock_hint(stage_number)
	if stage == null:
		return "关卡配置不存在。"
	if stage.stage_id != AdventureStageRegistry.stage_id(stage_number):
		return "关卡配置身份与入口不一致。"
	var issues: PackedStringArray = stage.validate(tier_ids(), key_ids())
	if not issues.is_empty():
		return "关卡配置无效：" + issues[0]
	var terrain_errors: PackedStringArray = AdventureBattleEnvironmentAdapter.validate_terrain(stage)
	if not terrain_errors.is_empty():
		return "关卡地形配置无效：" + terrain_errors[0]
	var phase: StagePhaseDefinition = find_phase(stage, kind)
	if phase == null:
		return "该战斗阶段不存在。"
	if not inventory.has_cards():
		if stage_number == AdventureStageRegistry.SUNLIT_STREAM:
			return "请先在僵尸岛领取初始植物。沿溪漂流时会提供睡莲。"
		return "当前玩家没有可出战植物卡。"
	if kind != StagePhaseDefinition.Kind.NORMAL:
		return "只能从普通阶段开始关卡；噩梦需要在本次普通阶段清场后继续。"
	# 普通入口必须同时验证后续噩梦配置，禁止玩家到达检查点后才发现非法阶段。
	for candidate: StagePhaseDefinition in stage.phases: # 仅有波次的阶段需要校验战力预算。
		if candidate.wave_profile == null:
			continue
		var budget_errors: PackedStringArray = AdventureWavePlanner.validate_affordability(
			candidate.wave_profile, stage.environment.zombie_power_multiplier, tier_threat_costs())
		if not budget_errors.is_empty():
			return "阶段[%s]战力预算无效：%s" % [candidate.phase_id, budget_errors[0]]
	return ""

## 本次普通阶段成功落盘后才允许调用；不查询历史通关记录。
## 只有玩家当前库存中的钥匙决定是否出现继续挑战的选择。
static func continuation_error(stage: StageDefinition, inventory: AdventureInventoryService) -> String:
	if stage == null or inventory == null:
		return "关卡或库存数据未就绪。"
	if inventory.get_item_count(str(stage.nightmare_key_id)) < stage.nightmare_key_count:
		if AdventureStageRegistry.WONDERLAND.has_node(str(stage.stage_id)):
			return "缺少噩梦钥匙。来源：%s" % key_source_text(str(stage.stage_id))
		return "缺少本关的噩梦钥匙。"
	return ""

static func build_level(stage_number: int, kind: int) -> ResourceLevelData:
	var stage: StageDefinition = load_stage(stage_number)
	var phase: StagePhaseDefinition = find_phase(stage, kind)
	if stage == null or phase == null:
		return null
	return AdventureBattleEnvironmentAdapter.build(stage, phase)

## 将 [param ids] 转成正式关卡名称，用于前置提示与钥匙来源。
static func node_names(ids: PackedStringArray) -> String:
	var names := PackedStringArray() # 只显示已登记的正式关卡。
	for id: String in ids:
		var number: int = AdventureStageRegistry.number_for_id(id) # 关卡身份反查，不推算编号。
		if number > 0:
			names.append(AdventureStageRegistry.display_name(number))
	return " / ".join(names)

## [param stage_number] 锁定时给出真实普通前置，而非通用线性提示。
static func unlock_hint(stage_number: int) -> String:
	if stage_number in [AdventureStageRegistry.MIDNIGHT_CITY, AdventureStageRegistry.CARNIVAL, AdventureStageRegistry.CLOCK_TOWER]:
		return "通关神殿终末并完成戴夫对话后开放。"
	var id: String = str(AdventureStageRegistry.stage_id(stage_number)) # 已登记的目标身份。
	if AdventureStageRegistry.WONDERLAND.has_node(id):
		return "先通关以下任一普通关卡：%s。" % node_names(AdventureStageRegistry.WONDERLAND.parents(id))
	return "请先通关上一关普通阶段。"

## [param id] 的钥匙来源文字，精确标注普通或噩梦阶段。
static func key_source_text(id: String) -> String:
	var names := PackedStringArray() # 可选来源列表。
	for source: Dictionary in AdventureStageRegistry.WONDERLAND.key_sources(id): # 反查唯一拓扑。
		var number: int = AdventureStageRegistry.number_for_id(source.id) # 稳定身份反查。
		if number > 0:
			names.append("%s·%s" % [AdventureStageRegistry.display_name(number), AdventureStageRegistry.WONDERLAND.phase_name(source.phase)])
	return " / ".join(names)
