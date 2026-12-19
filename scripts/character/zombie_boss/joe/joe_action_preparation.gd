## 单个动作的临时准备实体；复用工程唯一资源批次，不另建加载器、全局缓存或常驻四招资源。
extends Node2D

## 桌面后台读取、Android分帧读取与取消均沿用正式资源协议。
const Batch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 复用战场既有准备预算，不额外缓存资源。
const PrepBudget = preload("res://scripts/character/zombie_boss/shared/furnace_preparation_budget.gd")
## 纯表现巨人，只在召唤时持有轻量原生场景。
const Giants = preload("res://scripts/character/zombie_boss/joe/joe_giant_actors.gd")
## 当前动作脚本与音轨目录，均由批次提交。
const CODE_ROOT: String = "res://scripts/character/zombie_boss/joe/"
const ART_ROOT: String = "res://assets/adventure/zombies/joe/"
## 主线程单次演员准备预算；单个原生操作不可抢占，实际峰值另行记录。
const MAIN_BUDGET_USEC: int = 4000
## 已准备的当前特效实体，停止后随本实体释放。
## 屏障专用世界前景层：高于战场主体、掉落物和前景光效，低于交互 HUD。
const BOUNDARY_CANVAS_LAYER: int = 8
## ????????????????????????????????????????????????????UI???
const STELLAR_CANVAS_LAYER: int = 11
var fx: Node2D
## 仅屏障准备期间创建，布局重建、结束、取消时随动作回收。
var _foreground_layer: CanvasLayer
## 仅召唤持有的演员驱动；正式模式驱动同一批已登记巨人。
var giants: Node2D
## 只由当前动作持有的原声资源。
var sound: AudioStream
## 真实出招后演员死亡不再被误当准备失效；开始前仍严格验证演员存活。
var activated: bool = false
## 真实准备开销，用于诊断，不包含动作演出时间。
var timings: Dictionary = {"stages": [], "max_main_slice_ms": 0.0}
## 唯一临时资源批次，取消时不等待无法取消的底层原生任务。
var _batch: Batch
## 当前动作资源路径，用于无同步回退的完成交付。
var _paths: PackedStringArray = PackedStringArray()
## 当前请求名；空值表示已经释放。
var _request: StringName = &""
## 0后台等待、1身体绑定、2特效创建、3演员容器、4分帧演员、5就绪。
var _phase: int = 0
## 初始时刻用于报告真实等待，不推进演出时钟。
var _started_usec: int = 0
## 防止调用方在同一帧多次推进准备工作。
var _last_frame: int = -1
## 缓存几何所对应的场地布局，仅保存纯数值，显式预取后移动可分帧重建。
var _layout: int = 0
## 只借当前角色的结算器，表现预览为null。
var _combat: Node
## 当前模式所需的唯一巨人场景路径。
var _summon_scene: String = Giants.SCENE

## [param request] 已验证；[param body] 只提供精确原画依赖，不在调用栈中创建演员。
func begin(request: StringName, body: Node, combat: Node = null) -> Error:
	_request = request; _combat = combat
	_started_usec = Time.get_ticks_usec()
	_paths = body.call("resource_paths", request)
	_paths.append(CODE_ROOT + String(request) + "_fx.gd")
	_paths.append(ART_ROOT + String(request) + ".ogg")
	if is_instance_valid(_combat):
		_paths.append_array(_combat.call("resource_paths", request))
		_summon_scene = str(_combat.call("summon_scene_path"))
	if request == &"summon" and not _paths.has(_summon_scene): _paths.append(_summon_scene)
	_batch = Batch.new()
	return _batch.start(_paths)

## 每帧只执行一个明确阶段；[param body] 与 [param context] 始终属于当前Boss。
func advance(body: Node, context: Dictionary) -> int:
	if _phase == 5: return ResourceLoader.THREAD_LOAD_LOADED if is_prepared() else ResourceLoader.THREAD_LOAD_FAILED
	if _batch == null: return ResourceLoader.THREAD_LOAD_FAILED
	var frame: int = Engine.get_process_frames() # 帧号保护不依赖外部调用频率。
	if frame == _last_frame: return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	var work: PrepBudget.FrameWork = PrepBudget.current(Global.main_game) # 已有战场账本。
	var granted: int = MAIN_BUDGET_USEC # 加载阶段由后端负责接纳。
	if _phase != 0:
		granted = PrepBudget.allowance(work, &"joe_action_assembly", MAIN_BUDGET_USEC)
		if granted <= 0: return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	_last_frame = frame
	var phase_before: int = _phase # 区分资源读取与节点装配，避免重复计费。
	var started: int = Time.get_ticks_usec() # 包含失败路径的真实装配耗时。
	var result: int = _advance_stage(body, context, work, granted)
	if phase_before != 0: PrepBudget.charge(work, started)
	return result

## [param granted] 为本帧获准的准备时间；演员内部沿用其既有增量协议。
func _advance_stage(body: Node, context: Dictionary, work: PrepBudget.FrameWork, granted: int) -> int:
	var start: int = Time.get_ticks_usec() # 仅包住本次主线程切片。
	var phase: int = _phase # 本帧只处理进入时的阶段。
	var status: int = ResourceLoader.THREAD_LOAD_IN_PROGRESS # 默认等待下一自然帧。
	match phase:
		0:
			status = _batch.poll(work, &"joe_action_load")
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				_phase = 1
				status = ResourceLoader.THREAD_LOAD_IN_PROGRESS
		1:
			var ready: Dictionary = {} # 仅本次绑定时创建的路径到资源映射。
			for path: String in _paths: ready[path] = _batch.get_resource(path)
			if not bool(body.call("select", _request, ready)): return ResourceLoader.THREAD_LOAD_FAILED
			body.set("action", &"idle") # 预取期间保留正常呼吸，不提前发力。
			_phase = 2
		2:
			var script: GDScript = _batch.get_resource(CODE_ROOT + String(_request) + "_fx.gd") as GDScript # 已完成资源，不再load。
			sound = _batch.get_resource(ART_ROOT + String(_request) + ".ogg") as AudioStream
			if script == null or sound == null: return ResourceLoader.THREAD_LOAD_FAILED
			fx = script.new() as Node2D
			if fx == null: return ResourceLoader.THREAD_LOAD_FAILED
			if _request == &"boundary" or _request == &"stellar":
				_foreground_layer = CanvasLayer.new()
				var stellar: bool = _request == &"stellar"
				_foreground_layer.name = &"JoeStellarForeground" if stellar else &"JoeBoundaryForeground"
				_foreground_layer.layer = STELLAR_CANVAS_LAYER if stellar else BOUNDARY_CANVAS_LAYER
				_foreground_layer.follow_viewport_enabled = true
				add_child(_foreground_layer); _foreground_layer.add_child(fx)
			else:
				fx.top_level = true; fx.z_index = 4
				add_child(fx)
			fx.global_position = Vector2.ZERO
			fx.call("configure", context)
			_layout = _layout_signature(context)
			fx.hide() # 就绪前没有独立特效时钟或可见闪帧。
			_phase = 3 if _request == &"summon" else 5
		3:
			var scene: PackedScene = _batch.get_resource(_summon_scene) as PackedScene # 已准备的当前模式完整场景。
			if is_instance_valid(_combat): giants = _combat.call("create_summon", context, scene) as Node2D
			else:
				giants = Giants.new()
				if not giants.configure(context, scene): giants.free(); giants = null
			if giants == null: return ResourceLoader.THREAD_LOAD_FAILED
			giants.top_level = true; add_child(giants); giants.global_position = Vector2.ZERO
			_phase = 4
		4:
			status = giants.prepare_next(granted)
			if status == ResourceLoader.THREAD_LOAD_LOADED: _phase = 5
	var milliseconds: float = float(Time.get_ticks_usec() - start) / 1000.0 # 本阶段可归因的CPU墙钟开销。
	timings["max_main_slice_ms"] = maxf(float(timings["max_main_slice_ms"]), milliseconds)
	if phase != 0 or _phase != 0: timings["stages"].append({"phase": phase, "main_ms": milliseconds})
	if _phase == 5:
		timings["wall_ms"] = float(Time.get_ticks_usec() - _started_usec) / 1000.0
		return ResourceLoader.THREAD_LOAD_LOADED
	return status

## 就绪后允许外部立即开始；未就绪时返回false而不等待。
func is_prepared() -> bool:
	return _phase == 5 and (activated or _request != &"summon" or (is_instance_valid(giants) and bool(giants.call("is_prepared"))))

## [param context] 变更时只撤回旧几何/演员，保留已加载资源，下一帧按原预算重建。
func refresh_layout(context: Dictionary) -> void:
	if not is_prepared() or _layout == _layout_signature(context): return
	_release_fx()
	if is_instance_valid(giants): giants.stop(); giants.queue_free()
	fx = null; giants = null; _phase = 2

## 与缓存几何有关的实际布局，不把连续呼吸或动态植物位置纳入失效条件。
func _layout_signature(context: Dictionary) -> int:
	return hash([context.get("feet"), context.get("bounds"), context.get("rows"), context.get("barrier_x"), context.get("body_height"), context.get("fx_height")])

## 统一释放特效及独占画布，避免屏障重建后残留前景层。
func _release_fx() -> void:
	if is_instance_valid(fx):
		fx.call("stop"); fx.hide()
		if not is_instance_valid(_foreground_layer): fx.queue_free()
	if is_instance_valid(_foreground_layer): _foreground_layer.hide(); _foreground_layer.queue_free()
	_foreground_layer = null; fx = null

## 结束/打断/换预取目标统一归还本次资源，不清其他Boss的批次。
func stop() -> void:
	if _batch != null: _batch.cancel()
	_batch = null
	_release_fx()
	if is_instance_valid(giants): giants.stop(); giants.queue_free()
	fx = null; giants = null; sound = null
	_paths.clear(); _request = &""; _phase = -1; _combat = null

## 父角色直接离场时也撤回准备任务与演员，不遗留后台交付资格。
func _exit_tree() -> void:
	stop()
