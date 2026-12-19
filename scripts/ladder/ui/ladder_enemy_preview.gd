## 只读准备当前楼层的敌人卡。翻层立即撤销旧批次，留给共用加载器回收线程。
extends Node

## 桌面异步及 Android 分帧都使用现有资源批次。
const ResourceBatch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 首领卡沿用正式名称；美术路径由共用小图目录准备。
const BOSS_NAMES := {
	CharacterRegistry.ZombieBossType.ZB001Doctor: "僵王博士",
	CharacterRegistry.ZombieBossType.ZB002BlackGeneral: "黑将军",
	CharacterRegistry.ZombieBossType.ZB003WhiteDuke: "白爵士",
	CharacterRegistry.ZombieBossType.ZB004MingLantern: "明灯",
	CharacterRegistry.ZombieBossType.ZB005Savior: "救主",
	CharacterRegistry.ZombieBossType.ZB006Cailleach: "妇人（凯莱赫）",
	CharacterRegistry.ZombieBossType.ZB007SkyDuke: "苍穹公爵",
	CharacterRegistry.ZombieBossType.ZB008John: "约翰",
	CharacterRegistry.ZombieBossType.ZB009Joe: "乔",
}
## 只准备当前楼层的独立肖像，无需加载首领行动或出场演出。
const BossArt = preload("res://scripts/adventure/ui/boss_portrait_art.gd")
## 预览与冒险图鉴共用静态卡面及等阶纹理清单。
const PreviewResources = preload("res://scripts/adventure/ui/ui_resource_paths.gd")
## 与卡槽数量一致的代表性物种上限。
const CARD_COUNT := 4
## 楼层快速连点的合并窗口，单位真实毫秒。
const SETTLE_MSEC := 85

## 当前 [param number] 的 [param rows] 准备完毕；空数组表示无法取得本层预览。
signal prepared(number: int, rows: Array[Dictionary])

## 当前待解析楼层；取消会清空。
var _floor: LadderFloorDefinition
## 只有最新选择可以在此期限之后开始准备。
var _start_at := 0
## 当前批次先准备关卡定义，再准备本页头像；没有并行的天梯专属批次。
var _batch: RefCounted
## 仅在头像准备时持有此列表。
var _rows: Array[Dictionary] = []
## 已完成阵容解析，仅等待头像资源。
var _loading_art := false

## 未选择楼层时不占用逐帧调用。
func _ready() -> void:
	set_process(false)

## 为 [param floor] 开始只读准备；所有旧结果立即失效。
func request(floor: LadderFloorDefinition) -> void:
	cancel()
	_floor = floor
	_start_at = Time.get_ticks_msec() + SETTLE_MSEC
	set_process(true)

## 切层和离场共用取消；已提交的资源请求由统一批次后台回收。
func cancel() -> void:
	if _batch != null:
		_batch.abandon()
	_batch = null
	_floor = null
	_rows = []
	_loading_art = false
	set_process(false)

## 轮询唯一批次；[param _delta] 不参与计时，暂停或倍速也不会改变合并窗口。
func _process(_delta: float) -> void:
	if _floor == null or Time.get_ticks_msec() < _start_at:
		return
	if _batch == null:
		var paths := AdventureStageRegistry.definition_paths(_floor.stage_number) # 仅当前层的正式配置路径。
		if not _begin(paths):
			_publish([])
		return
	var status: int = _batch.poll() # 到达终态后才读取资源。
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	if _loading_art:
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_bind_ready_art()
		# 失败时仍交付名称与等阶，但不会让详情同步补读被放弃的资源。
		_publish(_rows)
	elif status == ResourceLoader.THREAD_LOAD_LOADED:
		_stage_ready()
	else:
		_publish([])

## 提交 [param paths] 并约束单个页面预览等待时间。
func _begin(paths: PackedStringArray) -> bool:
	if paths.is_empty():
		return false
	_batch = ResourceBatch.new()
	return _batch.start(paths, 8000) == OK

## 从已准备的关卡依赖构造当前层的正版出怪投影；下一阶段只准备将要显示的头像。
func _stage_ready() -> void:
	var plan := LadderEncounterPlan.resolve(_floor.number, false) # 不补载可选音乐。
	_batch = null
	if plan == null:
		_publish([])
		return
	_rows = _markers(plan)
	_loading_art = true
	var paths := _art_paths(_rows) # 仅当前四张头像的有效资源路径。
	if not _begin(paths):
		_publish(_rows)

## 只为已经完成的头像批次交付实际资源；渲染层不会为缺失项发出同步读取。
func _bind_ready_art() -> void:
	for row: Dictionary in _rows: # 准备清单和展示用的是同一物种条目。
		var path: String = row.get("art_path", "") # 无有效美术配置时只渲染徽章。
		if not path.is_empty():
			row["art"] = _batch.get_resource(path)

## 交付 [param rows] 时保留本轮强引用；接收方在同帧建立自己的像素视图。
func _publish(rows: Array[Dictionary]) -> void:
	var number := _floor.number # 属于最后一次确认选中的请求。
	set_process(false)
	prepared.emit(number, rows)
	cancel()

## 从 [param plan] 的真实遭遇取首领与自然敌群。物种较少时展示本层实际会出现的其他等阶。
static func _markers(plan: LadderEncounterPlan) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 展示计划，不保存战场实例。
	var tiers: Dictionary[int, Array] = {} # 按物种保留实战允许的独立等阶。
	for kind: int in plan.floor.bosses: # 首领优先占用最左侧卡槽。
		result.append({"species": kind, "rank": 0, "boss": true})
	if plan.continuous != null:
		for candidate: Dictionary in plan.continuous.candidates: # 真实无波刷怪池，顺序与出场候选一致。
			_add_tier(tiers, candidate.species, StringName(candidate.tier))
	else:
		for entry: Dictionary in AdventureStageRoster.entries(plan.phase): # 共用实际波段、预排组、增援和事件名单。
			var species: int = entry.type # 标记的是角色物种，而非刷怪行。
			if species == CharacterRegistry.ZombieType.Z002Flag:
				continue
			if entry.tiers.is_empty():
				_add_tier(tiers, species, &"base") # 未显式分级的事件出生按基础阶展示。
			for id: StringName in entry.tiers: # 单物种覆盖时只显示实际上场的等阶。
				_add_tier(tiers, species, id)
	for species: int in tiers: # 同物种最高实际阶优先，先尽量覆盖不同物种。
		if result.size() >= CARD_COUNT:
			return result
		var ranks: Array = tiers[species] # 对该物种的唯一等阶按大小排序。
		ranks.sort()
		result.append({"species": species, "rank": ranks.pop_back(), "boss": false})
	for species: int in tiers: # 敌种不足时才补同物种其余等阶。
		for rank: int in tiers[species]: # 至多补齐剩余卡槽。
			if result.size() >= CARD_COUNT:
				return result
			result.append({"species": species, "rank": rank, "boss": false})
	return result

## 在 [param roster] 的 [param species] 中加入合法的 [param id]，将阶级转为显示星数。
static func _add_tier(roster: Dictionary[int, Array], species: int, id: StringName) -> void:
	var rank := LadderTierPolicy.ORDER.find(id) + 1 # 阶级目录的下标从零起。
	if rank < 1:
		return
	var ranks: Array = roster.get(species, []) # 同一物种可在多批次重复出现。
	if not ranks.has(rank):
		ranks.append(rank)
		roster[species] = ranks

## 返回 [param rows] 使用的静态卡面与独立头像路径，不准备实战角色。
static func _art_paths(rows: Array[Dictionary]) -> PackedStringArray:
	var paths := PackedStringArray() # 有界去重，仅准备用于本页的资源。
	for row: Dictionary in rows: # 在读任何卡面之前确定本轮四个身份。
		var species: int = row.species # 类别内稳定编号，可和另一类别数值相同。
		if not row.boss:
			var sources := PreviewResources.character("zombie", species, int(row.rank), false) # 第一项为静态模板或图鉴的注册场景回退。
			if not sources.is_empty():
				row["art_path"] = sources[0]
				paths.append_array(sources)
			continue
		row["title"] = BOSS_NAMES.get(species, "僵王博士")
		var portrait: String = BossArt.path_for(species) # 只读与当前楼层首领匹配的独立小图。
		if not portrait.is_empty() and ResourceLoader.exists(portrait):
			row["art_path"] = portrait
			paths.append(portrait)
			continue
		var reference := ResourceCardReference.create(ResourceCardReference.CardType.ZombieBoss, species) # 静态首领模板处理没有独立图鉴头像的情况。
		var path := AllCards.get_template_path(reference) # 仅准备该首领的静态原画。
		if not path.is_empty() and ResourceLoader.exists(path):
			row["art_path"] = path
			paths.append(path)
	return paths
