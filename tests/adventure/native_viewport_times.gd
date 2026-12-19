## 可选视口CPU/GPU剖析；只读取实际绘制窗口，不让UPDATE_DISABLED历史帧重复计费。
extends RefCounted

## 毫秒分布和零读数统计。
const Stats = preload("res://tests/adventure/native_sample_stats.gd")
## 原熔炉四视口的拥有者；仅使用现有时钟识别本帧是否真的调度更新。
const RENDERER_PATH: String = "res://scripts/adventure/john_furnace/furnace_renderer.gd"
## 三个正式RenderingServer计时接口，缺少任一个便报告不可用。
const METHODS: Array[StringName] = [&"viewport_set_measure_render_time", &"viewport_get_measured_render_time_cpu", &"viewport_get_measured_render_time_gpu"]
## 当前接口是否全部可用；不等同于已经取得正值样本。
var enabled: bool = false
## 开启时存在的根视口及SubViewport，只保存弱引用和RID。
var _entries: Array[Dictionary] = []
## 熔炉渲染器弱引用，不延长正式场景寿命。
var _renderer: WeakRef
## 上次绘制前观察到的光学更新时间；是浮点秒，不能截成整数。
var _last_optical_time: float = 0.0
## 当前是否位于一个被报告的窗口。
var _active: bool = false
## 当前窗口实际收到的绘制完成信号数。
var _draw_events: int = 0
## 当前窗口确实调度了光学更新的绘制帧数。
var _optical_updates: int = 0
## 引擎跨视口渲染准备CPU时间，不含GDScript _process。
var _setup: Stats = Stats.new()
## 剖析读取本身的墙钟成本，防止把插桩当作免费。
var _probe: Stats = Stats.new()
## 可选的全局CPU准备接口能力。
var _has_setup: bool = false

## 仅在显式实时剖析时调用；[param tree] 提供已有视口，绝不创建新的渲染目标。
func configure(tree: SceneTree) -> void:
	for method: StringName in METHODS: # 动态探测真实引擎能力，兼容接口不可用时的诚实降级。
		if not RenderingServer.has_method(method):
			return
	enabled = true
	_has_setup = RenderingServer.has_method(&"get_frame_setup_time_cpu")
	_register(tree.root, true)
	for node: Node in tree.root.find_children("*", "SubViewport", true, false): # 只在起点扫描一次原有四个离屏目标。
		_register(node as Viewport, false)
	RenderingServer.frame_pre_draw.connect(_before_draw)
	RenderingServer.frame_post_draw.connect(_after_draw)

## 为 [param viewport] 记录标识；[param root] 区分主窗口与需要更新资格的离屏视口。
func _register(viewport: Viewport, root: bool) -> void:
	var role: String = "root" if root else "unknown" # 无法证明更新来源的视口不采集旧计时。
	var history_index: int = -1 # 双历史缓冲中的实际下标。
	var parent: Node = viewport.get_parent() # 原熔炉视口由BoardArt直接拥有。
	if not root and parent != null and parent.get_script() != null and parent.get_script().resource_path == RENDERER_PATH:
		_renderer = weakref(parent)
		_last_optical_time = float(parent.get("_last_frame"))
		if viewport == parent.get("_disk"):
			role = "disk"
		elif viewport == parent.get("_deposit"):
			role = "deposit"
		else:
			var history: Array = parent.get("_history") # 配置边界短暂读取，不持有数组或视口强引用。
			history_index = history.find(viewport)
			role = "history" if history_index >= 0 else "unknown"
	var rid: RID = viewport.get_viewport_rid() # 正式视口的现有渲染句柄。
	var dimensions: Vector2 = viewport.get_visible_rect().size # 报告尺寸，单位为该视口像素。
	_entries.append({"ref": weakref(viewport), "rid": rid, "path": str(viewport.get_path()), "role": role, "history_index": history_index, "size": [dimensions.x, dimensions.y], "cpu": Stats.new(), "gpu": Stats.new(), "eligible": false, "scheduled": 0, "skipped": 0})
	RenderingServer.call(&"viewport_set_measure_render_time", rid, true)

## 返回启用情况和范围；实际可用性另由每个窗口的正值/零值样本判定。
func describe() -> Dictionary:
	return {"enabled": enabled, "status": "awaiting_observations" if enabled else "rendering_server_api_unavailable", "viewport_count": _entries.size(), "update_gate": "furnace_last_frame_and_read_index", "readout": "last_completed_render_ms", "zero_policy": "unavailable_not_zero_cost", "totals": "per_viewport_only_no_stale_sum"}

## 开始一个独立统计窗口，不重置跨窗口的光学更新时间。
func begin_window() -> void:
	_active = enabled
	_draw_events = 0
	_optical_updates = 0
	_setup = Stats.new()
	_probe = Stats.new()
	for entry: Dictionary in _entries: # 不重新遍历场景或分配GPU资源。
		entry["cpu"] = Stats.new()
		entry["gpu"] = Stats.new()
		entry["eligible"] = false
		entry["scheduled"] = 0
		entry["skipped"] = 0

## 在绘制前读取原有光学时钟；不调用会跨渲染线程同步的viewport_get_update_mode。
func _before_draw() -> void:
	var optical_changed: bool = false # 只有真实推进光学时间才认为三个RT在本帧更新。
	var writing_history: int = -1 # advance完成后_read_index就是刚写入的历史目标。
	var renderer: Node = _renderer.get_ref() as Node if _renderer != null else null # 临时读取现存拥有者。
	if is_instance_valid(renderer):
		var stamp: float = float(renderer.get("_last_frame")) # 使用原始浮点秒值，不降低更新判定精度。
		optical_changed = stamp != _last_optical_time
		_last_optical_time = stamp
		writing_history = int(renderer.get("_read_index"))
	if not _active:
		return
	_optical_updates += int(optical_changed)
	for entry: Dictionary in _entries: # 根视口每次绘制采样，历史缓冲仅采刚写入的一张。
		entry["eligible"] = entry["role"] == "root" or (optical_changed and (entry["role"] == "disk" or entry["role"] == "deposit" or (entry["role"] == "history" and entry["history_index"] == writing_history)))

## 绘制后读取各自最近一次渲染耗时；零值保留为不可用证据，不填充0成本分布。
func _after_draw() -> void:
	if not _active:
		return
	var begin: int = Time.get_ticks_usec() # 包括本次计时查询和统计更新的实际插桩成本。
	_draw_events += 1
	for entry: Dictionary in _entries: # 最多为已有根视口和四个原生离屏目标读取。
		if not entry["eligible"] or not is_instance_valid((entry["ref"] as WeakRef).get_ref()):
			entry["skipped"] = int(entry["skipped"]) + 1
			continue
		entry["scheduled"] = int(entry["scheduled"]) + 1
		(entry["cpu"] as Stats).add(float(RenderingServer.call(&"viewport_get_measured_render_time_cpu", entry["rid"])), true)
		(entry["gpu"] as Stats).add(float(RenderingServer.call(&"viewport_get_measured_render_time_gpu", entry["rid"])), true)
		entry["eligible"] = false
	if _has_setup:
		_setup.add(float(RenderingServer.call(&"get_frame_setup_time_cpu")), true)
	_probe.add(float(Time.get_ticks_usec() - begin) / 1000.0)

## 结束窗口，返回各视口独立分布；没有正值的CPU/GPU样本会明确标为不可用。
func finish_window() -> Dictionary:
	_active = false
	var result: Dictionary = describe() # 每个阶段自带测量口径，便于独立比较。
	result["status"] = ("observed_readouts" if _draw_events > 0 else "no_draw_events") if enabled else "rendering_server_api_unavailable"
	var viewports: Array[Dictionary] = [] # 仅输出标识和统计，不输出RID或节点引用。
	for entry: Dictionary in _entries: # 两个history缓冲分别列出，避免静止帧重复计费。
		viewports.append({"path": entry["path"], "role": entry["role"], "history_index": entry["history_index"], "size": entry["size"], "scheduled_render_reads": entry["scheduled"], "skipped_not_updated_or_unavailable": entry["skipped"], "cpu_ms": (entry["cpu"] as Stats).summary(), "gpu_ms": (entry["gpu"] as Stats).summary()})
	result.merge({"frame_post_draw_events": _draw_events, "optical_updates": _optical_updates, "viewports": viewports, "render_setup_cpu_ms": _setup.summary(), "probe_cpu_ms": _probe.summary(), "probe_scope": "post_draw_queries_and_accumulation_only"})
	return result

## 关闭本次显式启用的计时并断开信号；不释放任何原生视口。
func stop() -> void:
	_active = false
	if enabled:
		RenderingServer.frame_pre_draw.disconnect(_before_draw)
		RenderingServer.frame_post_draw.disconnect(_after_draw)
		for entry: Dictionary in _entries: # 只有仍存在的视口才能撤回测量开关。
			if is_instance_valid((entry["ref"] as WeakRef).get_ref()):
				RenderingServer.call(&"viewport_set_measure_render_time", entry["rid"], false)
	enabled = false
	_entries.clear()
	_renderer = null
