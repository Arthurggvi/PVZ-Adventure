## 通过本局调度器分帧准备下一波可能用到的原生外观。实际波次和出生不等待本任务。
extends RefCounted

## 复用现有的战场资源批次、树外装配和后台动画复制。只交付完整结果。
const Preparation = preload("res://scripts/character/zombie_boss/shared/furnace_boss_support_assets.gd")
## 使用当前战场已有的加载与准备额度。
const WorkBudget = preload("res://scripts/manager/zombie_manager/battle_frame_work_budget.gd")
## 基础物种优先使用入场时已经驻留的编译包。
const Catalog = preload("res://scripts/adventure/zombie_baked_catalog.gd")
## 没有离线编译包的水上原生骨架。仅为已排入下一波的基础装扮安排分件与动画整理。
const WATER_RIGS := [
	CharacterRegistry.ZombieType.Z012Snorkle, CharacterRegistry.ZombieType.Z067Angler,
	CharacterRegistry.ZombieType.Z068Punter, CharacterRegistry.ZombieType.Z069LotusImp,
	CharacterRegistry.ZombieType.Z070FireflyCatcher, CharacterRegistry.ZombieType.Z071BottleDrifter,
]
## 只读计划查询。仅在主线程上调用一次。
var _request: Callable
## 即将用到的身份，每对物种和等阶在本次准备中只保留一项。
var _items: Array[Dictionary] = []
## 下一次核查的出生身份。
var _cursor: int = 0
## 只保留一个在途的场景和外观准备批次。
var _job: Preparation


## [param request] 由波次管理器提供。换阶段或提前开波时放弃未完成的准备，不重置任何已发布外观。
func begin(request: Callable) -> void:
	stop()
	_request = request


## 有待展开的计划、待核查的组合或未完成的样本时需要调度。
func has_work() -> bool:
	return _request.is_valid() or _job != null or _cursor < _items.size()


## [param manager] 管理本战场准备好的资源，[param budget] 和 [param frame] 沿用当帧账本。
## 真实出生不等待准备结果。已有任务内部对根资源和外观分开计费。
func advance(manager: ZombieManager, budget: WorkBudget, frame: int) -> void:
	if not is_instance_valid(manager) or manager.is_queued_for_deletion() or not is_instance_valid(manager.main_game) \
			or manager.main_game.is_queued_for_deletion():
		stop()
		return
	if not manager.is_game_running():
		# 只把请求留至主游戏开场。结算或中途换轮时不发布后台结果。
		if not _request.is_valid() or manager.main_game.main_game_progress == MainGameManager.E_MainGameProgress.GAME_OVER:
			stop()
		return
	if _job != null:
		if _job.advance(manager, &"wave_appearance") != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_job.stop()
			_job = null
		return
	if budget.preparation_allowance(&"wave_appearance", 1000, frame) <= 0:
		return
	var started: int = Time.get_ticks_usec() # 将展开计划和开启批次也计入准备开销。
	_start_next(manager)
	budget.charge(Time.get_ticks_usec() - started, true, frame)


## 在 [param manager] 的战场按出场顺序展开下一波，或开启一组资源准备。
func _start_next(manager: ZombieManager) -> void:
	if _request.is_valid():
		var plan: Array[Dictionary] = _request.call() # 独立随机流只读推算的原生组合。
		_request = Callable()
		var seen: Dictionary[String, bool] = {} # 不把一次波次的筛选索引带到下一波。
		for entry: Dictionary in plan: # 保持原定相对出生顺序。
			var species: int = entry.zombie_type # 只允许原生、可由共用骨架装配的物种。
			var tier: StringName = entry.tier_id # 与实际出生的等阶令牌完全相同。
			var water: bool = (tier.is_empty() or tier == &"base") and WATER_RIGS.has(species) # 走同一个分帧预算，实际出生不等后台任务。
			if not water and (not Catalog.SPECIES.has(species) or (not tier.is_empty() and not Catalog.TIERS.has(tier))):
				continue
			var identity: String = "%s:%s" % [species, tier] # 一次生成多个相同身份只需一次准备。
			if not seen.has(identity):
				seen[identity] = true
				_items.append(entry)
		return
	if _cursor < _items.size():
		var entry: Dictionary = _items[_cursor] # 已在本战场准备好或编译包仍驻留时只跳过本项。
		_cursor += 1
		_begin_assets(manager, entry.zombie_type, entry.tier_id)
		if _cursor == _items.size():
			_items.clear()
			_cursor = 0


## 只为 [param manager] 尚无外观的 [param species] 和 [param tier] 启动一份本局准备任务。
func _begin_assets(manager: ZombieManager, species: CharacterRegistry.ZombieType, tier: StringName) -> void:
	var path: String = CharacterRegistry.ZombieInfo[species][CharacterRegistry.ZombieInfoAttribute.ZombieScenes] # 与出生使用同一注册路径。
	if manager._appearances.has("%s:%s" % [path, tier]) \
			or ResourceLoader.has_cached(Catalog.ROOT + Catalog.key(species, tier) + ".res"):
		return
	_job = Preparation.new()
	if _job.begin([species], tier) != OK:
		_job.stop()
		_job = null


## 关卡切换、取消或下一次准备时释放所有未发布的局部状态。
func stop() -> void:
	if _job != null:
		_job.stop()
		_job = null
	_request = Callable()
	_items.clear()
	_cursor = 0
