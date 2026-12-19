## 桌面纯导入素材的批次观察者；原生票据、进程额度及回收均由 Pool 负责。
extends RefCounted

const Pool = preload("res://scripts/ui/transitions/resource_load_native_pool.gd")
const NativeRequest = preload("res://scripts/ui/transitions/resource_load_native_request.gd")
const MAX_IN_FLIGHT := 2

## 仅本批已接纳的资源；交付完成不进入额外的进程缓存。
var resources: Array[Resource] = []
var _paths := PackedStringArray()
var _next := 0
var _pending: Dictionary[String, NativeRequest] = {}
var _loaded: Dictionary[String, Resource] = {}
var _failed := false

## [param paths] 已校验的去重路径；仅观察属于本批的请求。
func start(paths: PackedStringArray) -> Error:
	_paths = paths
	return _fill_slots()

## 领取业务结果；原生请求终态由唯一 Pool 领取。
func poll() -> int:
	if _failed:
		return ResourceLoader.THREAD_LOAD_FAILED
	for path: String in _pending.keys():
		var request: NativeRequest = _pending[path]
		Pool.refresh(request)
		if request.status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and not request.quarantined:
			continue
		_pending.erase(path)
		Pool.release(request, self)
		if request.resource != null:
			_retain(path, request.resource)
		else:
			_failed = true
	if _failed or _fill_slots() != OK:
		abandon()
		return ResourceLoader.THREAD_LOAD_FAILED
	return ResourceLoader.THREAD_LOAD_IN_PROGRESS if is_running() else ResourceLoader.THREAD_LOAD_LOADED

func is_running() -> bool:
	return not _failed and (_next < _paths.size() or not _pending.is_empty())

func progress() -> float:
	if _paths.is_empty():
		return 1.0
	var amount: float = float(_loaded.size())
	for request: NativeRequest in _pending.values():
		amount += request.progress
	return clampf(amount / float(_paths.size()), 0.0, 1.0)

## 只显示已取得票据的真实活动资源，额度等待不是正在读取。
func active_load() -> Dictionary:
	var chosen: NativeRequest
	for request: NativeRequest in _pending.values():
		if not request.quarantined and (chosen == null or request.started_msec < chosen.started_msec):
			chosen = request
	return {"path":chosen.path, "elapsed_msec":maxi(0, Time.get_ticks_msec() - chosen.started_msec)} if chosen != null else {}

func active_path() -> String:
	if not _pending.is_empty():
		return _pending.keys()[0]
	return _paths[_next] if _next < _paths.size() else ""

func get_resource(path: String) -> Resource:
	return _loaded.get(path)

## 撤销业务资格、返回本批引用；不清除其它批次或引擎的实际持有。
func abandon(reason: String = "cancelled") -> void:
	_failed = true
	_next = _paths.size()
	for request: NativeRequest in _pending.values():
		Pool.release(request, self, reason)
	_pending.clear()
	resources.clear()
	_loaded.clear()

## 进程额度不足时不消费路径；已接纳缓存与共享请求不重复提交。
func _fill_slots() -> Error:
	while not _failed and _next < _paths.size() and _pending.size() < MAX_IN_FLIGHT:
		var path: String = _paths[_next]
		var admission: Dictionary = Pool.acquire(path, self)
		var error: Error = admission.error
		if error == ERR_BUSY:
			return OK
		if error != OK:
			push_warning("后台请求提交或复用失败：" + path)
			_failed = true
			return error
		_next += 1
		if admission.has("resource"):
			_retain(path, admission.resource)
		else:
			_pending[path] = admission.request
	return OK

func _retain(path: String, resource: Resource) -> void:
	if _loaded.has(path):
		return
	_loaded[path] = resource
	resources.append(resource)
