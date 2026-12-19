## 冒险关卡身份目录，统一解析专属配置与没落营地模板。
extends RefCounted
class_name AdventureStageRegistry

## 埃德加神殿的稳定关卡身份，剧情与试炼沿用真实阶段结算。
const EDGAR_TEMPLE_ID := &"zombie_island.edgar_temple"
## 终末阶段必须击败的僵王博士遭遇。
const EDGAR_DOCTOR_ID := &"zombie_island.edgar_temple.terminal.doctor"
## 致幻洋流正式编号，供初次开放与战场资源加载使用。
const PSYCHEDELIC_CURRENT: int = 101
## 圣堂正式编号，身份编号保持不变。
const ZOMBIE_CHURCH: int = 102
## 边境雪山正式编号，解锁由奇境拓扑决定。
const SNOW_MOUNTAINS: int = 103
## 安息平原正式编号，身份编号保持不变。
const RESTING_PLAIN: int = 104
## 花园飞艇沿用地图现有 garden_airship 锚点，安息平原继续使用 104。
const GARDEN_AIRSHIP: int = 105
## 蘑菇森林正式编号。
const MUSHROOM_FOREST: int = 106
## 废弃学校正式编号，身份编号保持不变。
const ABANDONED_SCHOOL: int = 107
## 冻土正式编号，复用原地图入口和钥匙身份。
const FROZEN_TUNDRA: int = 108
## 约翰兄弟熔炉正式编号。
const JOHN_FURNACE: int = 109
## 恶地正式编号，沿用现有奇境大陆存档顺序。
const BADLANDS: int = 110
## 不日城独立地区的首关编号，不占用奇境大陆节点与旧档顺序。
const MIDNIGHT_CITY: int = 201
## 今夜嘉年华独立剧场的首关编号，不改变其它地区的解锁链。
const CARNIVAL: int = 301
## 钟楼的独立地区编号，沿用航海图的远航许可。
const CLOCK_TOWER: int = 401
## 浮光为海图独立航线，存档编号与奇境拓扑无关。
const SUNLIT_STREAM: int = 501
## 阴霾独立登陆，参战队伍与其它海图目的地共用存档。
const HAZE: int = 601

## 僵尸岛地区存档 ID。
const REGION_ID := "zombie_island"
## 主线自然波与首领周期援军的刷新频率倍率。未列出的地区保留关卡原节奏。
const REGION_SPAWN_RATES: Dictionary[String, float] = {
	REGION_ID: 0.90,
	"wonderland": 0.80,
}
## 奇境大陆节点图仅包含轻量身份和关系，不加载战场。
const WONDERLAND = preload("res://scripts/adventure/wonderland_topology.gd")
## 没落营地自身使用模板的原始身份，并额外应用单关覆盖。
const FALLEN_CAMP_ID: StringName = &"zombie_island.fallen_camp"
## 地图编号对应的存档 ID 与关卡显示名称。
const STAGES: Dictionary[int, Dictionary] = {
	1: {"id": &"zombie_island.lawn", "name": "草坪"},
	2: {"id": FALLEN_CAMP_ID, "name": "没落营地"},
	3: {"id": &"zombie_island.grave_upstream", "name": "墓地上游"},
	4: {"id": &"zombie_island.grave_downstream", "name": "墓地下游"},
	5: {"id": &"zombie_island.sewer", "name": "下水道"},
	6: {"id": EDGAR_TEMPLE_ID, "name": "埃德加神殿"},
	PSYCHEDELIC_CURRENT: {"id": &"wonderland.psychedelic_current", "name": "致幻洋流"},
	ZOMBIE_CHURCH: {"id": &"wonderland.zombie_church", "name": "圣堂"},
	SNOW_MOUNTAINS: {"id": &"wonderland.snow_mountains", "name": "边境雪山"},
	RESTING_PLAIN: {"id": &"wonderland.resting_plain", "name": "安息平原"},
	GARDEN_AIRSHIP: {"id": &"wonderland.garden_airship", "name": "花园飞艇"},
	MUSHROOM_FOREST: {"id": &"wonderland.mushroom_forest", "name": "蘑菇森林"},
	ABANDONED_SCHOOL: {"id": &"wonderland.abandoned_school", "name": "废弃学校"},
	FROZEN_TUNDRA: {"id": &"wonderland.frozen_tundra", "name": "冻土"},
	JOHN_FURNACE: {"id": &"wonderland.john_furnace", "name": "约翰兄弟熔炉"},
	BADLANDS: {"id": &"wonderland.badlands", "name": "恶地"},
	MIDNIGHT_CITY: {"id": &"midnight_city.boulevard", "name": "不日城"},
	CARNIVAL: {"id": &"carnival.tonight", "name": "今夜嘉年华"},
	CLOCK_TOWER: {"id": &"clock_tower.ascent", "name": "钟楼"},
	HAZE: {"id": &"haze.front", "name": "阴霾"},
	SUNLIT_STREAM: {"id": &"sunlit_stream.drift", "name": "浮光"},
}
## 这些已有局部配置的僵尸岛关卡继续沿用原来的地区基底。
const LEGACY_ISLAND_STAGES: Array[StringName] = [
	&"zombie_island.grave_upstream", &"zombie_island.grave_downstream",
	&"zombie_island.sewer", &"zombie_island.edgar_temple",
]
## 兼容已有僵尸岛局部覆盖的原地区基底。
const LEGACY_ISLAND_BASE := "res://resources/adventure/stages/zombie_island_default.tres"
## 新关卡采用的通用战场、两阶段及 Boss 遭遇模板。
const DEFAULT_TEMPLATE := "res://resources/adventure/stages/templates/fallen_camp.tres"
## 单关完整配置目录，文件名由关卡 ID 派生。
const OVERRIDE_ROOT := "res://resources/adventure/stages/"
## 单关局部覆盖目录，与完整配置共用文件名规则。
const PARTIAL_OVERRIDES := "res://resources/adventure/stages/overrides/"
## 套用模板的跨地区关卡返回自己的地图；僵尸岛沿用会话默认返图。
const REGION_RETURN_SCENES: Dictionary[String, String] = {
	"wonderland": "res://scenes/adventure/wonderland_map.tscn",
}

## 仅缓存已经合并的私有模板；对外始终给独立副本，避免本局或预览污染下一次请求。
static var _resolved_templates: Dictionary[int, StageDefinition] = {}

## 从 [param id] 的稳定关卡身份取得存档地区。
static func region_for(id: StringName) -> String:
	return str(id).get_slice(".", 0)

## 返回 [param index] 对应的稳定关卡 ID，未登记的编号返回空值。
static func stage_id(index: int) -> StringName:
	return STAGES.get(index, {}).get("id", &"")

## 返回 [param index] 的本关噩梦钥匙 ID，保留草坪旧存档的物品 ID。
static func key_id(index: int) -> StringName:
	if index == 1:
		return &"lawn_nightmare_key"
	var id: StringName = stage_id(index) # 模板续战始终使用当前关卡身份。
	return StringName(str(id) + ".nightmare_key") if id != &"" else &""

## 返回 [param index] 的同地区前一关 ID，仅供僵尸岛线性解锁使用。
static func previous_stage_id(index: int) -> StringName:
	var previous: StringName = stage_id(index - 1) # 地区内连续登记的前一关。
	return previous if region_for(previous) == region_for(stage_id(index)) else &""

## 返回 [param index] 在地图及战斗结算中使用的显示名称。
static func display_name(index: int) -> String:
	var entry: Dictionary = STAGES.get(index, {}) # 语言键由登记身份确定，不能影响关卡身份。
	return Global.localization.text("stage.%s.name" % str(entry.get("id", "unknown")), str(entry.get("name", "未知关卡")))

## 返回 [param index] 的独立关卡配置；轻量地区模板在同一地图访问内复用。
## [param include_music] 为 false 时只取环境、阶段与阵容；原生关卡曲只在需要音乐的副本上读取。
## [param reuse_template] 为 false 时解析独立快照，不加入地图访问的长期模板缓存。
static func resolve(index: int, include_music: bool = true, reuse_template: bool = true) -> StageDefinition:
	var stage := _stage_copy(index) if reuse_template else _resolve_template(index) # 私有模板始终只存惰性曲目的路径，本次调用独占投影。
	if stage == null or not include_music:
		return stage
	_bind_music_profile(stage)
	bind_phase_music(stage)
	return stage

## 地图确认 [param index] 时环境适配器只需要曲目配置；实际音频由切场批次读取。
static func resolve_for_entry(index: int) -> StageDefinition:
	var stage := resolve(index, false) # 沿用相同模板和独立副本，不把音乐缓存写回模板。
	if stage != null:
		_bind_music_profile(stage)
	return stage

## 构建战场之前补全 [param stage] 直接使用的环境曲目配置。
static func _bind_music_profile(stage: StageDefinition) -> void:
	if stage.environment != null and not stage.environment.battle_music_profile_path.is_empty():
		stage.environment.battle_music_profile = load(stage.environment.battle_music_profile_path) as BattleMusicProfile

## 向 [param paths] 添加 [param stage] 实际需要的曲目。多阶段共用同一首时只申请一次。
static func append_phase_music(paths: PackedStringArray, stage: StageDefinition) -> void:
	for phase: StagePhaseDefinition in stage.phases: # 原地续战不重复切场，噩梦和首领也要在本批次覆盖。
		if phase.battle_music == null:
			_append_track(paths, phase.battle_music_path)
		if phase.boss_music == null:
			_append_track(paths, phase.boss_music_path)

## [param path] 是合法且尚未准备的项目音频才加入 [param paths]；未配置的旧关卡沿用原逻辑。
static func _append_track(paths: PackedStringArray, path: String) -> void:
	if path.begins_with("res://") and not paths.has(path) and ResourceLoader.exists(path):
		paths.append(path)

## 在切场批次仍持有资源时为 [param stage] 绑定音轨。无切场器的入口仍按原路径读取。
static func bind_phase_music(stage: StageDefinition) -> void:
	for phase: StagePhaseDefinition in stage.phases: # 保留旧资源直接绑定的音轨，仅补全惰性路径。
		if phase.battle_music == null and not phase.battle_music_path.is_empty():
			phase.battle_music = load(phase.battle_music_path) as AudioStream
		if phase.boss_music == null and not phase.boss_music_path.is_empty():
			phase.boss_music = load(phase.boss_music_path) as AudioStream

## 返回 [param index] 的独立配置；奇境大陆的专属美术由实际访问者持有，不进入长期模板缓存。
static func _stage_copy(index: int) -> StageDefinition:
	if region_for(stage_id(index)) == "wonderland":
		# 所有专属环境都遵循同一地区策略，避免新增关卡遗漏在手工黑名单之外。
		return _resolve_template(index)
	if not _resolved_templates.has(index):
		var resolved: StageDefinition = _resolve_template(index) # 首次请求才读取并合并本关资源。
		if resolved == null:
			return null
		_resolved_templates[index] = resolved
	return _resolved_templates[index].duplicate(true) as StageDefinition

## 显式丢弃解析缓存；[param index] 为零时清空全部关卡，否则仅刷新对应关卡。
## 已发布的本局副本保持有效，不会在战斗中被热更新修改。
static func invalidate_cache(index: int = 0) -> void:
	if index == 0:
		_resolved_templates.clear()
	else:
		_resolved_templates.erase(index)

## 开始一次地图访问；编辑器运行在重进地图时重读配置，发行包继续复用已解析模板。
static func begin_map_visit() -> void:
	if OS.has_feature("editor"):
		invalidate_cache()

## 返回 [param index] 解析所需的有序资源路径，供界面预备依赖；未知关卡返回空数组。
## 第一项是独立配置或继承基底，第二项（若有）是局部覆盖。
static func definition_paths(index: int) -> PackedStringArray:
	var id: StringName = stage_id(index) # 参数无效时不查询资源。
	if id == &"":
		return PackedStringArray()
	var file_name: String = str(id).replace(".", "_") + ".tres" # 完整配置与局部覆盖共用文件名。
	var override_path: String = OVERRIDE_ROOT + file_name # 完整配置优先且不与局部覆盖合并。
	if ResourceLoader.exists(override_path):
		return PackedStringArray([override_path])
	var partial_path: String = PARTIAL_OVERRIDES + file_name # 可选差异决定是否继承原地区基底。
	var has_partial: bool = ResourceLoader.exists(partial_path) # 缺少局部配置时继续沿用通用模板。
	var base_path: String = LEGACY_ISLAND_BASE if has_partial and id in LEGACY_ISLAND_STAGES else DEFAULT_TEMPLATE # 保留旧地区模板选择。
	return PackedStringArray([base_path, partial_path]) if has_partial else PackedStringArray([base_path])

## 解析 [param index] 的私有模板；完整关卡优先，局部覆盖按所用基底合并。
static func _resolve_template(index: int) -> StageDefinition:
	var paths := definition_paths(index) # 与只读预览共用精确的准备范围。
	if paths.is_empty():
		return null
	var id: StringName = stage_id(index) # 关卡副本与存档使用同一身份。
	var base_path: String = paths[0] # 第一项即正式配置或可继承基底。
	if base_path != LEGACY_ISLAND_BASE and base_path != DEFAULT_TEMPLATE:
		# 地图访问显式失效后重新读覆盖资源，保留编辑器重进地图刷新约定。
		var override: StageDefinition = ResourceLoader.load(
			base_path, "", ResourceLoader.CACHE_MODE_IGNORE) as StageDefinition # 本关完整资源，保持作者指定的阶段与钥匙。
		if override == null or override.stage_id != id:
			push_error("关卡覆盖资源 ID 错误：" + base_path)
			return null
		_apply_wonderland_topology(override)
		return override
	var use_legacy_base: bool = base_path == LEGACY_ISLAND_BASE # 旧地区阶段有完整的原生掉落与遭遇。
	var stage: StageDefinition = ResourceLoader.load( # 跳过主资源缓存，为当前编号创建独立基底。
		base_path, "", ResourceLoader.CACHE_MODE_IGNORE) as StageDefinition
	if stage == null:
		return null
	var template_id: StringName = stage.stage_id # 保留模板身份以同步改写 Boss 及事件引用。
	stage.stage_id = id
	stage.nightmare_key_id = key_id(index)
	for phase: StagePhaseDefinition in stage.phases: # 两套基底均声明普通和噩梦阶段。
		if not use_legacy_base:
			# 阶段掉落表来自外部资源，先复制再为当前关卡写入掉落与 ID。
			phase.drop_table = phase.drop_table.duplicate(true) as DropTable
			for event: StageEventDefinition in phase.events: # 事件掉落表同样属于本关快照。
				if event.action_drop_table != null:
					event.action_drop_table = event.action_drop_table.duplicate(true) as DropTable
		if id == template_id:
			continue
		var suffix := "normal" if phase.kind == StagePhaseDefinition.Kind.NORMAL else "nightmare" # 既有存档的阶段后缀。
		phase.phase_id = StringName(str(id) + "." + suffix)
		phase.wave_profile.profile_id = StringName(str(phase.phase_id) + ".waves")
		phase.drop_table.table_id = StringName(str(phase.phase_id) + ".drops")
		for band: WaveBandDefinition in phase.wave_profile.bands: # 波段按起始波次获得本关身份。
			band.band_id = StringName(str(phase.phase_id) + ".wave_" + str(band.first_wave))
	if not use_legacy_base and id != template_id:
		_prepare_fallback_stage(stage, template_id)
	if paths.size() > 1:
		var partial_path: String = paths[1] # 对应当前基底的显式局部覆盖。
		# 模板缓存未命中时重读单关覆盖，避免编辑器刷新后旧 Boss 残留。
		var partial: AdventureStageOverride = ResourceLoader.load( # 只将显式声明的差异应用到基底。
			partial_path, "", ResourceLoader.CACHE_MODE_IGNORE) as AdventureStageOverride
		if partial == null or not partial.apply(stage):
			push_error("关卡覆盖资源无效：" + partial_path)
			return null
	_apply_wonderland_topology(stage)
	return stage

## 为套用营地模板的 [param stage] 配置返图和续战，并将 [param template_id] 的 Boss 事件关联到本关。
static func _prepare_fallback_stage(stage: StageDefinition, template_id: StringName) -> void:
	stage.return_scene = REGION_RETURN_SCENES.get(region_for(stage.stage_id), "")
	var template_prefix: String = str(template_id) + "." # 只改写模板自身命名空间下的资源 ID。
	var stage_prefix: String = str(stage.stage_id) + "." # 本关独立的任务与遭遇身份。
	for phase: StagePhaseDefinition in stage.phases: # 补完续战来源，并同步 Boss 遭遇与触发事件。
		if phase.kind == StagePhaseDefinition.Kind.NORMAL and not WONDERLAND.has_node(str(stage.stage_id)):
			var key_drop := DropEntryDefinition.new() # 每次普通清场可获得本局续战所需的钥匙。
			key_drop.entry_id = StringName(str(phase.phase_id) + ".nightmare_key_drop")
			key_drop.rule = DropEntryDefinition.Rule.GUARANTEED
			key_drop.asset_kind = DropEntryDefinition.AssetKind.KEY
			key_drop.asset_id = stage.nightmare_key_id
			key_drop.quantity_min = stage.nightmare_key_count
			key_drop.quantity_max = stage.nightmare_key_count
			phase.drop_table.entries.append(key_drop)
		for encounter: BossEncounterDefinition in phase.boss_encounters: # 击败事件以本关遭遇 ID 上报任务。
			encounter.encounter_id = StringName(str(encounter.encounter_id).replace(template_prefix, stage_prefix))
		for event: StageEventDefinition in phase.events: # 同步事件身份与它引用的遭遇。
			event.event_id = StringName(str(event.event_id).replace(template_prefix, stage_prefix))
			event.encounter_id = StringName(str(event.encounter_id).replace(template_prefix, stage_prefix))
			if event.action == StageEventDefinition.Action.BEGIN_BOSS_ENCOUNTER:
				event.action_target_id = StringName(str(event.action_target_id).replace(template_prefix, stage_prefix))

## 将唯一拓扑投影到 [param stage] 的胜利事件与续战规则。
## 掉落走原 BATTLE_END 账本；噩梦回退普通掉落表时不会误发其他阶段钥匙。
static func _apply_wonderland_topology(stage: StageDefinition) -> void:
	var id: String = str(stage.stage_id) # 正式关卡身份。
	if not WONDERLAND.has_node(id):
		return
	stage.nightmare_key_use = StageDefinition.KeyUse.CONSUME
	for phase: StagePhaseDefinition in stage.phases: # 普通和噩梦分别查询产出边。
		var slug: String = "normal" if phase.kind == StagePhaseDefinition.Kind.NORMAL else ("nightmare" if phase.kind == StagePhaseDefinition.Kind.NIGHTMARE else "")
		var targets: PackedStringArray = WONDERLAND.key_targets(id, slug) # 当前阶段固定钥匙产出。
		if targets.is_empty():
			continue
		var table := DropTable.new() # 独立事件表，不混入配方保底及概率池。
		table.table_id = StringName(str(phase.phase_id) + ".node_keys")
		for target: String in targets: # 每种钥匙固定一把，允许重复获取。
			var entry := DropEntryDefinition.new() # 沿用普通静态奖励条目。
			entry.entry_id = StringName(str(table.table_id) + "." + target)
			entry.rule = DropEntryDefinition.Rule.GUARANTEED
			entry.asset_kind = DropEntryDefinition.AssetKind.KEY
			entry.asset_id = StringName(WONDERLAND.key_id(target))
			entry.quantity_min = 1
			entry.quantity_max = 1
			entry.cap_quantity_at_max = true
			table.entries.append(entry)
		var event := StageEventDefinition.new() # 只在本阶段正式清场时结算。
		event.event_id = StringName(str(phase.phase_id) + ".node_keys_on_clear")
		event.trigger = StageEventDefinition.Trigger.BATTLE_END
		event.order = 100
		event.repeat_rule = StageEventDefinition.RepeatRule.ONCE_PER_PHASE
		event.action = StageEventDefinition.Action.REQUEST_DROP
		event.action_drop_table = table
		phase.events.append(event)

## 按 [param id] 反查已登记的正式编号，未知身份返回0。
static func number_for_id(id: String) -> int:
	for index: int in STAGES:
		if str(stage_id(index)) == id:
			return index
	return 0
