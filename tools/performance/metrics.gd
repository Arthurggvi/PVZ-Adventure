## 仅供仓外验收进程使用的采样器；不注册 Autoload，不读取纹理像素。
extends RefCounted

## 由运行器提供的根资源路径清单，用于只读驻留检查。
var paths: PackedStringArray = []
## 帧间隔、引擎进程及物理耗时的原始样本（毫秒）。
var _series: Dictionary = {}
## 上次完成的真实采样时刻。
var _last_usec: int
## 采样期内的引擎计数峰值。
var _peak: Dictionary = {}

## 初始化一段独立的采样窗口。
func begin() -> void:
	_series = {"frame_ms": [], "process_ms": [], "physics_ms": [], "draw_calls": []}
	_peak.clear()
	_last_usec = Time.get_ticks_usec()

## 每个已呈现游戏帧采样一次，不把采集器作为正式游戏帧任务。
func tick() -> void:
	var now: int = Time.get_ticks_usec() # 单调时钟，避免系统时钟跳变。
	_series.frame_ms.append(float(now - _last_usec) / 1000.0)
	_last_usec = now
	_series.process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_series.physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_series.draw_calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var counters: Dictionary = _counters() # 引擎原生计数，不读取显存内容。
	for key: String in counters:
		_peak[key] = maxf(float(_peak.get(key, 0)), float(counters[key]))

## 汇总采样分布，不以平均 FPS 掩盖尖峰。
func finish() -> Dictionary:
	var result := {"frames": _series.frame_ms.size(), "peak": _peak.duplicate()} # 独立结果。
	for key: String in _series:
		var values: Array = _series[key].duplicate() # 排序仅在采样窗口结束后发生。
		values.sort()
		if values.is_empty():
			continue
		result[key] = {"p50": _quantile(values, 0.5), "p95": _quantile(values, 0.95),
			"p99": _quantile(values, 0.99), "max": values[-1]}
	return result

## [param values] 已排序样本；[param q] 为 0..1 分位点，使用最近秩。
static func _quantile(values: Array, q: float) -> float:
	return float(values[clampi(ceili(q * values.size()) - 1, 0, values.size() - 1)])

## 引擎内存统计为字节；它不等于系统 RSS 或驱动实际分配。
static func _counters() -> Dictionary:
	return {"video_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		"texture_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
		"buffer_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED),
		"static_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"collision_pairs": Performance.get_monitor(Performance.PHYSICS_2D_COLLISION_PAIRS)}

## [param scene] 为当前场景根；空表示仅全局服务，按实际节点枚举合成通道。
func snapshot(scene: Node) -> Dictionary:
	var result := _counters() # 窗口之外的瞬时计数。
	var cached: PackedStringArray = [] # 仅记录已缓存路径，绝不调用 load。
	for path: String in paths:
		if ResourceLoader.has_cached(path):
			cached.append(path)
	result["cached_paths"] = Array(cached)
	result["viewports"] = []
	result["backbuffer_copies"] = []
	if is_instance_valid(scene):
		for viewport: SubViewport in scene.find_children("*", "SubViewport", true, false):
			result.viewports.append({"path": str(scene.get_path_to(viewport)), "width": viewport.size.x,
				"height": viewport.size.y, "mode": viewport.render_target_update_mode, "hdr": viewport.use_hdr_2d})
		for copy: BackBufferCopy in scene.find_children("*", "BackBufferCopy", true, false):
			result.backbuffer_copies.append({"path": str(scene.get_path_to(copy)), "mode": copy.copy_mode,
				"visible": copy.is_visible_in_tree()})
	return result
