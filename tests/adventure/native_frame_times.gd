## 无截图实时帧采样；process帧与实际绘制帧分列，准备/动作/待机按真实边界分窗。
extends RefCounted

## 帧间隔与阈值计数的有界统计。
const Stats = preload("res://tests/adventure/native_sample_stats.gd")
## 默认关闭的原生视口CPU/GPU剖析。
const ViewportTimes = preload("res://tests/adventure/native_viewport_times.gd")
## 只用于连接和退出时断开process_frame，不拥有正式战斗场景。
var _tree: SceneTree
## 当前窗口名，空值表示不记录边界间的报告生成开销。
var _phase: StringName = &""
## 当前窗口开始墙钟，单位微秒。
var _start: int = 0
## 上一次process_frame的墙钟；首个半帧不加入分位数。
var _previous: int = 0
## 当前窗口开始时的实际绘制帧号。
var _draw_start: int = 0
## 当前窗口实际收到的process_frame数量。
var _events: int = 0
## 连续process帧间隔，统计单位毫秒。
var _frames: Stats = Stats.new()
## 显式启用时才创建的视口计时器。
var _viewports: ViewportTimes
## 是否正在额外记录视口剖析；独立于外部视频捕获状态。
var _profiled: bool = false
## 是否启用熔炉CPU阶段仪表，独立于视口计时开关。
var _profile_furnace: bool = false
## 是否同时进行外部桌面/音频捕获；不可把这类运行当作无捕获基线。
var _capture: bool = false

## 只由已排除MovieMaker和截图的实时入口调用；[param tree] 提供帧信号。
## [param profile_viewports] 开启视口计时；[param capture] 描述外部捕获；[param profile_furnace] 描述CPU阶段仪表。
func configure(tree: SceneTree, profile_viewports: bool, capture: bool, profile_furnace: bool = false) -> void:
	_tree = tree
	_profiled = profile_viewports or profile_furnace
	_profile_furnace = profile_furnace
	_capture = capture
	if profile_viewports:
		_viewports = ViewportTimes.new()
		_viewports.configure(tree)
	tree.process_frame.connect(_sample)

## 给每个窗口记录真实运行条件，区分VSync、无cap、剖析和外部捕获。
func metadata() -> Dictionary:
	return {"realtime": true, "profiled": _profiled, "profile_viewports": _viewports != null, "profile_furnace": _profile_furnace, "capture": _capture, "engine_frame_cap": Engine.max_fps, "simulation_time_scale": Engine.time_scale, "physics_ticks_per_second": Engine.physics_ticks_per_second, "vsync_mode": DisplayServer.window_get_vsync_mode(), "window_mode": DisplayServer.window_get_mode(), "rendering_method": str(RenderingServer.call(&"get_current_rendering_method")) if RenderingServer.has_method(&"get_current_rendering_method") else "unavailable", "engine_version": Engine.get_version_info().get("string", "unknown"), "viewport_profiling": _viewports.describe() if _viewports != null else {"enabled": false, "status": "not_requested"}}

## 开启 [param phase]；调用方必须先结束前一窗口，避免混入准备等待或报告排序耗时。
func begin_window(phase: StringName) -> void:
	assert(_phase.is_empty(), "Timing window was not closed")
	_frames = Stats.new()
	_events = 0
	_previous = 0
	_draw_start = Engine.get_frames_drawn()
	_start = Time.get_ticks_usec()
	_phase = phase
	if _viewports != null:
		_viewports.begin_window()

## 独立监听真实process帧，入口等待绑定/释放时同样持续采样，不使用模拟delta。
func _sample() -> void:
	if _phase.is_empty():
		return
	var now: int = Time.get_ticks_usec() # 墙钟不受Engine.time_scale或固定录片步长伪装。
	_events += 1
	if _previous > 0:
		_frames.add(float(now - _previous) / 1000.0)
	_previous = now

## 返回并关闭当前窗口；首个半帧排除，绘制帧总数按引擎实际计数器计算。
func finish_window() -> Dictionary:
	if _phase.is_empty():
		return {}
	var phase: StringName = _phase # 先关闭观察，再排序，剖析结束开销不进入下一个窗口。
	_phase = &""
	var seconds: float = float(Time.get_ticks_usec() - _start) / 1000000.0 # 包括窗口的实际首尾墙钟。
	var draws: int = Engine.get_frames_drawn() - _draw_start # 不用采样帧或固定delta替代实际绘制帧数。
	var frame_stats: Dictionary = _frames.summary() # p50/p95/p99使用最近秩，最大值和阈值桶完整。
	var result: Dictionary = metadata() # 保留旧action报告中的运行条件字段。
	result.merge({"phase": phase, "wall_seconds": seconds, "drawn_frames": draws, "sampled_frames": _frames.count, "process_frame_events": _events, "mean_draw_fps": float(draws) / seconds if seconds > 0.0 and draws >= 0 else null, "first_partial_frame_excluded": true, "wall_frame_mean_ms": frame_stats["mean_ms"], "wall_frame_p50_ms": frame_stats["p50_ms"], "wall_frame_p95_ms": frame_stats["p95_ms"], "wall_frame_p99_ms": frame_stats["p99_ms"], "wall_frame_max_ms": frame_stats["max_ms"], "wall_frame_over_20_ms": frame_stats["over_20_ms"], "wall_frame_over_25_ms": frame_stats["over_25_ms"], "wall_frame_over_33_33_ms": frame_stats["over_33_33_ms"], "wall_frame_over_50_ms": frame_stats["over_50_ms"], "wall_frame_statistics": frame_stats})
	if _viewports != null:
		result["viewport_times"] = _viewports.finish_window()
	return result

## 显式退出时撤回观察与视口测量，不留下跨场景信号或强引用。
func stop() -> void:
	_phase = &""
	if _tree != null and _tree.process_frame.is_connected(_sample):
		_tree.process_frame.disconnect(_sample)
	if _viewports != null:
		_viewports.stop()
	_viewports = null
	_tree = null
