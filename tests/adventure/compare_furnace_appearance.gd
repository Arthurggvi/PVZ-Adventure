## 一次性原生外观等价验收；仅树外演员和独立管理器，不进入正式战场、不写生产资源。
extends Node

## 使用项目原有资源批次，禁止比较途中同步load缺失场景。
const Batch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 真实候选准备器；本入口不复制其编译逻辑。
const Warmup = preload("res://scripts/character/zombie_boss/shared/furnace_appearance_warmup.gd")
## 对原实物逐字段/逐关键帧比较，不只核对计数。
const Compare = preload("res://tests/adventure/furnace_appearance_compare.gd")
## 必须覆盖铁门和投篮；两者分别覆盖陆行特化与未特化分支。
const TYPES: Array[CharacterRegistry.ZombieType] = [CharacterRegistry.ZombieType.Z007ScreenDoor, CharacterRegistry.ZombieType.Z023Catapult]
## 一次资源读取的有限租约。
var _batch: Batch
## 本用例原同步路径的树外演员。
var _left: Zombie000Base
## 本用例新准备路径的树外演员。
var _right: Zombie000Base
## 独立且始终不入树的真Manager，其缓存绝不与正式战场相连。
var _manager: ZombieManager
## 当前真实候选任务，退出时先撤交付、等待完成join再释放树外原型。
var _warmup: Warmup
## 显式报告位置，不写项目或正式存档。
var _report_path: String = ""
## 可只定位一种失败物种，默认两种都验。
var _focus: String = "both"
## 总墙钟上限，主线程比较不能用固定帧模拟。
var _deadline: int = 0
## 本次报告，只保留有限差异和真实分项计时。
var _report: Dictionary = {"passed": false, "cases": [], "reason": "", "production_cache_touched": false}
## 保证超时和正常完成不能重复清理、重复写报告。
var _closing: bool = false

## 原生图形环境保证两条路径都实际建立Atlas代理；无图形模式不能冒充通过。
func _ready() -> void:
	get_tree().current_scene = null
	for argument: String in OS.get_cmdline_user_args(): # 只接受本入口自己的参数。
		if argument.begins_with("--report="): _report_path = argument.trim_prefix("--report=")
		elif argument.begins_with("--focus="): _focus = argument.trim_prefix("--focus=")
	if _report_path.is_empty(): _report_path = ProjectSettings.globalize_path("user://furnace_appearance_equivalence.json")
	_report.engine = Engine.get_version_info(); _report.display = DisplayServer.get_name()
	if DisplayServer.get_name() == "headless": await _finish("graphics_required"); return
	if _focus not in ["both", "screendoor", "catapult"]: await _finish("invalid_focus"); return
	_deadline = Time.get_ticks_msec() + 180000
	_run.call_deferred()

## 超时独立于后台结果；完成清理等待真实join，不在运行中销毁任务对象。
func _process(_delta: float) -> void:
	if not _closing and _deadline > 0 and Time.get_ticks_msec() > _deadline: _finish.call_deferred("timeout")

## 读取两个原生场景，然后按物种独立建立、比较和释放缓存。
func _run() -> void:
	var paths: PackedStringArray = PackedStringArray() # 同批预取两种原生注册路径。
	for species: CharacterRegistry.ZombieType in TYPES: paths.append(_scene_path(species)) # 不触发注册表同步读取。
	_batch = Batch.new()
	if _batch.start(paths) != OK: await _finish("resource_request_failed"); return
	while not _closing:
		var state: int = _batch.poll() # 完成才get_resource，失败不回退load。
		if state == ResourceLoader.THREAD_LOAD_FAILED: await _finish("resource_failed"); return
		if state == ResourceLoader.THREAD_LOAD_LOADED: break
		await get_tree().process_frame
	if _closing: return
	for species: CharacterRegistry.ZombieType in TYPES: # 先清理一个用例，再开始下一物种。
		if _focus == "screendoor" and species != CharacterRegistry.ZombieType.Z007ScreenDoor: continue
		if _focus == "catapult" and species != CharacterRegistry.ZombieType.Z023Catapult: continue
		var result: Dictionary = await _case(species) # 报告包含真正完整内容的比较结果。
		if _closing: return
		_report.cases.append(result)
		await _cleanup()
		if not bool(result.get("passed", false)): await _finish("semantic_mismatch"); return
	await _finish("complete")

## [param species]来自固定验收目录；仅取权威路径，不拉取新资源。
func _scene_path(species: CharacterRegistry.ZombieType) -> String:
	return String(Global.character_registry.ZombieInfo[species][CharacterRegistry.ZombieInfoAttribute.ZombieScenes])

## [param scene]已由Batch就绪；原型保持生产SupportAssets相同的Land条件，永不入树。
func _actor(scene: PackedScene) -> Zombie000Base:
	var instance: Node = scene.instantiate() # 真实完整演员，无假骨架或精简分件。
	var actor: Zombie000Base = instance as Zombie000Base # 类型不符必须明确失败并释放。
	if actor == null: instance.free(); return null
	actor.curr_zombie_row_type = CharacterRegistry.ZombieRowType.Land
	return actor

## [param species]一次性读取两条真正准备路径，原缓存和候选缓存均只属于这个临时用例。
func _case(species: CharacterRegistry.ZombieType) -> Dictionary:
	var path: String = _scene_path(species) # 场景路径也是Manager缓存键的一部分。
	var scene: PackedScene = _batch.get_resource(path) as PackedScene # 完成读取后只借用现有资源。
	var result: Dictionary = {"species": int(species), "scene": path, "passed": false} # 尚未完成不能预写成功。
	if scene == null: result.reason = "scene_missing"; return result
	_left = _actor(scene); _right = _actor(scene)
	if _left == null or _right == null: result.reason = "actor_type"; return result
	var specialize: bool = AdventureZombieTierArt.can_specialize_land_rig(_left) # 直接采用原生条件。
	var started: int = Time.get_ticks_usec() # 同步参考本身的实际主线程耗时，不算比较器。
	var original: AdventureZombieTierArt.PreparedAppearance = AdventureZombieTierArt.prepare(_left, &"", true, specialize) # 原同步实现实物。
	result.original_prepare_ms = float(Time.get_ticks_usec() - started) / 1000.0
	result.specialized = specialize
	_manager = ZombieManager.new()
	var scheduler: ZombieUpdateScheduler = ZombieUpdateScheduler.new() # 真调度器但永不入树，队列只保存代理、不推进像素合图。
	_manager.add_child(scheduler); _manager.periodic_updates = scheduler
	var cache: Dictionary = _manager.get("_appearances") # 仅此临时Manager的原生缓存。
	if not cache.is_empty() or not scheduler.can_pack_sprites(): result.reason = "isolation_or_atlas_unavailable"; return result
	_warmup = Warmup.new(); _warmup.begin(_manager, _right, &"", false)
	while not _closing:
		var state: int = _warmup.advance(2000) # 与生产SupportAssets相同预算和轮询协议。
		if state == ResourceLoader.THREAD_LOAD_FAILED: result.reason = "warmup_failed"; return result
		if state == ResourceLoader.THREAD_LOAD_LOADED: break
		await get_tree().process_frame
	if _closing: return result
	var key: String = "%s:%s" % [path, &""] # 真实缓存键，不猜替代条目。
	var candidate: AdventureZombieTierArt.PreparedAppearance = cache.get(key) # 必须是已发布完整外观。
	if candidate == null or cache.size() != 1: result.reason = "cache_not_published"; return result
	var usage: Dictionary = scheduler.atlas_usage() # 原生队列的真实待办和预算账本。
	var atlas_count: int = 1 if original.pending_atlas != null else 0 # 参考仍持有待合图对象，候选已交给调度器。
	result.cache_isolated = not _manager.is_inside_tree() and not _left.is_inside_tree() and not _right.is_inside_tree()
	result.atlas_lifecycle = candidate.pending_atlas == null and int(usage.pending) == atlas_count
	result.atlas_unadvanced = int(usage.charged_bytes) == 0
	result.warmup = _warmup.metrics.duplicate(true)
	var comparator: Compare = Compare.new() # 实际全部字段比较，不依赖摘要或轨道计数先验。
	result.comparison = comparator.compare(original, candidate, _left, _right)
	result.passed = bool(result.cache_isolated) and bool(result.atlas_lifecycle) and bool(result.atlas_unadvanced) and bool(result.comparison.passed)
	print("FURNACE_APPEARANCE_CASE species=", int(species), " passed=", result.passed, " fields=", result.comparison.fields, " mismatches=", result.comparison.mismatch_count)
	return result

## 完整等待正在运行的CPU任务join；只归还本入口拥有的树外演员、Manager与队列。
func _cleanup() -> void:
	var worker: RefCounted = _warmup.get("_worker") as RefCounted if _warmup != null else null # 取消后的任务仍需完成交接。
	if _warmup != null: _warmup.stop(); _warmup = null
	while worker != null and not bool(worker.call("poll")): await get_tree().process_frame
	if is_instance_valid(_left): _left.free()
	if is_instance_valid(_right): _right.free()
	if is_instance_valid(_manager): _manager.free()
	_left = null; _right = null; _manager = null

## [param reason]只在全部真正完成后为complete；保存一次报告并归还批次。
func _finish(reason: String) -> void:
	if _closing: return
	_closing = true; set_process(false)
	await _cleanup()
	if _batch != null: _batch.cancel(); _batch = null
	_report.reason = reason
	_report.passed = reason == "complete" and _report.cases.size() == (2 if _focus == "both" else 1)
	var folder_error: Error = DirAccess.make_dir_recursive_absolute(_report_path.get_base_dir()) # 只写明确报告目录。
	if folder_error != OK: print("FURNACE_APPEARANCE_REPORT_FAILED"); get_tree().quit(2); return
	var output: FileAccess = FileAccess.open(_report_path, FileAccess.WRITE) # 完整有界报告，不保存动画副本。
	if output == null: print("FURNACE_APPEARANCE_REPORT_FAILED"); get_tree().quit(2); return
	output.store_string(JSON.stringify(_report, "\t")); output.close()
	print("FURNACE_APPEARANCE_EQUIVALENCE_COMPLETE passed=", _report.passed, " reason=", reason, " report=", _report_path)
	get_tree().quit(0 if bool(_report.passed) else 1)
