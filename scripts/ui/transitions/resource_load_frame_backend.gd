## 跨平台主线程分帧加载后端；脚本资源图不进入 Godot 原生后台线程。
## 每个渲染帧最多执行一次同步根资源加载，不能中断单次 ResourceLoader.load()。
extends RefCounted

## 同步阻塞前落盘的唯一断点记录器。
const Checkpoint = preload("res://scripts/ui/transitions/resource_load_checkpoint.gd")
const Pool = preload("res://scripts/ui/transitions/resource_load_native_pool.gd")
const NativeRequest = preload("res://scripts/ui/transitions/resource_load_native_request.gd")
## 可延后的战场准备使用已有共享账本，非战场切场继续沿用全局一根/帧的闸门。
const FrameWork = preload("res://scripts/manager/zombie_manager/battle_frame_work_budget.gd")
## 所有并行批次共用的帧闸门，避免同一帧多次进行同步磁盘加载。
static var _last_load_frame := -1

## 批次实际需要处理的资源数量，进度仅表示资源准备。
var _total := 0
## 尚未处理的资源路径。
var _queue := PackedStringArray()
## 下一条待处理资源的索引。
var _next := 0
## 仅当前队头可能作为原生请求观察者，随批次撤销而释放。
var _waiting_request: NativeRequest
## 已完成资源与对应路径的关联。
var _loaded: Dictionary[String, Resource] = {}
## 已完成资源的强引用，随批次交付给调用方。
var resources: Array[Resource] = []
## 后端是否发生不可恢复的资源错误。
var _failed := false

## 接收已验证、去重的 [param paths]，仅读取现有缓存，不在调用帧同步加载。
func start(paths: PackedStringArray) -> Error:
	_total = paths.size()
	for path: String in paths:
		var cached: Resource = null if Pool.has_pending(path) else ResourceLoader.get_cached_ref(path) # 不越过尚未交付的原生票据。
		if cached != null:
			_loaded[path] = cached
			resources.append(cached)
		else:
			_queue.append(path)
	return OK

## 每次至多完成一个未缓存的根资源，过长的单次加载只能在返回后检测失败。
## [param work] 为调用者的既有可等待工作账本；[param channel] 是固定生产者通道。缓存命中和原生票据领取不消耗此额度。
func poll(work: FrameWork = null, channel: StringName = &"") -> int:
	if _failed:
		return ResourceLoader.THREAD_LOAD_FAILED
	if not is_running():
		return ResourceLoader.THREAD_LOAD_LOADED
	# 若同一路径已有原生票据，只接受确认完成的结果，不在主线程重复发起读取。
	while _next < _queue.size():
		var next_path: String = _queue[_next]
		var request: NativeRequest = _waiting_request
		if request != null:
			Pool.refresh(request)
		else:
			request = Pool.existing(next_path)
		var cached: Resource
		if request != null:
			if request.resource != null:
				cached = request.resource
				_release_waiting()
			elif request.status != ResourceLoader.THREAD_LOAD_IN_PROGRESS or request.quarantined:
				_release_waiting()
				_failed = true
				return ResourceLoader.THREAD_LOAD_FAILED
			else:
				if _waiting_request == null:
					if not Pool.observe(request, self):
						_failed = true
						return ResourceLoader.THREAD_LOAD_FAILED
					_waiting_request = request
				return ResourceLoader.THREAD_LOAD_IN_PROGRESS
		else:
			cached = ResourceLoader.get_cached_ref(next_path)
		if cached == null:
			break
		_loaded[next_path] = cached
		resources.append(cached)
		_next += 1
	if not is_running():
		return ResourceLoader.THREAD_LOAD_LOADED
	var frame: int = Engine.get_process_frames() # 所有主线程批次共用同步读取闸门。
	if _last_load_frame == frame:
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	# 只有尚未缓存且确实要执行同步IO的根资源才申请额度。原子load不能抢占，额度只是接纳条件。
	if work != null:
		assert(not channel.is_empty(), "分帧资源预算必须使用固定生产者通道")
		if work.preparation_allowance(channel, FrameWork.PREPARE_USEC, frame) <= 0:
			return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	_last_load_frame = frame
	var started: int = Time.get_ticks_usec() if work != null else 0 # 只在启用账本时采集整个原子根读取。
	var path: String = _queue[_next]
	var token: int = Checkpoint.begin(path, "同步读取资源") # 在潜在阻塞前 flush，以供下次启动诊断。
	var resource: Resource = ResourceLoader.load(path) # 主线程不调用 load_threaded_request/get。
	Checkpoint.finish(token, "ok" if resource != null else "failed")
	if work != null:
		work.charge(Time.get_ticks_usec() - started, true, frame) # 记录实际IO、断点与加载耗时，失败也如实计费。
	if resource == null:
		push_warning("分帧资源无法加载：" + path)
		_failed = true
		return ResourceLoader.THREAD_LOAD_FAILED
	_loaded[path] = resource
	resources.append(resource)
	_next += 1
	return ResourceLoader.THREAD_LOAD_IN_PROGRESS if is_running() else ResourceLoader.THREAD_LOAD_LOADED

## 分帧加载是单次同步操作，跨帧等待队列并不等于正在加载某个资源。
func active_load() -> Dictionary:
	return {}

## 当前批次是否还有待处理的根资源。
func is_running() -> bool:
	return not _failed and _next < _queue.size()

## 只报告本批次已完成的资源比例。
func progress() -> float:
	return 1.0 if _total == 0 else float(_loaded.size()) / float(_total)

## 返回当前未缓存资源的路径，供业务超时日志明确定位。
func active_path() -> String:
	return _queue[_next] if is_running() else ""

## 只返回本批次实际已加载的资源。
func get_resource(path: String) -> Resource:
	return _loaded.get(path)

## 同步结束业务交付；没有后台任务需要额外轮询或回收。
func abandon() -> void:
	_release_waiting()
	_failed = true
	_queue.clear()
	_next = 0
	_loaded.clear()
	resources.clear()

## 无论完成、失败或取消，都只释放本批实际登记的观察者。
func _release_waiting() -> void:
	if _waiting_request != null:
		Pool.release(_waiting_request, self)
		_waiting_request = null
