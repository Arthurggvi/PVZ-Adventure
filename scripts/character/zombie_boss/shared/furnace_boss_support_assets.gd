## 单场援军的有限资源准备；使用唯一ResourceLoadBatch，绝不在出怪帧同步查场景。
extends RefCounted

## 桌面后台读取与Android分帧读取的正式门面。
const Batch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 主线程有限收集/绑定、后台私有动画编译，结果仍发布到原Manager缓存。
const AppearanceWarmup = preload("res://scripts/character/zombie_boss/shared/furnace_appearance_warmup.gd")
## 单次主线程可分帧外观工作预算，无法抢占的单项另记真实峰值。
const APPEARANCE_BUDGET_USEC: int = 2000
## 双Boss援军固定三阶；准备清单和实际出生共用同一等阶。
const TIER: StringName = &"elite"
## 四种援军沿用原生场景和各自三阶特性。
const TYPES: Array[CharacterRegistry.ZombieType] = [CharacterRegistry.ZombieType.Z001Norm,
	CharacterRegistry.ZombieType.Z005Bucket, CharacterRegistry.ZombieType.Z007ScreenDoor,
	CharacterRegistry.ZombieType.Z023Catapult]
## 当前批次冻结的物种顺序，默认沿用熔炉三阶援军。
var _roster: Array[CharacterRegistry.ZombieType] = []
## 与实际生成使用同一等阶，避免准备另一套动画或贴图。
var _tier: StringName
## 原生批次只属于本战场。
var _batch: Batch
## 与物种顺序对应的注册场景路径。
var _paths: PackedStringArray = PackedStringArray()
## 已完成后台读取的场景，不触发同步回退。
var _scenes: Dictionary[int, PackedScene] = {}
## 尚未完成树外外观准备的物种序号。
var _warm_index: int = 0
## 当前唯一树外原型；实例化、外观编译与释放分到不同自然帧。
var _prototype: Zombie000Base
## 零为实例化，一为轮询外观准备，二为归还原型；单个原生调用不伪称可抢占。
var _warm_phase: int = 0
## 当前唯一树外外观任务。是否等待整批完成由各遭遇原有的召唤契约决定。
var _warmup: AppearanceWarmup
## 当前物种所有外观轮询切片的实际主线程总耗时，不能只报告最后一次发布。
var _warm_main_ms: float = 0.0
## 当前物种外观准备的最大自然帧主线程切片，包含begin和轮询开销。
var _warm_max_ms: float = 0.0
## 批次结果；失败不偷偷退回同步加载。
var _status: int = ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
## 单次准备CPU峰值；实例化/共享外观编译均在出怪前测量。
var max_prepare_slice_ms: float = 0.0
## 完整准备墙钟，不与持续出怪耗时混在一起。
var prepare_wall_ms: float = 0.0
## 准备开始的单调时刻。
var _started_usec: int = 0
## 每个场景的真实树外准备开销。
var preparation_slices: Array[Dictionary] = []

## 从注册表读取 [param roster] 的场景路径，保持与召唤池相同的顺序，不加载角色。
static func scene_paths(roster: Array[CharacterRegistry.ZombieType] = TYPES) -> PackedStringArray:
	var result := PackedStringArray() # 每个物种对应一项，批次内部自行去重。
	for species: CharacterRegistry.ZombieType in roster: # 只读取注册元数据。
		result.append(String(Global.character_registry.ZombieInfo[species][CharacterRegistry.ZombieInfoAttribute.ZombieScenes]))
	return result


## 按 [param roster] 和 [param tier] 收集本次实际需要的场景及外观来源。
static func resource_paths(roster: Array[CharacterRegistry.ZombieType] = TYPES, tier: StringName = TIER) -> PackedStringArray:
	var result := scene_paths(roster) # 场景在前，随后追加等阶替换纹理。
	for species: CharacterRegistry.ZombieType in roster: # 原版物种未替换的部件由场景提供。
		result.append_array(AdventureZombieTierArtCatalog.resource_paths(int(species), tier))
	return result


## 提前派生的小鬼和首领援军可能同时工作，分开记录等待帧，仍然共享同一份主线程额度。
var _split_inputs := false


## 只启动一次。用 [param roster] 和 [param tier] 冻结本次援军清单，空池不创建任务。
## [param split_inputs] 为真时先逐帧准备场景直属的动画资源，供可能提前同步出生的派生单位使用。
## 返回批次提交结果，调用方仍负责在离场或中断时调用 [method stop]。
func begin(roster: Array[CharacterRegistry.ZombieType] = TYPES, tier: StringName = TIER, split_inputs: bool = false) -> Error:
	if _batch != null or not _roster.is_empty():
		return ERR_ALREADY_IN_USE
	if roster.is_empty():
		return ERR_INVALID_PARAMETER
	_roster = roster.duplicate()
	_tier = tier
	_started_usec = Time.get_ticks_usec()
	_paths = scene_paths(_roster)
	# 派生单位照常在动画释放帧同步出生，不让提前出手的角色等待桌面原生素材票据。
	_split_inputs = split_inputs
	_batch = Batch.new(split_inputs)
	var paths := resource_paths(_roster, _tier) # 普通援军沿用桌面后台与安卓分帧策略。
	if split_inputs:
		var inputs := PackedStringArray() # 仅收集直接引用的动画资源，不展开脚本或继承场景。
		for path: String in _paths: # 仅由战场内的实际派生请求开启拆分。
			if ResourceLoader.has_cached(path):
				continue
			for source: String in ResourceLoader.get_dependencies(path): # 打包后可能同时给出 UID 与回退路径。
				var asset := source.get_slice("::", 2) if source.contains("::") else source # 没有 UID 时沿用原生路径。
				if source.begins_with("uid://"):
					var uid := ResourceUID.text_to_id(source.get_slice("::", 0)) # 优先使用引擎已解析的实际重命名路径。
					if ResourceUID.has_id(uid):
						asset = ResourceUID.get_id_path(uid)
				if asset.begins_with("res://animation/") and asset.get_extension() in ["tres", "res"] and ResourceLoader.exists(asset):
					inputs.append(asset)
		inputs.append_array(paths)
		paths = inputs
	var error := _batch.start(paths) # 去重、按帧读取、超时和资源撤销都由原批次管理。
	_status = ResourceLoader.THREAD_LOAD_IN_PROGRESS if error == OK else ResourceLoader.THREAD_LOAD_FAILED
	return error

## [param manager] 提供原生图集/外观缓存；每次最多预热一个树外实例，不注册假敌人。
## [param channel] 指定调用者在同一账本中的轮候身份，避免与同时进行的其他召唤争用同一队列。
func advance(manager: ZombieManager, channel: StringName = &"") -> int:
	if _status != ResourceLoader.THREAD_LOAD_IN_PROGRESS: return _status
	var started: int = Time.get_ticks_usec() # 只量本次主线程准备工作。
	var scheduler: ZombieUpdateScheduler = manager.periodic_updates # 读取和外观准备同属现有账本。
	if _scenes.is_empty():
		var state: int = _batch.poll(scheduler.frame_work if is_instance_valid(scheduler) else null,
			channel if not channel.is_empty() else (&"imp_load" if _split_inputs else &"furnace_support_load")) # 只允许可等待的根资源准备接受额度约束。
		if state == ResourceLoader.THREAD_LOAD_FAILED: _status = state
		if state == ResourceLoader.THREAD_LOAD_LOADED:
			for index: int in _roster.size(): # 完成时交给现有战斗租约，后续注册查询只命中本局资源。
				var scene: PackedScene = _batch.get_resource(_paths[index]) as PackedScene # 不存在则明确失败。
				if scene == null: _status = ResourceLoader.THREAD_LOAD_FAILED; break
				_scenes[_roster[index]] = scene
			if _status != ResourceLoader.THREAD_LOAD_FAILED:
				Global.character_registry.retain_prepared_battle(manager.main_game, _batch.resources)
	else:
		# 树外外观和前面的根读取共享战场账本，保留原期限与真实出生事务。
		var frame: int = Engine.get_process_frames()
		var granted: int = APPEARANCE_BUDGET_USEC
		if is_instance_valid(scheduler):
			granted = scheduler.frame_work.preparation_allowance(
				channel if not channel.is_empty() else (&"imp_appearance" if _split_inputs else &"furnace_support"), granted, frame)
		if granted <= 0:
			return _status
		_warm_one(manager, granted)
		if is_instance_valid(scheduler):
			scheduler.frame_work.charge(Time.get_ticks_usec() - started, true, frame)
	var duration: float = float(Time.get_ticks_usec() - started) / 1000.0 # 实际切片，无固定预算冒充耗时。
	max_prepare_slice_ms = maxf(max_prepare_slice_ms, duration)
	if _status == ResourceLoader.THREAD_LOAD_LOADED:
		prepare_wall_ms = float(Time.get_ticks_usec() - _started_usec) / 1000.0
	return _status

## 在 [param manager] 的 [param budget_usec] 微秒额度内按物种和阶段分帧预热。
func _warm_one(manager: ZombieManager, budget_usec: int) -> void:
	var species: CharacterRegistry.ZombieType = _roster[_warm_index] # 本帧唯一待准备物种。
	var started: int = Time.get_ticks_usec() # 实例化及外观编译单独记录。
	var phase: int = _warm_phase # 记录本次实际操作，不把三个原生操作挤进一帧。
	match phase:
		0:
			var scene: PackedScene = _scenes[species] # 已完成后台读取的原生场景。
			var instance: Node = scene.instantiate() # 原型始终树外，不参与登记、攻击或出怪统计。
			_prototype = instance as Zombie000Base
			if _prototype == null:
				instance.free(); _status = ResourceLoader.THREAD_LOAD_FAILED; return
			_prototype.curr_zombie_row_type = CharacterRegistry.ZombieRowType.Land
			_warm_phase = 1; _warm_main_ms = 0.0; _warm_max_ms = 0.0
		1:
			if _warmup == null: _warmup = AppearanceWarmup.new(); _warmup.begin(manager, _prototype, _tier)
			var state: int = _warmup.advance(budget_usec) # 只轮询已接纳的准备任务，不改原出生同步契约。
			var slice_ms: float = float(Time.get_ticks_usec() - started) / 1000.0 # 包括缓存检查和任务提交，后台实际CPU另列。
			_warm_main_ms += slice_ms; _warm_max_ms = maxf(_warm_max_ms, slice_ms)
			if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
			if state != ResourceLoader.THREAD_LOAD_LOADED: _warmup.stop(); _status = ResourceLoader.THREAD_LOAD_FAILED; return
			_warm_phase = 2
		2:
			_prototype.free(); _prototype = null
			_warm_index += 1; _warm_phase = 0
	var record: Dictionary = {"species": int(species), "phase": phase, "main_ms": float(Time.get_ticks_usec() - started) / 1000.0} # 每物种每阶段只存一次，有界记录。
	if phase == 1:
		record["main_ms"] = _warm_main_ms; record["max_main_slice_ms"] = _warm_max_ms
		record["appearance"] = _warmup.metrics.duplicate(true) # collect/worker/bind/publish及最大主线程切片分别保存。
		_warmup.stop(); _warmup = null
	preparation_slices.append(record)
	if _warm_index >= _roster.size(): _status = ResourceLoader.THREAD_LOAD_LOADED

## 返回 [param species] 已准备场景，缺失时返回null，不做同步加载。
func scene_for(species: CharacterRegistry.ZombieType) -> PackedScene:
	return _scenes.get(species) as PackedScene if _status == ResourceLoader.THREAD_LOAD_LOADED else null

## 是否已完成本批全部场景与外观预热。
func is_ready() -> bool:
	return _status == ResourceLoader.THREAD_LOAD_LOADED

## 随场景或取消归还资源；既有管理器的本局租约仍由它自己的生命周期释放。
func stop() -> void:
	if _batch != null: _batch.cancel()
	if _warmup != null: _warmup.stop(); _warmup = null
	if is_instance_valid(_prototype): _prototype.free()
	_prototype = null
	_batch = null; _scenes.clear(); _paths.clear(); _status = ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
