## 同一乔身体的自然时钟关节验收；只关闭光效，不改动作曲线、产品尺寸或姿态时刻。
extends Node2D

## 工程既有临时资源门面，后台准备完成后再绑定身体原画。
const Batch = preload("res://scripts/ui/transitions/resource_load_batch.gd")
## 正式身体实现；验收不复制或重制角色。
const Body = preload("res://scripts/character/zombie_boss/joe/joe_body.gd")
## 完整动作周期沿用正式控制器的唯一时间表。
const Timing = preload("res://scripts/character/zombie_boss/joe/joe_action_timing.gd")
## 单次动作少量代表时刻，截图只观察首个实际达到阈值的已绘制帧。
const SHOTS: Array[float] = [.25, .4, .55, .75, .96, 1.2, 1.65, 2.05, 2.6, 3.0]
## 本次验收身体；500像素仅用于放大关节，不写回产品实例。
var _body: Body
## 当前资源批次，退出时归还，不引入其他加载器。
var _batch: Batch
## 当前公开动作名称，仅允许挥指和电压。
var _focus: StringName = &""
## 显式传入的截图目录；空值只播放，不读取GPU画面。
var _shots_dir: String = ""
## 本次动作累计真实process秒数，不按截图时刻跳转。
var _elapsed: float = 0.0
## 包括收势后待机在内的连续身体时钟。
var _clock: float = 0.0
## 首个自然process只标记动作起点，不把资源绑定上一帧的delta算入动作。
var _started: bool = false
## 完整动作结束时的连续时钟，用于自然保留待机尾段。
var _idle_since: float = -1.0
## 下一个尚未观察到的截图阈值索引。
var _shot_index: int = 0
## 有界的截图信息，只含纯数值和文件名。
var _shots: Array[Dictionary] = []
## 最多十项后台PNG编码任务；结果仅在完成并join后读取。
var _writes: Array[Dictionary] = []
## 显示动作名与真实采样秒数，便于逐帧对照。
var _label: Label
## 保证失败、正常完成和超时只关闭一次。
var _closing: bool = false

## 本入口需要原生图形渲染，并明确排除MovieMaker及固定模拟步长。
func _ready() -> void:
	set_process(false)
	get_tree().current_scene = null
	for argument: String in OS.get_cmdline_args(): # 固定帧模拟不能冒充自然播放。
		if argument.begins_with("--write-movie") or argument.begins_with("--fixed-fps"):
			_fail("Body fidelity requires natural process timing"); return
	if DisplayServer.get_name() == "headless": _fail("Body fidelity requires graphics"); return
	_focus = StringName(_argument("--focus=")); _shots_dir = _argument("--shots=")
	if _focus not in [&"summon", &"voltage"]: _fail("Expected --focus=summon or voltage"); return
	if not _shots_dir.is_empty() and DirAccess.make_dir_recursive_absolute(_shots_dir) != OK:
		_fail("Cannot create body fidelity output directory"); return
	get_tree().create_timer(60.0, true, false, true).timeout.connect(func(): _fail("Body fidelity timeout"))
	_setup_canvas()
	_run.call_deferred()

## 返回命令行选项[param prefix]的值；不存在时返回空字符串。
func _argument(prefix: String) -> String:
	for argument: String in OS.get_cmdline_user_args(): # 本次独立验收参数。
		if argument.begins_with(prefix): return argument.substr(prefix.length())
	return ""

## 固定960×720观察画布和深灰背景；身体脚点保持同一条基准线。
func _setup_canvas() -> void:
	var window: Window = get_window() # 仅本次验收窗口，不修改项目设置。
	window.size = Vector2i(960, 720); window.content_scale_size = Vector2i(960, 720)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var background := ColorRect.new() # 中性背景不提供环境光或纹理。
	background.size = Vector2(960, 720); background.color = Color(.075, .09, .115)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE; background.z_index = -20; add_child(background)
	var ground := Line2D.new() # 固定鞋底高度的视觉参考。
	ground.points = PackedVector2Array([Vector2(160, 620), Vector2(800, 620)])
	ground.default_color = Color(.21, .23, .27); ground.width = 1.0; ground.z_index = -10; add_child(ground)
	_label = Label.new(); _label.position = Vector2(28, 24); _label.add_theme_font_size_override("font_size", 19)
	add_child(_label); _label.text = "Joe body fidelity / preparing"

## 先预取待机，再由同一身体提供当前动作依赖；未就绪时不推进动作秒数。
func _run() -> void:
	var idle: Dictionary = await _prepare(PackedStringArray([Body.ROOT + "idle.png"])) # 保留至身体_ready接续引用。
	if _closing or idle.is_empty(): return
	_body = Body.new(); _body.body_height = 500.0; _body.position = Vector2(480, 620); add_child(_body)
	_body.set_lighting([])
	var ready: Dictionary = await _prepare(_body.resource_paths(_focus)) # 只读取本次批次已交付资源。
	if _closing or ready.is_empty(): return
	if not _body.select(_focus, ready): _fail("Prepared body art rejected"); return
	_body.sample(0.0, 0.0); _hide_energy()
	if _batch != null: _batch.abandon(); _batch = null
	RenderingServer.frame_post_draw.connect(_after_draw)
	set_process(true)
	print("JOE_BODY_FIDELITY_BEGIN action=", _focus, " body_height=500 natural_process=true")

## 将[param paths]交给唯一批次；每自然帧最多轮询一次，失败只打印一次错误。
func _prepare(paths: PackedStringArray) -> Dictionary:
	if _batch != null: _batch.abandon()
	_batch = Batch.new()
	if _batch.start(paths) != OK: _fail("Body art preparation failed to start"); return {}
	while not _closing:
		var status: int = _batch.poll() # 原生线程或平台分帧后端的真实状态。
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var ready: Dictionary = {} # 仅本次绑定使用的临时强引用表。
			for path: String in paths: ready[path] = _batch.get_resource(path)
			return ready
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS: _fail("Body art preparation failed"); return {}
		await get_tree().process_frame
	return {}

## [param delta]来自自然process，不缩放、跳转或按截图点改写时间。
func _process(delta: float) -> void:
	if not _started: _started = true; return
	_clock += delta
	if _idle_since < 0.0:
		_elapsed += delta
		if _elapsed >= float(Timing.DURATIONS[_focus]):
			_body.select(&"idle"); _idle_since = _clock
	_body.sample(_elapsed if _idle_since < 0.0 else 0.0, _clock); _hide_energy()
	_label.text = "Joe / %s / %.4f s\n500 px / natural process / body only" % [_body.action, _elapsed]
	for write: Dictionary in _writes: # 只join已完成编码，不阻塞正在播放的动作。
		if not bool(write.joined) and WorkerThreadPool.is_task_completed(int(write.task)):
			WorkerThreadPool.wait_for_task_completion(int(write.task)); write.joined = true
	if _idle_since >= 0.0 and _clock - _idle_since >= .6:
		for write: Dictionary in _writes: # 编码未完时继续自然待机，不提前释放Image。
			if not bool(write.joined): return
		_finish()

## 仅关闭遮挡关节的光效；保留原始state、肩肘旋转、躯干承重和衣摆。
func _hide_energy() -> void:
	_body._aura.hide()
	for material: ShaderMaterial in [_body._body, _body._limb]: # 不改原材质类型或采样配准方式。
		material.set_shader_parameter("energy", 0.0)

## 在已完成绘制后观察阈值；图片编码移至后台，图像GPU读回仍如实记录。
func _after_draw() -> void:
	if _closing or _shots_dir.is_empty() or _shot_index >= SHOTS.size() or _elapsed < SHOTS[_shot_index]: return
	var started: int = Time.get_ticks_usec() # 本次实际GPU画面读取耗时。
	var frame: Image = get_viewport().get_texture().get_image() # CPU图像交由工作任务持有，不在后台调用GPU。
	var read_us: int = Time.get_ticks_usec() - started # 只表示读回开销，不声称游戏帧率。
	while _shot_index < SHOTS.size() and _elapsed >= SHOTS[_shot_index]: # 跨过多个点时记录同一实际帧，绝不seek补帧。
		var file: String = "%s_%02d_%.2f.png" % [_focus, _shot_index, SHOTS[_shot_index]] # 原时刻与顺序都可辨认。
		var result: Dictionary = {"error": OK} # 工作线程独占写入，主线程只在join后读取。
		var write: Dictionary = {"result": result, "joined": false, "task": -1} # 调度字段与线程结果分离，避免并发修改同一字典。
		write.task = WorkerThreadPool.add_task(_write_png.bind(frame, _shots_dir.path_join(file), result), false, "Joe body PNG")
		_writes.append(write)
		_shots.append({"file": file, "requested": SHOTS[_shot_index], "actual": _elapsed, "frame": Engine.get_frames_drawn(), "readback_us": read_us})
		_shot_index += 1

## 工作线程只编码[param frame]到[param path]，完成前不从主线程读取[param result]。
static func _write_png(frame: Image, path: String, result: Dictionary) -> void:
	result.error = frame.save_png(path)

## 等待完整原动作和自然待机后保存实际时点报告，只输出一条完成标记。
func _finish() -> void:
	if not _shots_dir.is_empty() and _shot_index != SHOTS.size(): _fail("Body fidelity missed capture thresholds"); return
	for write: Dictionary in _writes: # 所有任务已join，错误不会被完成标记掩盖。
		if int(write.result.error) != OK: _fail("Body fidelity PNG write failed"); return
	if not _shots_dir.is_empty():
		var output: FileAccess = FileAccess.open(_shots_dir.path_join("body_fidelity.json"), FileAccess.WRITE) # 不含引擎资源引用的验收报告。
		if output == null: _fail("Cannot write body fidelity report"); return
		output.store_string(JSON.stringify({"action": _focus, "body_height": 500, "duration": Timing.DURATIONS[_focus], "finished_at": _elapsed, "natural_process": true, "energy_disabled": true, "shots": _shots}, "  "))
	_closing = true; set_process(false)
	print("JOE_BODY_FIDELITY_COMPLETE action=", _focus, " shots=", _shots.size())
	get_tree().quit(0)

## [param message]为单次失败原因，不循环刷日志或继续产出伪成功报告。
func _fail(message: String) -> void:
	if _closing: return
	_closing = true; set_process(false); push_error(message); get_tree().quit(1)

## 退出撤销批次与绘制观察；此时才允许等待未完的有界磁盘编码任务。
func _exit_tree() -> void:
	if RenderingServer.frame_post_draw.is_connected(_after_draw): RenderingServer.frame_post_draw.disconnect(_after_draw)
	if _batch != null: _batch.abandon(); _batch = null
	for write: Dictionary in _writes: # 退出时完整join，不能遗失工作任务或其CPU图像。
		if not bool(write.joined): WorkerThreadPool.wait_for_task_completion(int(write.task))
	_writes.clear()
