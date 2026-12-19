## 窗口级展示调度：合并可见依赖、按实际时间预算装配，保持有限资源驻留。
## 不改变平台加载策略、存档或业务事务；离开窗口释放引用。
extends Node

const Batch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
const Pool = preload("res://scripts/ui/transitions/resource_load_native_pool.gd")
const MAX_DRAW_USEC := 3000
const MAX_DRAWS := 8
const MAX_CACHE_BYTES := 48 * 1024 * 1024
const MAX_CACHE_ROOTS := 128

var _jobs: Array[Dictionary] = []
var _batch: Batch
var _batch_paths := PackedStringArray()
var _residents: Dictionary[String, Resource] = {}
var _recent: Array[String] = []
var _bytes := 0
var _failed := PackedStringArray()
## 批次失败后独立复核各路径，不将单个损坏资源传播给其他卡片。
var _isolated := PackedStringArray()

func enqueue(target: Control, paths: PackedStringArray, draw: Callable, failed: Callable = Callable(), nearby: bool = false) -> void:
	_cancel(target)
	_jobs.append({"target": weakref(target), "paths": paths, "draw": draw, "failed": failed, "nearby": nearby})
	set_process(true)

## 删除具体目标和已失效任务，立即解除回调对旧视图的引用。
func cancel_target(target: Control) -> void:
	_cancel(target)

func _cancel(target: Control) -> void:
	for index: int in range(_jobs.size() - 1, -1, -1):
		var candidate: Control = _target(_jobs[index])
		if candidate == target or not _valid(candidate):
			_jobs.remove_at(index)

## 整组节点离树前及时撤销。仍有其他需求的共享批次继续运行。
func cancel_subtree(target: Node) -> void:
	for index: int in range(_jobs.size() - 1, -1, -1):
		var candidate: Control = _target(_jobs[index])
		if not _valid(candidate) or candidate == target or target.is_ancestor_of(candidate):
			_jobs.remove_at(index)

func _retire_unused_batch() -> void:
	if _batch == null:
		return
	for job: Dictionary in _jobs:
		if not _visible(_target(job), not job.nearby):
			continue
		for path: String in job.paths:
			if _batch_paths.has(path):
				return
	AdventureToolbar.retire_resource_batch(_batch)
	_batch = null
	_batch_paths.clear()

func _ready() -> void:
	set_process(not _jobs.is_empty())

func _process(_delta: float) -> void:
	for index: int in range(_jobs.size() - 1, -1, -1):
		if not _valid(_target(_jobs[index])):
			_jobs.remove_at(index)
	_retire_unused_batch()
	if _batch != null:
		var status: int = _batch.poll()
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			for resource: Resource in _batch.resources:
				_retain(resource)
			if status != ResourceLoader.THREAD_LOAD_LOADED:
				_isolate_failure(_batch_paths)
			else:
				for path: String in _batch_paths:
					var retry_index: int = _isolated.find(path)
					if retry_index >= 0:
						_isolated.remove_at(retry_index)
			_batch = null
			_batch_paths.clear()
	# 缓存命中的格无需等待正在加载的另一物种；每帧以时间和数量双重限制装配。
	var start: int = Time.get_ticks_usec()
	var drawn := 0
	var index := 0
	var missing := PackedStringArray()
	# 优先装配视口，剩余预算随后用于已挂载的相邻行，避免滚动时才开始读取。
	var prepare_nearby: bool = is_content_ready()
	while index < _jobs.size():
		var job: Dictionary = _jobs[index]
		var target: Control = _target(job)
		if not _visible(target) and not (prepare_nearby and job.nearby and _visible(target, false)):
			index += 1
			continue
		var ready := true
		var failed := false
		var refs: Array[Resource] = []
		for path: String in job.paths:
			var resource: Resource = _available(path)
			if resource == null:
				ready = false
				if _failed.has(path):
					failed = true
				elif not missing.has(path):
					missing.append(path)
			else:
				refs.append(resource)
		if not ready and not failed:
			index += 1
			continue
		if drawn >= MAX_DRAWS or (drawn > 0 and Time.get_ticks_usec() - start >= MAX_DRAW_USEC):
			break
		_jobs.remove_at(index)
		if ready:
			for resource: Resource in refs:
				_retain(resource)
			if job.draw.is_valid():
				job.draw.call()
		elif job.failed.is_valid():
			job.failed.call()
		else:
			var message := Label.new()
			message.text = Global.localization.revision_text("ui.adventure.ui.prepared_visual_queue._complete_current", "预览暂不可用")
			message.mouse_filter = Control.MOUSE_FILTER_IGNORE
			target.add_child(message)
		drawn += 1
	if _batch == null and not missing.is_empty():
		for path: String in missing:
			if _isolated.has(path):
				missing = PackedStringArray([path])
				break
		_batch_paths = missing
		_batch = Batch.new()
		if _batch.start(missing) != OK:
			_isolate_failure(missing)
			AdventureToolbar.retire_resource_batch(_batch)
			_batch = null
			_batch_paths.clear()
	_trim()
	if _jobs.is_empty() and _batch == null:
		set_process(false)

## 单路径失败才标记该资源不可用。合批失败则退回有限的逐路径诊断。
func _isolate_failure(paths: PackedStringArray) -> void:
	for path: String in paths:
		if _available(path) != null:
			continue
		if paths.size() == 1:
			if not _failed.has(path):
				_failed.append(path)
		elif not _isolated.has(path):
			_isolated.append(path)

## 冷资源通过同一 ResourceBatch 读取；不越过还在后台的原生请求。
func _available(path: String) -> Resource:
	if Pool.has_pending(path):
		return null
	return _residents.get(path, ResourceLoader.get_cached_ref(path))

func _retain(resource: Resource) -> void:
	var path: String = resource.resource_path
	if path.is_empty():
		return
	if not _residents.has(path):
		_residents[path] = resource
		_bytes += _weight(resource)
	_recent.erase(path)
	_recent.append(path)

func _weight(resource: Resource) -> int:
	var texture := resource as Texture2D
	return texture.get_width() * texture.get_height() * 4 if texture != null else 64 * 1024

func _trim() -> void:
	while _recent.size() > MAX_CACHE_ROOTS or _bytes > MAX_CACHE_BYTES:
		var path: String = _recent.pop_front()
		_bytes -= _weight(_residents[path])
		_residents.erase(path)

func is_content_ready() -> bool:
	for job: Dictionary in _jobs:
		if _visible(_target(job)):
			return false
	return true

func _target(job: Dictionary) -> Control:
	return (job.target as WeakRef).get_ref() as Control

func _valid(target: Control) -> bool:
	return is_instance_valid(target) and target.is_inside_tree() and not target.is_queued_for_deletion()

func _visible(target: Control, clipped: bool = true) -> bool:
	if not _valid(target):
		return false
	var bounds: Rect2 = target.get_global_rect()
	var ancestor: Node = target
	while ancestor is Control:
		var control: Control = ancestor
		if not control.visible and not bool(control.get_meta("preparing_modal", false)):
			return false
		if clipped and (control.clip_contents or control is ScrollContainer):
			bounds = bounds.intersection(control.get_global_rect())
			if not bounds.has_area():
				return false
		ancestor = control.get_parent()
	return not clipped or bounds.intersects(target.get_viewport_rect())

func _exit_tree() -> void:
	if _batch != null:
		AdventureToolbar.retire_resource_batch(_batch)
		_batch = null
	_jobs.clear()
	_residents.clear()
	_recent.clear()
	_bytes = 0
