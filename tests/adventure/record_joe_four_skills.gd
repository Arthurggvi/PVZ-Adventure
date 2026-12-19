## 乔四技能的正式熔炉录制入口；只调用公开动作接口，不改动作时钟或战斗数值。
extends Node

## 本场独立用户、正式选卡、演员和退出流程。
const Stage = preload("res://tests/adventure/joe_acceptance_stage.gd")
## 真实资源与可选墙钟性能采样器。
const Metrics = preload("res://tests/adventure/joe_acceptance_metrics.gd")
## 四个正式请求的顺序。
const ACTIONS: Array[StringName] = [&"stellar", &"summon", &"boundary", &"voltage"]
## 动作原生总长，包括起手、持续和复位，单位秒。
const DURATION: Dictionary = {&"stellar": 27.0, &"summon": 5.6, &"boundary": 20.1, &"voltage": 5.65}
## 每招唯一事件与预期原生秒数。
const CUES: Dictionary = {&"stellar": {&"stellar_birth": 2.0, &"stellar_burst": 22.0}, &"summon": {&"summon_release": 0.9, &"summon_land_1": 2.02, &"summon_land_2": 2.18, &"summon_land_3": 2.36, &"summon_land_4": 2.54}, &"boundary": {&"boundary_raise": 1.5, &"boundary_break": 16.5, &"boundary_clear": 17.46}, &"voltage": {&"voltage_release": 0.96, &"voltage_hit_1": 1.295, &"voltage_hit_2": 1.625, &"voltage_hit_3": 1.915, &"voltage_hit_4": 2.185, &"voltage_hit_5": 2.445}}
## 少量代表帧覆盖关键接缝、白芯冲击与复位；绝不作为游戏序列贴图。
const SHOTS: Dictionary = {&"stellar": [0.8, 2.0, 8.0, 22.0, 26.8], &"summon": [0.9, 1.65, 2.02, 2.54, 5.4], &"boundary": [1.5, 8.0, 16.5, 17.5, 19.9], &"voltage": [0.7, 0.96, 1.295, 1.625, 2.445, 4.3, 5.45]}
## 本次真实战斗控制器。
var _battle: MainGameManager
## 注册表实例化的乔；只由本录制入口拥有。
var _joe: Node2D
## 公开动作状态和信号所在的原生表现控制器。
var _presentation: Node2D
## 不持有游戏纹理的采样器实例。
var _metrics: Metrics = Metrics.new()
## 录制入口的观察时钟，不写回控制器。
var _clock: float = 0.0
## 当前动作开始时的观察秒数。
var _started_at: float = 0.0
## 累计收到的真实开始信号数量。
var _started: int = 0
## 累计收到的真实结束信号数量。
var _finished: int = 0
## 当前动作的唯一事件记录。
var _cues_seen: Dictionary = {}
## 当前接受验收的动作名。
var _current: StringName = &"idle"
## 空路径表示禁用所有屏幕读回。
var _shots_dir: String = ""
## 当前动作下一张代表帧序号。
var _shot_index: int = 0
## 当前完整录制轮次，用于避免重放覆盖截图。
var _take: int = 0
## 仅明确指定并排除录片/截图后采集墙钟帧率。
var _realtime: bool = false

## 本次请求的墙钟起点，实际开始信号到达后才结束准备窗口。
var _prepare_begin: int = 0

## 独立超时阻止卡死；外层启动器仍须限制单次日志为8 MiB。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(240.0, true, false, true).timeout.connect(func():
		push_error("Joe four-skill acceptance timeout")
		get_tree().quit(1))
	_run.call_deferred()

## 返回命令行选项 [param prefix] 的值，缺省返回空字符串。
func _argument(prefix: String) -> String:
	for argument: String in OS.get_cmdline_user_args(): # 当前单次录制传入的用户选项。
		if argument.begins_with(prefix):
			return argument.substr(prefix.length())
	return ""

## 经正式选卡入场，完成整招与删除回收；不将MovieMaker帧率当作性能。
func _run() -> void:
	assert(DisplayServer.get_name() != "headless", "Actual graphical renderer required")
	_realtime = "--realtime" in OS.get_cmdline_user_args()
	for argument: String in OS.get_cmdline_args(): # 实时模式同时排除录片与固定模拟步长，不混报受控录片帧率。
		assert(not _realtime or (not argument.begins_with("--write-movie") and not argument.begins_with("--fixed-fps")), "Realtime excludes MovieMaker and fixed simulation fps")
	_shots_dir = _argument("--shots=")
	assert(not _realtime or _shots_dir.is_empty(), "Realtime excludes screenshot readbacks")
	if not _shots_dir.is_empty():
		assert(DirAccess.make_dir_recursive_absolute(_shots_dir) == OK)
	_battle = await Stage.open(self, "--low" in OS.get_cmdline_user_args(), "--nightmare" in OS.get_cmdline_user_args())
	if not _argument("--frame-cap=").is_empty(): Engine.max_fps = int(_argument("--frame-cap=")) # 只作用于显式诊断运行，不写玩家配置。
	if not _argument("--vsync=").is_empty(): DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _argument("--vsync=") == "on" else DisplayServer.VSYNC_DISABLED) # 对照实际呈现节奏。
	_metrics.begin(get_tree(), Stage.actor_counts(_battle), _realtime, "--profile-viewports" in OS.get_cmdline_user_args(), "--capture" in OS.get_cmdline_user_args())
	await _wait(1.5)
	_metrics.end_baseline()
	_joe = Stage.spawn_joe(_battle)
	_metrics.watch_node(_joe, &"joe")
	for frame: int in range(4): # 让角色与现有熔炉共享光场完成绑定。
		await get_tree().process_frame
	_presentation = _joe.get_node("Body/JoePresentation") as Node2D
	assert(_presentation != null and is_equal_approx(float(_presentation.get("body_height")), 270.0))
	_presentation.connect("action_started", _on_started)
	_presentation.connect("action_cue", _on_cue)
	_presentation.connect("action_finished", _on_finished)
	_metrics.report["events"] = []
	print("JOE_CAPTURE_BEGIN frame=", Engine.get_frames_drawn(), " feet=", _joe.global_position, " body_height=", _presentation.get("body_height"))
	if "--compare-size" in OS.get_cmdline_user_args():
		await _comparison()
	else:
		await _wait(2.0)
		var focus: StringName = StringName(_argument("--focus=")) # 空值录四招，非空只完整录指定技能。
		var repeat_text: String = _argument("--repeat=") # 可选一至三轮，检查重放资源是否累积。
		var repeats: int = 1 if repeat_text.is_empty() else int(repeat_text) # 没有指定时只录一轮。
		assert((focus.is_empty() or focus in ACTIONS) and repeats >= 1 and repeats <= 3)
		for take: int in range(repeats): # 每轮都由公开待机入口重新请求。
			_take = take
			for action: StringName in ACTIONS: # 保留正式控制器的完整起手、持续与收势。
				if focus.is_empty() or action == focus:
					await _play(action)
	print("JOE_CAPTURE_END frame=", Engine.get_frames_drawn(), " clock=", _clock)
	_metrics.begin_cleanup()
	_joe.queue_free()
	_joe = null
	_presentation = null
	for frame: int in range(24): # 等待角色退出、租约撤回和图形服务器延迟释放。
		await get_tree().process_frame
	_metrics.begin_release()
	await _wait(1.0)
	_metrics.finish(get_tree(), Stage.actor_counts(_battle))
	_metrics.save_report(_argument("--report="))
	await Stage.close(self, _battle)
	_battle = null
	print("JOE_FOUR_SKILLS_CAPTURE_COMPLETE")
	get_tree().quit(0)

## 通过 [param action] 启动原生动作，只观察信号和只读时钟，不直接驱动特效。
func _play(action: StringName) -> void:
	assert(StringName(_presentation.get("action")) == &"idle")
	_current = action
	_shot_index = 0
	_cues_seen.clear()
	var expected_started: int = _started + 1 # 每次请求只能产生一个开始事件。
	var expected_finished: int = _finished + 1 # 每次完整动作只能完成一次。
	_metrics.begin_preparation(action)
	_prepare_begin = Time.get_ticks_usec()
	assert(bool(_joe.call("play_action", action)))
	var request_ms: float = float(Time.get_ticks_usec() - _prepare_begin) / 1000.0 # 请求本身的主线程占用，与异步等待分别记录。
	print("JOE_ACTION_REQUEST ", action, " milliseconds=", request_ms)
	assert(not bool(_joe.call("play_action", action)), "Busy action accepted reentry")
	while _started < expected_started:
		await _step()
		assert(Time.get_ticks_usec() - _prepare_begin < 45000000, "Action preparation timed out")
	_metrics.report["preparations"][-1]["request_call_ms"] = request_ms
	while StringName(_presentation.get("action")) != &"idle":
		await _step()
		assert(_clock - _started_at < float(DURATION[action]) + 0.2, "Action failed to settle")
		var elapsed: float = float(_presentation.get("elapsed")) # 只读原生控制器的真实秒数。
		var moments: Array = SHOTS[action] # 当前动作少量固定代表时刻。
		if not _shots_dir.is_empty() and _shot_index < moments.size() and elapsed >= float(moments[_shot_index]):
			_save_shot("%02d_%s_%02d.png" % [_take, action, _shot_index])
			_shot_index += 1
	assert(_started == expected_started and _finished == expected_finished)
	assert(absf(_clock - _started_at - float(DURATION[action])) < 0.1, "Native duration drift")
	assert(_cues_seen.size() == (CUES[action] as Dictionary).size(), "Missing cue")
	_metrics.report_action(action, get_tree())
	print("JOE_ACTION_END ", action, " frame=", Engine.get_frames_drawn(), " total=", _clock)
	_current = &"idle"
	await _wait(1.4)

## 等待一个真实引擎帧并采样，不缩放时间。
func _step() -> void:
	await get_tree().process_frame
	_clock += get_process_delta_time()
	_metrics.sample()
	if not _shots_dir.is_empty():
		await RenderingServer.frame_post_draw

## 保留 [param seconds] 秒自然间歇，不修改任何角色动作时钟。
func _wait(seconds: float) -> void:
	var until: float = _clock + seconds # 本次间歇的观察结束时刻。
	while _clock < until:
		await _step()

## [param action] 必须来自本次公开请求，不能漏发或擅自切换技能。
func _on_started(action: StringName) -> void:
	assert(action == _current)
	_started += 1
	_started_at = _clock
	_metrics.record_preparation(action, float(Time.get_ticks_usec() - _prepare_begin) / 1000.0, _presentation.call("get_preparation_metrics") if _presentation.has_method("get_preparation_metrics") else {})
	_metrics.start_action(action, _realtime)
	print("JOE_ACTION_START ", action, " frame=", Engine.get_frames_drawn(), " total=", _clock)

## [param cue] 必须在本招规定时刻只发一次；记录真实发出帧。
func _on_cue(cue: StringName) -> void:
	var expected: Dictionary = CUES[_current] # 本招允许发出的精确事件集合。
	assert(expected.has(cue) and not _cues_seen.has(cue), "Unexpected or repeated cue")
	var elapsed: float = float(_presentation.get("elapsed")) # 信号发出时的原生时间。
	assert(absf(elapsed - float(expected[cue])) < 0.075, "Cue timing drift")
	_cues_seen[cue] = elapsed
	_metrics.report["events"].append({"cue": cue, "elapsed": elapsed, "expected": expected[cue], "frame": Engine.get_frames_drawn(), "take": _take})
	print("JOE_CUE ", cue, " elapsed=", elapsed, " frame=", Engine.get_frames_drawn())

## [param action] 完成后必须已进入原生待机，不在回调中强制复位。
func _on_finished(action: StringName) -> void:
	assert(action == _current and StringName(_presentation.get("action")) == &"idle")
	_finished += 1

## 将本帧真实渲染写到 [param filename]；只在显式截图模式执行。
func _save_shot(filename: String) -> void:
	var frame: Image = get_viewport().get_texture().get_image() # 只读回一张代表帧，不留下纹理引用。
	assert(frame.save_png(_shots_dir.path_join(filename)) == OK)

## 依次显示同脚点乔/约翰，全部观察仍走本入口自然时钟。
func _comparison() -> void:
	await Stage.compare_size(self, _battle, _joe, _presentation, _metrics)
