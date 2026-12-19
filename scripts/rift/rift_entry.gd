## 开发验证入口。正式 Run 路线完成后由地图模式注册入口替换，不伪装普通关卡。
extends RefCounted
class_name RiftEntry

## 肉鸽独立的战斗动态资源计划。
const BattleResources = preload("res://scripts/rift/battle/rift_battle_resources.gd")

## [param transition] 来源地图的唯一切场器；只在编辑器构建内启用本原型。
static func open(transition: Node) -> bool:
	if not OS.has_feature("editor") or transition == null or not Global.save_service.is_current_profile_loaded():
		return false
	var catalog: RiftBuildCatalog = load("res://resources/rift/build/prototype_catalog.tres") as RiftBuildCatalog # 开发配置，不预载全部主题。
	var encounter: RiftEncounterDefinition = load("res://resources/rift/encounters/resting_plain_prototype.tres") as RiftEncounterDefinition # 当前唯一固定遭遇。
	if catalog == null or not catalog.is_valid() or encounter == null:
		return false
	return open_battle(transition, RiftBuildState.new(catalog), encounter, AdventureStageRegistry.RESTING_PLAIN)

## [param transition] 来源切场器；[param build] 本房间独立构筑；[param encounter] 固定遭遇；[param stage_number] 主题环境。
## [param settlement] 接收真实胜负与战后构筑，返回是否持久化成功；[param return_scene] 返回目标。
static func open_battle(transition: Node, build: RiftBuildState, encounter: RiftEncounterDefinition, stage_number: int,
		settlement: Callable = Callable(), return_scene: String = "res://scenes/adventure/wonderland_map.tscn",bridge: RiftRunBattleBridge=null) -> bool:
	var formal := bridge != null and bridge.is_formal() # 正式会话独占配乐，开发单场沿用主题原曲。
	var allowed: bool = formal if bridge != null else OS.has_feature("editor") # 正式房间由已绑定仓库授权；单场仍仅开发。
	if not allowed or transition == null or build == null or encounter == null or not Global.save_service.is_current_profile_loaded():
		return false
	encounter=encounter.freeze(build.combat_seed,build.catalog.enemy_threat,build.catalog.enemy_affixes) # 实际出生及预算共用冻结实例方案。
	var rejection: String=encounter.threat_rejection()
	if not rejection.is_empty():
		push_warning("Rift encounter: "+rejection)
		return false
	var stage: StageDefinition = AdventureStageRegistry.resolve(stage_number, not formal, false) # 独立房间不把冒险阶段模板留在进程缓存。
	var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage,encounter.environment_phase) if stage != null else null # 不启动原波次。
	if stage == null or phase == null:
		return false
	var level: ResourceLevelData = AdventureBattleEnvironmentAdapter.project_environment(stage.environment) # 全新运行参数，不修改注册资源。
	if level == null:
		return false
	var scene_path: String = stage.battle_scene if not stage.battle_scene.is_empty() else Global.main_scene_registry.MainScenesMap.get(level.game_sences, "") # 与冒险入口相同的场景注册回退。
	if scene_path.is_empty():
		return false
	if phase.board_definition != null:
		level.board_definition = phase.board_definition
	if phase.background_texture != null:
		level.battle_background_texture = phase.background_texture
	if formal: level.battle_music_profile = null
	else: RiftThemeEnvironment.apply_music(level,phase)
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.boss_type = CharacterRegistry.ZombieBossType.Null # 只由本局遭遇节点生成，不重复自动 Boss。
	level.win_on_boss_death = false
	level.game_round = 1
	level.can_choosed_card = false
	level.look_show_zombie = false
	level.is_day_sun = false
	level.is_lawn_mover = false
	level.is_shovel = false
	level.is_zombie_can_home = true
	# 主题入场加速沿用原生环境；旧单场保持关闭。
	if encounter.baseline_budget==0 and encounter.boss==null:
		level.accelerate_offscreen_zombies=false
	level.start_sun = 0
	level.all_pre_plant_data.clear()
	level.zombie_refresh_types.clear()
	level.battle_policy = RiftBattlePolicy.new(build, encounter, phase, settlement, return_scene,bridge)
	var paths: PackedStringArray = BattleResources.arrival_paths(build, encounter, level, formal) # 冻结遭遇替代原冒险首屏敌群。
	return transition.change_scene(scene_path, _commit.bind(level, formal), paths, 0.0, false)

## [param level] 只在切场接受后发布，不抢占原场景参数。
## [param formal] 标识已获仓库授权的正式房间；早于新场景的原生备战音乐。
static func _commit(level: ResourceLevelData, formal: bool) -> void:
	if formal: SoundManager.enter_rift_music()
	Global.game_para = level
