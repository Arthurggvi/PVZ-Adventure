## 肉鸽独立的战斗动态资源计划：备战清单与开战租约分别对应实际玩法权限。
## 不创建资源缓存，不实例化角色；原生注册表和切场管线继续持有资源。
extends RefCounted

## 共享原生弹体闭包；模式只提供自身权威候选目录。
const ProjectilePlan = preload("res://scripts/ui/transitions/battle_projectile_plan.gd")

## [param build] 本房间真实构筑，[param encounter] 已冻结遭遇，[param level] 已投影环境，[param formal] 是否独占乱流音乐。
## 备战允许库存全部合法基座部署；切场同时准备原生场景和静态美术模板。
static func arrival_paths(build: RiftBuildState, encounter: RiftEncounterDefinition, level: ResourceLevelData, formal: bool) -> PackedStringArray:
	var paths := ConstLevelData.environment_paths(level.game_BG, level.battle_background_texture == null, level.is_fog)
	paths.append_array(projectile_paths(build, encounter.auto_lily))
	for uid: String in build.base_ids(): # 所有可布阵的库存基座，避免首次拖放同步加载大图集。
		var species: int = int(build.base_definition(uid).species) # 权威物种。
		_plant_paths(paths, species, true)
	if encounter.auto_lily:
		_plant_paths(paths, CharacterRegistry.PlantType.P017LilyPad, true)
	if encounter.graves > 0:
		_append_path(paths, TombStoneManager.ATTACKABLE_GRAVE_PATHS[&"pvz2"])
	for entry: Dictionary in encounter.enemies: # 冻结后真实出场的敌军。
		_zombie_path(paths, int(entry.species))
		if "split" in entry.get("affixes",[]):
			_zombie_path(paths, CharacterRegistry.ZombieType.Z001Norm)
	if encounter.boss != null:
		if encounter.boss.boss_type == CharacterRegistry.ZombieBossType.ZB003WhiteDuke:
			_append_path(paths, TombStoneManager.ATTACKABLE_GRAVE_PATHS[TombStoneManager.WHITE_DUKE_GRAVE_KIND])
		var info: Dictionary = CharacterRegistry.ZombieBossInfo.get(encounter.boss.boss_type, {}) # 本场真实 Boss。
		_append_path(paths, info.get(CharacterRegistry.ZombieBossInfoAttribute.BossScenes))
		for species: int in encounter.boss.summon_zombie_weights: # 原生遭遇控制器的有效周期援军也应在进场时准备。
			if int(encounter.boss.summon_zombie_weights[species]) > 0:
				_zombie_path(paths, species)
	if not formal:
		_append_path(paths, ConstLevelData.GameBGMMap[level.game_BGM])
		_append_path(paths, ConstLevelData.GameBGMMap[ConstLevelData.GameBGM.Boss])
	return paths

## [param build] 本房冻结库存，[param auto_lily] 主题自动承托。
## 备战可自由换装，故保留全部已持有卡、原生基座、乱流池、破甲飞刺；嫁接只移植效果，不换弹体。
## 不在开战时强行清除可能仍被其他原生机制持有的场景。
static func projectile_paths(build: RiftBuildState, auto_lily: bool) -> PackedStringArray:
	var base_sources: Array[Dictionary] = [] # 原生攻击、灰烬、替补和繁殖均来自真实持有基座。
	for uid: String in build.base_ids():
		base_sources.append({"plant_type": int(build.base_definition(uid).species)})
	if auto_lily:
		base_sources.append({"plant_type": int(CharacterRegistry.PlantType.P017LilyPad)})
	var ammo_types: Array[int] = [] # 所有可装弹，不只当前已装备的槽。
	for uid: String in build.projectile_ids():
		var card: Dictionary = build.inventory.card(uid) # 不消费随机种子，读取实际改造。
		var definition: Dictionary = build.catalog.projectiles.get(str(card.definition), {})
		if definition.is_empty():
			return BulletRegistry.battle_paths()
		ammo_types.append(int(definition.bullet))
		var mods: Dictionary = card.get("event_mods", {}) # 乱流事件会替换弹身和固有效果。
		if mods.has("chaos"):
			var index: int = int(mods.chaos) # 已校验的权威候选池索引。
			if index < 0 or index >= RiftEventCardMods.CHAOS.size():
				return BulletRegistry.battle_paths()
			for id: String in RiftEventCardMods.CHAOS[index]:
				if not build.catalog.projectiles.has(id):
					return BulletRegistry.battle_paths()
				ammo_types.append(int(build.catalog.projectiles[id].bullet))
	# 破甲飞刺可经词条继承、刻印或复合魔典触发，统一保留唯一额外弹种。
	if not build.catalog.projectiles.has("spike"):
		return BulletRegistry.battle_paths()
	ammo_types.append(int(build.catalog.projectiles["spike"].bullet))
	return ProjectilePlan.paths(base_sources, ammo_types)

## [param build] 成功提交的构筑，[param encounter] 当前遭遇，[param has_reserve] 本场是否存在可触发替补的词条。
## 保留布阵、灰烬、自动承托和替补候选。复制与复生沿用在场物种，其它原生生成继续走按需入口。
static func active_plant_species(build: RiftBuildState, encounter: RiftEncounterDefinition, has_reserve: bool) -> Dictionary:
	var retained: Dictionary = {} # 只记录身份，不持有资源。
	for uid: String in build.base_ids(): # 本次开战后仍可实际生成的永久卡。
		var definition: Dictionary = build.base_definition(uid) # 权威灰烬与物种身份。
		if has_reserve or not build.cell_for(uid).is_empty() or bool(definition.get("ash", false)):
			retained[int(definition.species)] = true
	if encounter.auto_lily:
		retained[int(CharacterRegistry.PlantType.P017LilyPad)] = true
	return retained

## [param paths] 本次清单，[param species] 原生植物编号，[param board_preview] 是否需要已部署静态棋盘美术。
static func _plant_paths(paths: PackedStringArray, species: int, board_preview: bool) -> void:
	var info: Dictionary = CharacterRegistry.PlantInfo[species] # 场景和条件由原生注册表统一登记。
	for key: int in [CharacterRegistry.PlantInfoAttribute.PlantScenes, CharacterRegistry.PlantInfoAttribute.PlantConditionResource]:
		_append_path(paths, info.get(key))
	if board_preview:
		var reference := ResourceCardReference.create(ResourceCardReference.CardType.Plant, species) # 每个可布阵物种都在到达前准备。
		_append_path(paths, AllCards.get_template_path(reference))

## [param paths] 本次清单，[param species] 已冻结敌人或实际召唤物种。
static func _zombie_path(paths: PackedStringArray, species: int) -> void:
	var info: Dictionary = CharacterRegistry.ZombieInfo[species] # 原生出生工厂身份。
	_append_path(paths, info.get(CharacterRegistry.ZombieInfoAttribute.ZombieScenes))

## [param paths] 动态依赖清单，[param value] 注册表中的可选路径；只去重，不加载。
static func _append_path(paths: PackedStringArray, value: Variant) -> void:
	if value is String and not value.is_empty() and not paths.has(value):
		paths.append(value)
