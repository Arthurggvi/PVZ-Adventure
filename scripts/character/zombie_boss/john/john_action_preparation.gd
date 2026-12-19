## 约翰当前动作的有限资源组；文件读取走既有Batch，纯CPU解压走单个工作任务。
extends RefCounted

## 工程统一加载协议，桌面后台读取，不新增全局缓存。
const Batch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 复用战场既有准备预算，不额外缓存资源。
const PrepBudget = preload("res://scripts/character/zombie_boss/shared/furnace_preparation_budget.gd")
## 只解压CPU数据的工作任务，不在工作线程访问GPU。
const Decode = preload("res://scripts/character/zombie_boss/john/john_cpu_decode.gd")
## 所有原图、音效和数值轨的既有目录。
const ROOT: String = "res://assets/adventure/zombies/john/"
## 待机组只保留返回原站姿所需的资源与短音效。
const IDLE_FILES: Array[String] = ["idle.res", "stand.webp", "steam.png", "idle_loop.ogg", "idle_arc.ogg", "idle_vent_l.ogg", "idle_vent_r.ogg", "idle_arc_r.ogg", "idle_core.ogg"]
## 每招精确依赖，不把其他三招加入常驻内存。
const FILES: Dictionary = {
	&"stomp": ["stomp.ogg", "stomp_stand.res", "stomp_air.res", "stomp_land.res", "air.webp", "land.webp", "plasma_noise.png"],
	&"stellar": ["stellar.ogg", "stellar.res", "charge.webp", "stand_mask.webp", "charge_mask.webp", "plasma_noise.png"],
	&"earthbreaker": ["earthbreaker.ogg", "earthbreaker_pose.res", "stand_shape.res", "earthbreaker_lift_shape.res", "earthbreaker_land_shape.res"],
	&"barrage": ["barrage.ogg", "barrage_pose.res", "stand_shape.res", "barrage_aim_shape.res", "barrage_schedule.res"]}
## 当前已交付的轻量资源头、纹理、音轨和事件表。
var resources: Dictionary = {}
## 当前动作的原精度CPU数值轨，不是GPU帧图。
var decoded: Dictionary = {}
## 当前动作的小型R8轮廓纹理，单张分帧创建。
var distances: Dictionary = {}
## 借用本Boss自己的待机组；没有跨战斗缓存。
var fallback: RefCounted
## 准备阶段可归因的真实成本，供原生验收读取。
var timings: Dictionary = {"max_main_slice_ms": 0.0, "decode_ms": 0.0, "decoded_bytes": 0}
## 临时后台文件批次，交给解码任务后立即释放批次引用。
var _batch: Batch
## 本次根依赖路径列表。
var _paths: PackedStringArray = PackedStringArray()
## 当前纯CPU解压工作，取消后自回收。
var _decode: Decode
## 0资源、1CPU解压、2逐张GPU轮廓、3完成、-1失败/取消。
var _phase: int = 0
## 尚未交给GPU的轮廓字节，创建后立即移除。
var _shapes: Dictionary = {}
## 逐帧处理的轮廓键，不在动作期间重新创建距离图。
var _shape_keys: Array = []
## 准备开始的真实墙钟微秒。
var _started: int = 0

## [param action] 选择一招或idle；[param idle] 借用已准备待机组；[param extras] 为本招战斗依赖。
func begin(action: StringName, idle: RefCounted = null, extras: PackedStringArray = PackedStringArray()) -> Error:
	fallback = idle; _started = Time.get_ticks_usec()
	var names: Array = IDLE_FILES if action == &"idle" else FILES.get(action, []) # 精确当前组。
	if names.is_empty(): return ERR_INVALID_PARAMETER
	# A phase-II bank borrows the already decoded native idle group, never decodes it twice.
	if action != &"idle" or idle == null:
		for name: String in names: _paths.append(ROOT + name)
	_paths.append_array(extras)
	_batch = Batch.new()
	return _batch.start(_paths)

## 每自然帧一次；读取完成才交解码，纯CPU完成才逐张创建GPU对象。
func poll(channel: StringName = &"john_action") -> int:
	if _phase == 3: return ResourceLoader.THREAD_LOAD_LOADED
	if _phase < 0: return ResourceLoader.THREAD_LOAD_FAILED
	var work: PrepBudget.FrameWork = PrepBudget.current(Global.main_game) # 当前战斗账本。
	if _phase == 0:
		var status: int = _batch.poll(work, channel) # 同步根资源由后端自行计费。
		if status != ResourceLoader.THREAD_LOAD_LOADED: return status
	elif _phase == 1 and not _decode.ready:
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	if PrepBudget.allowance(work, channel) <= 0: return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	var started: int = Time.get_ticks_usec() # 只记录本次CPU交付或GPU上传。
	if _phase == 0:
		var loaded: Dictionary = {} # 交接当前路径，不复制资源载荷。
		for path: String in _paths: loaded[path] = _batch.get_resource(path)
		_decode = Decode.new(); _decode.begin(loaded)
		_batch.cancel(); _batch = null; _phase = 1
	elif _phase == 1:
		var result: Dictionary = _decode.take_result() # join完成后的原精度结果。
		timings.decode_ms = _decode.decode_ms; timings.decoded_bytes = _decode.decoded_bytes
		_decode = null
		if result.is_empty() or result.get("failed", false):
			_phase = -1; PrepBudget.charge(work, started); return ResourceLoader.THREAD_LOAD_FAILED
		resources = result.resources; decoded = result.decoded; _shapes = result.shapes
		_shape_keys = _shapes.keys(); _phase = 2
	elif _phase == 2:
		if not _shape_keys.is_empty():
			var path: String = _shape_keys.pop_back() # 单次最多上传一张R8轮廓。
			var dimensions: Vector2i = resources[path].get("dimensions") # 既有约550高轮廓，不是新动画图集。
			distances[path] = ImageTexture.create_from_image(Image.create_from_data(dimensions.x, dimensions.y, false, Image.FORMAT_R8, _shapes[path]))
			_shapes.erase(path)
		else:
			_phase = 3; timings.wall_ms = float(Time.get_ticks_usec() - _started) / 1000.0
	PrepBudget.charge(work, started)
	timings.max_main_slice_ms = maxf(float(timings.max_main_slice_ms), float(Time.get_ticks_usec() - started) / 1000.0)
	return ResourceLoader.THREAD_LOAD_LOADED if _phase == 3 else ResourceLoader.THREAD_LOAD_IN_PROGRESS

## 返回已准备的 [param path]；缺失只查本Boss待机组，绝不回退同步load。
func resource(path: String) -> Resource:
	return resources.get(path) if resources.has(path) else (fallback.resource(path) if fallback != null else null)

## 返回已解压的 [param path]；PackedByteArray交接按写时复制，不重复80MiB解压。
func bytes(path: String) -> PackedByteArray:
	return decoded.get(path, PackedByteArray()) if decoded.has(path) or fallback == null else fallback.bytes(path)

## 返回当前动作已分帧上传的轮廓纹理。
func distance(path: String) -> Texture2D:
	return distances.get(path) as Texture2D

## 已经退出的演出章节不继续占用后续章节的CPU轨道和纹理。
## 仅归还本组，不清除原生待机回退组或其它技能拥有的引用。
func release_files(names: Array) -> void:
	for name: String in names:
		var path: String = ROOT + name
		resources.erase(path)
		decoded.erase(path)
		distances.erase(path)

## 取消立即撤销交付，归还本组资源；后台CPU任务完成后自行join，不阻塞当前帧。
func stop() -> void:
	if _batch != null: _batch.cancel()
	if _decode != null: _decode.cancel()
	_batch = null; _decode = null; fallback = null; _phase = -1
	resources.clear(); decoded.clear(); distances.clear(); _shapes.clear(); _shape_keys.clear(); _paths.clear()
