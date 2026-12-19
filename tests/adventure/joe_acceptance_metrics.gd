## 乔的原生录制资源采样：区分录片与墙钟性能，不把活跃演员的纹理变化直接认定为泄漏。
extends "res://tests/adventure/native_scene_metrics.gd"

## 仅实时模式创建的连续帧观察器；视口剖析和外部捕获分别标记。
const FrameTimes = preload("res://tests/adventure/native_frame_times.gd")
## 本次运行是否使用真实墙钟，不在动作结束时关闭基线/待机采样。
var _realtime: bool = false
## 无截图、无新视口的实时观察器，非实时运行保持为空。
var _timings: FrameTimes
## 最近一次独立准备结果，供动作报告关联，不混入持续帧率。
var _preparation: Dictionary = {}

## [param tree]、[param actors] 提供真实基线；[param realtime] 排除录片/截图计时。
## [param profile_viewports] 开启额外剖析；[param capture] 单独标记外部捕获，二者不能混称。
func begin(tree: SceneTree, actors: Dictionary, realtime: bool = false, profile_viewports: bool = false, capture: bool = false) -> void:
	assert(not profile_viewports or realtime, "Viewport profiling requires realtime mode")
	_realtime = realtime
	var profile_furnace: bool = realtime and "--profile-furnace" in OS.get_cmdline_user_args() # 独立CPU仪表同样会增加剖析开销。
	report.merge({"realtime": realtime, "profiled": profile_viewports or profile_furnace, "profile_viewports": profile_viewports, "profile_furnace": profile_furnace, "capture": capture})
	if realtime:
		_timings = FrameTimes.new()
		_timings.configure(tree, profile_viewports, capture, profile_furnace)
		report["timing_config"] = _timings.metadata()
	_begin_resources(tree, actors)
	if _timings != null:
		_timings.begin_window(&"baseline")

## 结束预热；后续角色和效果的读数不再污染基线。
func end_baseline() -> void:
	_close_period()
	_phase = &"idle"
	viewports = _viewports_live
	_viewports_peak = viewports
	report["subviewports_before"] = viewports
	report["baseline_min"] = _values(baseline_min)
	report["baseline_max"] = _values(baseline_max)
	print("JOE_BASELINE ", JSON.stringify({"min": _values(baseline_min), "max": _values(baseline_max), "subviewports": viewports}))

## 以 [param label] 标记 [param node]；之后只通过弱引用核验节点确实退出。
func watch_node(node: Node, label: StringName) -> void:
	_watch_node(node, label)
	if label == &"joe" and _timings != null:
		_timings.begin_window(&"idle")

## 在请求 [param label] 前结束待机并独立观察准备等待，包含异步加载的真实墙钟。
func begin_preparation(label: StringName) -> void:
	_close_period()
	_phase = &"prepare"
	_preparation = {"action": label}
	if _timings != null:
		_timings.begin_window(&"preparation")

## 在action_started处记录 [param label] 的 [param milliseconds]；[param details] 保留请求调用和各准备阶段实测值。
func record_preparation(label: StringName, milliseconds: float, details: Dictionary = {}) -> void:
	assert(_preparation.get("action", label) == label and milliseconds >= 0.0)
	_preparation = {"action": label, "wall_ms": milliseconds, "action_index": report["actions"].size(), "details": details.duplicate(true)}
	if _timings != null:
		_preparation["frame_times"] = _timings.finish_window()
	report["preparations"].append(_preparation.duplicate(true))

## 为 [param label] 开始峰值采样；[param realtime] 只能由已排除录片和截图的入口传入。
func start_action(label: StringName, realtime: bool) -> void:
	assert(realtime == _realtime, "Realtime mode must be configured before baseline")
	_close_period()
	_phase = &"action"
	action_peak = snapshot()
	draw_peak = 0.0
	print("JOE_MEMORY_ACTION_BEGIN ", label, " ", JSON.stringify(_values(action_peak)))
	if _timings != null:
		_timings.begin_window(&"action")

## 每个真实引擎帧采样一次；全程不创建纹理、视口或屏幕读回。
func sample() -> void:
	_sample_resources()

## 输出 [param label] 的实际峰值并检查 [param tree] 未新增全屏渲染目标。
func report_action(label: StringName, tree: SceneTree) -> void:
	var timing: Dictionary = _timings.finish_window() if _timings != null else {} # 先停止帧观察，排除报告排序与树检查的开销。
	var count: int = viewport_count(tree) # 动作边界的真实视口数。
	assert(count == viewports and _viewports_peak == viewports, "Joe action added a transient or retained SubViewport")
	var result: Dictionary = {"action": label, "peak": _values(action_peak), "draw_peak": draw_peak, "subviewports": count, "realtime": _realtime, "profiled": report["profiled"], "capture": report["capture"]} # 本招只写实际测量字段。
	result["preparation"] = _preparation.duplicate(true)
	if _realtime:
		result.merge(timing, true)
		print("JOE_REALTIME ", JSON.stringify(result))
	report["actions"].append(result)
	print("JOE_MEMORY_ACTION_END ", JSON.stringify(result))
	_phase = &"idle"
	if _timings != null:
		_timings.begin_window(&"idle")

## 在删除乔之前结束待机；把延迟释放等待与正常待机帧分开。
func begin_cleanup() -> void:
	_close_period()
	_phase = &"cleanup"
	if _timings != null:
		_timings.begin_window(&"cleanup")

## 在图形服务器延迟释放等待之后，开启一段稳定退出采样窗口。
func begin_release() -> void:
	_close_period()
	_phase = &"release"
	if _timings != null:
		_timings.begin_window(&"release")
	sample()

## [param actors] 是退出时仍在活动的原生演员；内存增量只报告，不归罪于乔。
## [param tree] 核验视口回落，并确认所有登记的角色弱引用已失效。
func finish(tree: SceneTree, actors: Dictionary) -> void:
	_close_period()
	if _timings != null:
		_timings.stop()
	_timings = null
	_finish_resources(tree, actors)
	var battle: Node = Global.main_game # 结束时仍存活的正式场景，随后入口才关闭它。
	var director: Node = battle.get_node_or_null("FurnaceDirector") if is_instance_valid(battle) else null # CPU仪表是可选能力，旧导演无需改动。
	if director != null and director.has_method(&"furnace_cpu_profile_report"):
		report["furnace_cpu_profile"] = director.call(&"furnace_cpu_profile_report")
	print("JOE_MEMORY_FINAL ", JSON.stringify(report))

## 保存非动作阶段的完整墙钟窗口；每段待机分别保留，避免冷加载或清理混入。
func _close_period() -> void:
	if _timings == null:
		return
	var period: Dictionary = _timings.finish_window() # 空值表示准备结果已经单独取走。
	if period.is_empty():
		return
	if period["phase"] == &"idle":
		report["idle_frame_times"].append(period)
	else:
		report[str(period["phase"]) + "_frame_times"] = period

