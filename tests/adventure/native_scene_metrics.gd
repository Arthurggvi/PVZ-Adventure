## 原生验收资源监视基类；只观察场景内存、视口生命周期和角色弱引用，不归因伪造泄漏。
extends RefCounted

## 统一使用MiB输出纹理与视频内存。
const MIB: float = 1048576.0
## 监视器量化余量，不是角色所有权或泄漏判据。
const TEXTURE_RANGE_MARGIN_MIB: float = 0.5
## 角色创建前的最小资源读数。
var baseline_min: Vector3 = Vector3(INF, INF, INF)
## 角色创建前的最大资源读数。
var baseline_max: Vector3 = Vector3.ZERO
## 全程纹理、视频内存与CPU process毫秒峰值。
var peak: Vector3 = Vector3.ZERO
## 当前动作的三项峰值。
var action_peak: Vector3 = Vector3.ZERO
## 角色释放后窗口的最小读数。
var released_min: Vector3 = Vector3(INF, INF, INF)
## 角色释放后窗口的最大读数。
var released_max: Vector3 = Vector3.ZERO
## 基线中实际存在的SubViewport数量。
var viewports: int = 0
## 信号维护的当前视口数，避免逐帧遍历。
var _viewports_live: int = 0
## 能捕获同招内短暂创建又删除的视口峰值。
var _viewports_peak: int = 0
## 当前动作的实际draw call峰值。
var draw_peak: float = 0.0
## 当前资源观察阶段，由具体验收入口切换。
var _phase: StringName = &"idle"
## 不延长角色寿命的弱引用集合。
var _watched: Dictionary = {}
## 输出只包含真实观测；帧数据由实时观察器追加。
var report: Dictionary = {"actions": [], "preparations": [], "idle_frame_times": [], "memory_attribution": "scene_monitors_include_native_actors"}

## 返回纹理MiB、视频MiB与CPU process毫秒；第三项不是GPU耗时。
func snapshot() -> Vector3:
	return Vector3(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MIB, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MIB, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)

## 只在边界扫描 [param tree] 的真实SubViewport，不增加逐帧树遍历。
func viewport_count(tree: SceneTree) -> int:
	return tree.root.find_children("*", "SubViewport", true, false).size()

## [param tree] 提供生命周期信号；[param actors] 记录活跃原生演员作为内存变化语境。
func _begin_resources(tree: SceneTree, actors: Dictionary) -> void:
	viewports = viewport_count(tree)
	_viewports_live = viewports
	_viewports_peak = viewports
	tree.node_added.connect(_on_node_added)
	tree.node_removed.connect(_on_node_removed)
	_phase = &"baseline"
	report["native_actors_before"] = actors.duplicate(true)
	report["subviewports_before"] = viewports
	_sample_resources()

## 每帧只查询三个现有监视器；不创建纹理、视口或屏幕读回。
func _sample_resources() -> void:
	var current: Vector3 = snapshot() # 当帧实际引擎监视器值。
	peak = Vector3(maxf(peak.x, current.x), maxf(peak.y, current.y), maxf(peak.z, current.z))
	if _phase == &"baseline":
		baseline_min = Vector3(minf(baseline_min.x, current.x), minf(baseline_min.y, current.y), minf(baseline_min.z, current.z))
		baseline_max = Vector3(maxf(baseline_max.x, current.x), maxf(baseline_max.y, current.y), maxf(baseline_max.z, current.z))
	elif _phase == &"release":
		released_min = Vector3(minf(released_min.x, current.x), minf(released_min.y, current.y), minf(released_min.z, current.z))
		released_max = Vector3(maxf(released_max.x, current.x), maxf(released_max.y, current.y), maxf(released_max.z, current.z))
	elif _phase == &"action":
		action_peak = Vector3(maxf(action_peak.x, current.x), maxf(action_peak.y, current.y), maxf(action_peak.z, current.z))
		draw_peak = maxf(draw_peak, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))

## 以 [param label] 标记 [param node]，保存弱引用供结束时验证实际退出。
func _watch_node(node: Node, label: StringName) -> void:
	_watched[label] = weakref(node)
	report["watched_roles"] = _watched.keys()

## [param tree] 验证视口和弱引用回收；[param actors] 表示仍活跃的正式演员。
func _finish_resources(tree: SceneTree, actors: Dictionary) -> void:
	var count: int = viewport_count(tree) # 删除乔后实际渲染目标数量。
	assert(count == viewports, "SubViewport count did not return to baseline")
	for label: StringName in _watched: # 不把比较演员遗留误归罪于纹理监视器。
		var reference: WeakRef = _watched[label] # 不转为持久强引用。
		assert(reference.get_ref() == null, "Acceptance actor remained alive: " + String(label))
	report["released_min"] = _values(released_min)
	report["released_max"] = _values(released_max)
	report["peak"] = _values(peak)
	report["texture_delta_from_warm_max_mib"] = released_min.x - baseline_max.x
	report["texture_range_margin_mib"] = TEXTURE_RANGE_MARGIN_MIB
	report["texture_returned_to_warm_range"] = released_min.x <= baseline_max.x + TEXTURE_RANGE_MARGIN_MIB
	report["subviewports_after"] = count
	report["subviewports_peak"] = _viewports_peak
	report["native_actors_after"] = actors.duplicate(true)
	report["watched_actors_released"] = true
	_phase = &"idle"
	tree.node_added.disconnect(_on_node_added)
	tree.node_removed.disconnect(_on_node_removed)

## 将完整报告写入 [param path]，空路径只保留标准输出；不写正式用户存档。
func save_report(path: String) -> void:
	if path.is_empty():
		return
	assert(DirAccess.make_dir_recursive_absolute(path.get_base_dir()) == OK)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE) # 隔离验收目录下的完整报告。
	assert(file != null, "Cannot write acceptance report")
	file.store_string(JSON.stringify(report, "\t"))
	file.close()

## 把 [param value] 转为明确单位的资源字段。
func _values(value: Vector3) -> Dictionary:
	return {"texture_mib": value.x, "video_mib": value.y, "cpu_process_ms": value.z}

## [param node] 为SubViewport时同步计数，不保存该节点引用。
func _on_node_added(node: Node) -> void:
	if node is SubViewport:
		_viewports_live += 1
		_viewports_peak = maxi(_viewports_peak, _viewports_live)

## [param node] 离树时同步计数，重新挂载仍会触发新增信号。
func _on_node_removed(node: Node) -> void:
	if node is SubViewport:
		_viewports_live = maxi(0, _viewports_live - 1)
