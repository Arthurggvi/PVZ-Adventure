## 场景和窗口的唯一资源批次门面。
## 脚本资源图在主线程分帧解析；桌面只将纯导入素材交给引擎后台线程。
extends RefCounted

## 跨平台主线程分帧后端。
const FrameBackend = preload("res://scripts/ui/transitions/resource_load_frame_backend.gd")
## 可延后的战场批次借用原有共享账本；不在门面持有场景、调度器或第二份预算。
const FrameWork = preload("res://scripts/manager/zombie_manager/battle_frame_work_budget.gd")
## 桌面纯素材的有限线程后端。
const ThreadBackend = preload("res://scripts/ui/transitions/resource_load_threaded_backend.gd")
## 批次断点记录。
const Checkpoint = preload("res://scripts/ui/transitions/resource_load_checkpoint.gd")
## 批次完整业务期限，单位毫秒。
const DEFAULT_TIMEOUT_MSEC := 45_000
## 统一的渲染后端及资源格式能力边界。
const Policy = preload("res://scripts/ui/transitions/resource_load_policy.gd")

## 解析 [param source] 提供的 UID 与回退路径；有已注册的 UID 时尊重资源移动。
static func dependency_path(source: String) -> String:
	if source.begins_with("uid://"):
		var uid := ResourceUID.text_to_id(source.get_slice("::", 0)) # 场景有时仅保存 UID 的回退信息。
		if ResourceUID.has_id(uid):
			return ResourceUID.get_id_path(uid)
	return source.get_slice("::", 2) if source.contains("::") else source

## 仅拆出 [param scene] 已引用的外部动画；[param include_base] 额外允许一级原生敌人基底。
## 不实例化、不扫描目录、不展开任意脚本图；已缓存和无路径的内嵌动画仍走原场景。
static func animation_inputs(scene: String, include_base: bool = false) -> PackedStringArray:
	var inputs := PackedStringArray() # 仅用于预读；场景与动画继续使用相同的资源缓存身份。
	if scene.is_empty() or ResourceLoader.has_cached(scene) or not ResourceLoader.exists(scene):
		return inputs
	for source: String in ResourceLoader.get_dependencies(scene): # 只检查直接依赖，不解析动画轨道。
		var asset := dependency_path(source) # 兼容原生工程和导出包的路径格式。
		if asset.begins_with("res://animation/character/") and asset.get_extension() in ["tres", "res"] \
				and not ResourceLoader.has_cached(asset) and ResourceLoader.exists(asset):
			inputs.append(asset)
		elif include_base and asset.begins_with("res://scenes/character/zombie/zombie_") and asset.ends_with(".tscn"):
			inputs.append_array(animation_inputs(asset))
	return inputs

## 已交付的资源，顺序与请求清单一致。
var resources: Array[Resource] = []
## 两个后端仅持有本批资源，互不重复分配路径。
var _frame := FrameBackend.new()
var _thread := ThreadBackend.new()
## 不支持原生纹理线程的后端及显式分帧验收走主线程。
var _frame_only: bool
## 原始路径数，用于按实际工作量加权进度。
var _frame_count := 0
var _thread_count := 0
## start 只能执行一次。
var _started := false
## 与原有 THREADED 状态兼容的业务状态。
var _status := ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
## 整批次的单调时钟截止点。
var _deadline_msec := 0
## 原始顺序去重后的路径。
var _paths := PackedStringArray()

## [param force_frame_backend] 允许跨平台强制执行 Android 分帧策略。
func _init(force_frame_backend: bool = false) -> void:
	_frame_only = not Policy.allows_native(force_frame_backend)

## [param paths] 全部通过校验后才提交；[param timeout_msec] 为整个批次的业务期限。
func start(paths: PackedStringArray, timeout_msec: int = DEFAULT_TIMEOUT_MSEC) -> Error:
	if _started:
		return ERR_ALREADY_IN_USE
	_started = true
	for path: String in paths:
		if not path.begins_with("res://") or not ResourceLoader.exists(path):
			Checkpoint.note_failure(path, "资源路径校验", "failed")
			push_warning("资源准备路径缺失：" + path)
			_status = ResourceLoader.THREAD_LOAD_FAILED
			return ERR_FILE_NOT_FOUND
		if not _paths.has(path):
			_paths.append(path)
	_deadline_msec = Time.get_ticks_msec() + maxi(1, timeout_msec)
	var frame_paths := PackedStringArray() # 场景、脚本与容器资源图。
	var thread_paths := PackedStringArray() # 仅原生导入器读取的独立素材。
	for path: String in _paths:
		if not _frame_only and Policy.is_native_asset(path):
			thread_paths.append(path)
		else:
			frame_paths.append(path)
	_frame_count = frame_paths.size()
	_thread_count = thread_paths.size()
	var result: Error = _thread.start(thread_paths)
	if result == OK:
		result = _frame.start(frame_paths)
	if result != OK:
		abandon()
		return result
	_status = ResourceLoader.THREAD_LOAD_IN_PROGRESS if _thread.is_running() or _frame.is_running() else ResourceLoader.THREAD_LOAD_LOADED
	_copy_resources()
	return OK

## 先完成原生素材，再解析可能依赖它们的脚本资源图；避免同一批次的并发重复读取。
## [param work]、[param channel] 可选，仅约束可延后同步根读取的接纳；超时、取消和缓存交付不改变。
func poll(work: FrameWork = null, channel: StringName = &"") -> int:
	if _status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return _status
	if Time.get_ticks_msec() >= _deadline_msec:
		_timeout()
		return _status
	var threaded: int = _thread.poll() # 只查询已提交请求，不阻塞等待线程。
	if threaded == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return _status
	if threaded != ResourceLoader.THREAD_LOAD_LOADED:
		abandon()
		return _status
	var framed: int = _frame.poll(work, channel) # 全局每帧一根及调用者的已有战场预算同时生效。
	if Time.get_ticks_msec() >= _deadline_msec and framed == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_timeout()
		return _status
	if framed == ResourceLoader.THREAD_LOAD_LOADED:
		_status = framed
		_copy_resources()
	elif framed != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		abandon()
	return _status

## 按路径数合并进度，不把实例化或遮幕进度混入读取进度。
func progress() -> float:
	if not _started:
		return 0.0
	var total: int = _frame_count + _thread_count # 空批次已完成。
	return (_frame.progress() * _frame_count + _thread.progress() * _thread_count) / float(total) if total > 0 else 1.0

## 只报告仍在执行的原生线程；分帧同步读取本身不会跨帧等待。
func activity() -> Dictionary:
	return _thread.active_load() if is_running() and _thread.is_running() else {}

## [param path] 已准备资源，不能触发新加载。
func get_resource(path: String) -> Resource:
	var resource: Resource = _thread.get_resource(path) # 资源只由所属后端保存。
	return resource if resource != null else _frame.get_resource(path)

## 取消业务请求，后端按各自契约释放。
func cancel() -> void:
	abandon()

## 返回业务层是否仍需轮询。
func is_running() -> bool:
	return _status == ResourceLoader.THREAD_LOAD_IN_PROGRESS

## 撤销发布资格，不阻塞或清除其他资源持有者。
func abandon() -> void:
	_status = ResourceLoader.THREAD_LOAD_FAILED
	_thread.abandon()
	_frame.abandon()
	resources.clear()

## 按原始路径顺序交付，后端实际完成顺序不影响调用者。
func _copy_resources() -> void:
	resources.clear()
	for path: String in _paths:
		var resource: Resource = get_resource(path)
		if resource != null:
			resources.append(resource)

## 超时记录当前真实待处理路径后撤销业务请求。
func _timeout() -> void:
	var path: String = _thread.active_path() if _thread.is_running() else _frame.active_path()
	Checkpoint.note_failure(path, "批次超时（路径可能是下一待处理项）", "timeout")
	push_warning("资源批次超时 [%s] %s，已完成 %.1f%%" % [OS.get_name(), path, progress() * 100.0])
	abandon()
