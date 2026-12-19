## 冒险战场首屏的动态依赖清单；从现有注册表读取路径，不拥有第二份资源缓存。
extends RefCounted

## 只复用库存快照的纯路径查询，不依赖任何窗口或预览实例。
const ResourcePaths = preload("res://scripts/adventure/ui/ui_resource_paths.gd")
## 原生弹体的保守依赖闭包。
const ProjectilePlan = preload("res://scripts/ui/transitions/battle_projectile_plan.gd")
const BakedPlan = preload("res://scripts/ui/transitions/baked_zombie_resource_plan.gd")
## 拆分当关原本必读的外部动画；复用切场读取闸门与总时限。
const ResourceBatch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 熔炉关随发行内容选择性打包，只有实际请求对应遭遇时才解析它的准备器。
const FURNACE_WARM_PATH := "res://scripts/adventure/john_furnace/furnace_boss_warm.gd"
## 探险家和火把演出共用角色注册表的场景路径，供续战与吞墓者援军预热。
const EXPLORER_SCENE: String = CharacterRegistry.ZombieInfo[CharacterRegistry.ZombieType.Z027Explorer][
	CharacterRegistry.ZombieInfoAttribute.ZombieScenes]

## 汇总 [param level] 进入选卡及僵尸预览所需资源；本函数只查询元数据。
static func paths(level: ResourceLevelData, phase: StagePhaseDefinition = null) -> PackedStringArray:
	var result := PackedStringArray([
		"res://scenes/card_slot/card_slot_norm.tscn",
		"res://assets/audio/BGM/choose_card.mp3",
	]) # 当前冒险适配器使用普通选卡；其它模式仍由各自入口声明。
	result.append_array(ConstLevelData.environment_paths(level.game_BG, level.battle_background_texture == null, level.is_fog))
	result.append(SceneRegistry.PATHS[&"CARD_CANDIDATE_CONTAINER"])
	result.append(ConstLevelData.GameBGMMap[level.game_BGM])
	result.append(ConstLevelData.GameBGMMap[ConstLevelData.GameBGM.Boss])
	var cards: Array[Dictionary] = [] # 无真实背包候选的模式只按实际用卡加载卡面。
	if level.battle_policy == null or level.battle_policy.uses_inventory_candidates():
		cards = Global.adventure_inventory.list_cards() # 同一快照覆盖卡面、星章和最高转职外观。
	result.append_array(ProjectilePlan.native_paths(level, cards))
	ResourcePaths.inventory_rows(result, cards)
	for card: Dictionary in cards: # 费用条件与动态外观采用同一批库存快照。
		var plant_type: int = int(card["plant_type"]) # 卡实例身份对应的植物元数据。
		var info: Dictionary = Global.character_registry.PlantInfo.get(plant_type, {}) # 费用读取不需要角色场景。
		_append_path(result, info.get(CharacterRegistry.PlantInfoAttribute.PlantConditionResource, ""))
		if plant_type == CharacterRegistry.PlantType.P012GraveBuster and card.get("promotion_4", "") == "promotion_grave_dead":
			_append_path(result, EXPLORER_SCENE) # 此分支可在普通敌群之外直接生成探险家友军。
	var split_city := level.board_definition != null and level.board_definition.board_id == &"midnight_city.boulevard" # 仅拆实测城市敌群。
	for zombie_type: int in level.zombie_refresh_types: # 只准备当前阶段实际展示的物种。
		var info: Dictionary = Global.character_registry.ZombieInfo.get(zombie_type, {}) # 原注册表仍是唯一身份权威。
		var scene: String = info.get(CharacterRegistry.ZombieInfoAttribute.ZombieScenes, "") # 派生敌人沿用原生基底动画。
		if split_city and not result.has(scene):
			result.append_array(ResourceBatch.animation_inputs(scene, true))
		_append_path(result, scene)
	if phase != null:
		result.append_array(BakedPlan.paths(phase))
		for encounter: BossEncounterDefinition in phase.boss_encounters: # 只读这次请求的阶段，原地重开也遵循相同入口。
			if encounter != null and encounter.boss_type in [CharacterRegistry.ZombieBossType.ZB008John, CharacterRegistry.ZombieBossType.ZB009Joe]:
				var preparation: Script = load(FURNACE_WARM_PATH) # 演出目录和资源由熔炉关自己的注册表维护。
				if preparation != null:
					result.append_array(preparation.paths(phase))
				break
	return result

## [param target] 已含当前阶段的敌群。从 [param first_kind] 开始补齐 [param phases] 的墓碑和续战首次出现的探险家。
static func append_phase_paths(target: PackedStringArray, phases: Array[StagePhaseDefinition], first_kind: StagePhaseDefinition.Kind) -> void:
	for phase: StagePhaseDefinition in phases: # 重开从选定阶段开始，之前的阶段不会回放。
		if phase == null or phase.kind < first_kind:
			continue
		if phase.kind > first_kind and not target.has(EXPLORER_SCENE) \
				and AdventureStageRoster.zombie_types(phase).has(CharacterRegistry.ZombieType.Z027Explorer):
			target.append(EXPLORER_SCENE) # 普通阶段原地转噩梦，不会再经过切场预热。
		var natural: bool = phase.gravestone_rules != null # 自然波次规则和显式事件都生成普通可攻击墓碑。
		for event: StageEventDefinition in phase.events: # 有些无周期规则的关卡会在指定波次生成墓碑。
			if event != null and event.action == StageEventDefinition.Action.SPAWN_TOMBSTONES:
				natural = true
				break
		if natural:
			_append_path(target, TombStoneManager.ATTACKABLE_GRAVE_PATHS[&"pvz2"])
		for encounter: BossEncounterDefinition in phase.boss_encounters: # 白爵士技能使用独立的继承场景。
			if encounter != null and encounter.boss_type == CharacterRegistry.ZombieBossType.ZB003WhiteDuke:
				_append_path(target, TombStoneManager.ATTACKABLE_GRAVE_PATHS[TombStoneManager.WHITE_DUKE_GRAVE_KIND])

## 将 [param value] 的有效非空资源路径追加到 [param target]，不触发资源解析。
static func _append_path(target: PackedStringArray, value: Variant) -> void:
	if value is String and not value.is_empty() and not target.has(value):
		target.append(value)

## [param game] 已确认且收起原生候选页的单轮战场；[param cards] 为冻结配方的真实卡。
## 邮差从全库存派卡；转职/未知生成闭包采用保守保留，不清除其他资源拥有者。
static func commit_selection(game: MainGameManager, cards: Array[Card]) -> void:
	if not ProjectilePlan.is_closed_native_selection(game.game_para) or not AdventureCombatAccess.owns_combat(game.game_para):
		return
	var snapshots: Array[Dictionary] = [] # 权威确认已把快照安装在出战卡实例。
	for card: Card in cards:
		var snapshot: Dictionary = card.battle_card_data
		if snapshot.is_empty():
			return
		snapshots.append(snapshot)
	if snapshots.is_empty():
		return
	var skills: CharacterSkillLoadout = AdventureSession.character_skill_loadout_for(game.game_para)
	if skills != null and skills.character_id() == &"rainy_postman_miro":
		snapshots = Global.adventure_inventory.list_cards() # 临时派送允许任意背包物种。
	Global.bullet_registry.release_unused_battle_paths(game, ProjectilePlan.native_paths(game.game_para, snapshots))
	if not ProjectilePlan.has_open_plant_sources(snapshots):
		var species: Dictionary = {} # 不预热额外场景，仅撤销旧备战强引用。
		for snapshot: Dictionary in snapshots:
			species[int(snapshot.plant_type)] = true
		Global.character_registry.release_unused_plant_scenes(game, species)

## [param game] 通过续战事务保留的同一战场，[param completed] 为刚清场的阶段。
## 只在剩余阶段均为已核准的普通敌群、且卡组无开放生成时收回已结束的敌方根场景租约。
static func release_completed_enemy_roots(game: MainGameManager, completed: StagePhaseDefinition) -> void:
	if not ProjectilePlan.is_closed_native_selection(game.game_para):
		return
	var stage: StageDefinition = AdventureSession.active_stage
	var current: StagePhaseDefinition = AdventureSession.active_phase
	if stage == null or current == null or completed == null or completed.kind >= current.kind:
		return
	var skills: CharacterSkillLoadout = AdventureSession.character_skill_loadout_for(game.game_para)
	if (skills != null and skills.character_id() == &"rainy_postman_miro") or ProjectilePlan.has_open_plant_sources(AdventureSession.battle_loadout):
		return
	var living := PackedStringArray() # 活着的魅惑单位仍有生成及资源持有权。
	for unit: Zombie000Base in game.zombie_manager.all_zombies_1d:
		if is_instance_valid(unit) and not unit.is_queued_for_deletion():
			living.append(unit.scene_file_path)
			living.append(_zombie_root(int(unit.zombie_type)))
	var retired: PackedStringArray = retired_enemy_paths(completed, stage.phases, current.kind, living)
	Global.character_registry.release_completed_enemy_roots(game, retired)
	# 此处只核准已结束阶段也没有 Boss/特殊生产者的外观；未知在途CPU准备仍保守保留。
	if completed.boss_encounters.is_empty() and _closed_enemy_roster(completed):
		game.zombie_manager.retire_completed_appearances(retired)

## [param completed] 已结束阶段，[param phases] 完整关卡，[param first_kind] 当前阶段起点，[param living] 当前单位根路径。
## 纯路径差集；后续存在未核准的召唤者时不作推断。
static func retired_enemy_paths(completed: StagePhaseDefinition, phases: Array[StagePhaseDefinition],
		first_kind: StagePhaseDefinition.Kind, living: PackedStringArray) -> PackedStringArray:
	var retained: Dictionary = {_zombie_root(1): true, _zombie_root(2): true} # 原生普通及旗帜波隐式来源。
	var has_future := false
	for path: String in living:
		retained[path] = true
	for phase: StagePhaseDefinition in phases:
		if phase == null or phase.kind < first_kind:
			continue
		has_future = true
		if not phase.boss_encounters.is_empty():
			return PackedStringArray()
		for species: int in AdventureStageRoster.zombie_types(phase):
			if species < 1 or species > 8:
				return PackedStringArray()
			retained[_zombie_root(species)] = true
	if not has_future:
		return PackedStringArray()
	var retired := PackedStringArray()
	for species: int in AdventureStageRoster.zombie_types(completed):
		var path: String = _zombie_root(species)
		if not path.is_empty() and not retained.has(path) and not retired.has(path):
			retired.append(path)
	return retired

## [param species] 原生普通僵尸身份，仅查权威路径。
static func _zombie_root(species: int) -> String:
	return str(CharacterRegistry.ZombieInfo.get(species, {}).get(CharacterRegistry.ZombieInfoAttribute.ZombieScenes, ""))

## [param phase] 只包含已核准的普通敌人，不推断载具、复活、召唤等生产链。
static func _closed_enemy_roster(phase: StagePhaseDefinition) -> bool:
	for species: int in AdventureStageRoster.zombie_types(phase):
		if species < 1 or species > 8:
			return false
	return true
