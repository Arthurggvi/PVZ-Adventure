## 原生熔炉实机验收：真实300000血量Boss、活动植物/僵尸、援军和技能结算共用生产实现。
extends Node

## 走正式场景切换和选卡流程；本入口仅设置隔离战斗初始阵容。
const Stage = preload("res://tests/adventure/joe_acceptance_stage.gd")
## 性能必须独立于截图与录像运行。
const Metrics = preload("res://tests/adventure/joe_acceptance_metrics.gd")
## 有界事件与画面观察，不控制产品动作。
const Observer = preload("res://tests/adventure/furnace_combat_observer.gd")
## 原技能完整动作长度和cue，不能为了验收缩短持续时间。
const Timing = preload("res://scripts/character/zombie_boss/joe/joe_action_timing.gd")
## 真实窗口捕获的Master原声和有界握手，不改游戏时钟。
const CaptureAudio = preload("res://tests/adventure/furnace_capture_audio.gd")
## 只在显式录制参数下创建；性能运行没有录音或编码器。
var _capture: CaptureAudio
## 本场真实MainGameManager。
var _battle: MainGameManager
## 通过原生工厂登记、带正式战斗与调度的乔。
var _boss: ZB000Base
## 唯一原生演出控制器。
var _presentation: Node2D
## 本次资源/墙钟记录。
var _metrics: Metrics = Metrics.new()
## 当前真实战斗观察者。
var _observer: Observer = Observer.new()
## 明确指定的单个完整技能，四段各自独立开场。
var _focus: StringName
## 请求与真正开始分开计时。
var _request_us: int = 0
## 本招是否已经就绪开始。
var _started: bool = false
## 本招是否完整恢复待机。
var _finished: bool = false
## 是否允许无捕获墙钟性能采样。
var _realtime: bool = false
## 只读自然游戏时钟，用于冷却核验。
var _clock: float = 0.0
## 真正开始的自然游戏时刻。
var _action_begin: float = 0.0

## 验收有独立超时；外层还限制日志和原生进程总时长。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(150.0, true, false, true).timeout.connect(func(): push_error("Furnace combat acceptance timeout"); get_tree().quit(1))
	_run.call_deferred()

## 返回[param prefix]参数文本，没有该参数返回空字符串。
func _argument(prefix: String) -> String:
	for argument: String in OS.get_cmdline_user_args(): # 当前隔离验收参数。
		if argument.begins_with(prefix): return argument.substr(prefix.length())
	return ""

## 保留真实攻击、移动和掉落，经过生产工厂登场；手动请求只用来逐招验收。
func _run() -> void:
	assert(DisplayServer.get_name() != "headless", "Graphics required for actual-game acceptance")
	for argument: String in OS.get_cmdline_args(): # 禁止固定步长或MovieMaker冒充实机帧率。
		assert(not argument.begins_with("--write-movie") and not argument.begins_with("--fixed-fps"))
	_focus = StringName(_argument("--focus=")); assert(Timing.DURATIONS.has(_focus))
	_realtime = "--realtime" in OS.get_cmdline_user_args()
	var directory: String = _argument("--shots=") # 性能和代表帧必须分开运行。
	assert(not _realtime or directory.is_empty())
	_battle = await Stage.open(self, false, false, true)
	var flags: Dictionary = _frame_options() # 请求与引擎实际采用值同时保存。
	var capture_directory: String = _argument("--capture-sync=") # 每次新目录防止混入旧录片。
	assert(capture_directory.is_empty() or (not _realtime and directory.is_empty()))
	_metrics.begin(get_tree(), Stage.actor_counts(_battle), _realtime, bool(flags.profile_viewports), not capture_directory.is_empty())
	_metrics.report.runtime_flags = flags
	await _wait(.8); _metrics.end_baseline()
	if not capture_directory.is_empty():
		_capture = CaptureAudio.new(); add_child(_capture)
		if not await _capture.begin(capture_directory, String(_focus), 30.0, 120.0): get_tree().quit(1); return
	var feet: Vector2 = _battle.board.cell_at(Vector2i(3, 9)).get_spawn_global_position() # 仍按真实棋盘的最末行位置，便于和既有原片比较。
	_boss = _battle.zombie_manager.try_create_boss_from_card(CharacterRegistry.ZombieBossType.ZB009Joe, _battle.zombie_manager.zombie_boss_root.to_local(feet))
	assert(is_instance_valid(_boss) and _boss.hp_component.max_hp == 300000 and _boss.hp_component.curr_hp == 300000)
	assert(_battle.zombie_manager.get_living_bosses().has(_boss) and _boss.character_init_type == Character000Base.E_CharacterInitType.IsNorm)
	assert(_boss.get_node_or_null(^"FurnaceBossRuntime") != null and _boss.get_node_or_null(^"JoeCombat") != null)
	_presentation = _boss.get_node(^"Body/JoePresentation") as Node2D
	assert(is_equal_approx(float(_presentation.get("body_height")), 270.0))
	_metrics.watch_node(_boss, &"joe")
	_battle.card_manager.card_slot_battle.sun_value = 1400 # 隔离验收的实际初始余额，仍由生产Sun/HUD接口收支。
	if _focus == &"stellar": _place_suns()
	_observer.configure(_boss, _battle, _presentation, directory)
	_presentation.connect(&"action_started", _on_started)
	_presentation.connect(&"action_cue", _on_cue)
	_presentation.connect(&"action_finished", _on_finished)
	_presentation.connect(&"action_failed", func(action: StringName): push_error("Native combat action failed: " + String(action)); get_tree().quit(1))
	print("FURNACE_COMBAT_READY action=", _focus, " frame=", Engine.get_frames_drawn(), " tick_us=", Time.get_ticks_usec())
	await _wait(1.0)
	_metrics.begin_preparation(_focus); _request_us = Time.get_ticks_usec()
	assert(bool(_boss.call("play_action", _focus)))
	var request_ms: float = float(Time.get_ticks_usec() - _request_us) / 1000.0 # 只量请求返回，不混入后台等待。
	assert(not bool(_boss.call("play_action", _focus)), "Busy action accepted duplicate")
	while not _finished:
		await _step()
		if _started and not directory.is_empty():
			await RenderingServer.frame_post_draw
			_observer.after_draw(_focus)
		assert(_clock < 90.0 and _battle.zombie_manager.is_game_running())
	_metrics.report["preparations"][-1]["request_call_ms"] = request_ms
	_metrics.report_action(_focus, get_tree())
	await _wait(1.2)
	_observer.finish()
	var runtime: Node = _boss.get_node(^"FurnaceBossRuntime") # 完整结束后标准冷却，不随特效准备或收势提前递减。
	assert(not bool(runtime.get("busy")) and int(runtime.get("completed_actions")) == 1 and float(runtime.get("cooldown_remaining")) > 2.6)
	var errors: PackedStringArray = _observer.validate(_focus) # 验收失败也先保存完整原始证据。
	_metrics.report["combat"] = _observer.report.duplicate(true)
	_metrics.report.acceptance = "mechanics_passed_pending_cleanup" if errors.is_empty() else "failed"
	_metrics.save_report(_argument("--report="))
	if not errors.is_empty():
		push_error("FURNACE_COMBAT_FAILED " + JSON.stringify(errors))
		get_tree().quit(1); return
	print("FURNACE_COMBAT_COMPLETE action=", _focus, " frame=", Engine.get_frames_drawn(), " tick_us=", Time.get_ticks_usec())
	if is_instance_valid(_capture) and not await _capture.finish(20.0): get_tree().quit(1); return
	_observer.release()
	_metrics.begin_cleanup(); _boss.queue_free(); _boss = null; _presentation = null
	for frame: int in 24: await _step() # 延迟释放与稳定资源窗口分开统计。
	_metrics.begin_release(); await _wait(.8)
	var audio_left: Node = _battle.zombie_manager.get_node_or_null(^"FurnaceBossAudio") # 最后一名Boss删除后不能遗留混音租约。
	_metrics.report.audio_cleanup = {"mixer_released": audio_left == null}
	assert(audio_left == null, "Boss audio lease survived last owner release")
	_metrics.finish(get_tree(), Stage.actor_counts(_battle)); _metrics.report.acceptance = "passed"
	_metrics.save_report(_argument("--report="))
	await Stage.close(self, _battle); _battle = null
	print("FURNACE_COMBAT_ACCEPTANCE_COMPLETE")
	get_tree().quit(0)

## 诊断只改本进程帧上限和呈现策略；返回请求与实际值，不写玩家配置。
func _frame_options() -> Dictionary:
	var cap: String = _argument("--frame-cap=") # 0为无上限，空值沿用本入口60。
	var vsync: String = _argument("--vsync=") # 只接受明确on/off，默认off。
	var uncapped: bool = "--uncapped" in OS.get_cmdline_user_args() # 无cap快捷参数不能与非零显式cap冲突。
	var profile: bool = "--profile-viewports" in OS.get_cmdline_user_args() # 开关真正传到原生计时器。
	assert(cap.is_empty() or (cap.is_valid_int() and int(cap) >= 0), "Invalid --frame-cap")
	assert(vsync.is_empty() or vsync in ["on", "off"], "Invalid --vsync")
	assert(not uncapped or cap.is_empty() or int(cap) == 0, "Conflicting frame caps")
	assert(_realtime or (not profile and not ("--profile-furnace" in OS.get_cmdline_user_args())), "Profiling requires --realtime")
	Engine.max_fps = 0 if uncapped else (60 if cap.is_empty() else int(cap))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync == "on" else DisplayServer.VSYNC_DISABLED)
	return {"requested_cap": cap, "uncapped_requested": uncapped, "requested_vsync": vsync, "frame_cap": Engine.max_fps,
		"vsync_mode": DisplayServer.window_get_vsync_mode(), "time_scale": Engine.time_scale, "profile_viewports": profile,
		"profile_furnace": "--profile-furnace" in OS.get_cmdline_user_args()}

## 初始十二份真实Sun进入正式掉落容器，技能必须抢占同一节点而非绘制替身。
func _place_suns() -> void:
	for row: int in 4: # 四条真实桥的前场三列初始掉落，不改自然阳光后续计时。
		for column: int in [1, 3, 5]:
			var sun: Sun = SceneRegistry.SUN.instantiate() as Sun # 生产场景沿已有惰性门面获取。
			var foot: Vector2 = _battle.board.cell_at(Vector2i(row, column)).get_spawn_global_position() # 植物格旁的真实场景点。
			sun.init_sun(25, foot + Vector2(20.0, -34.0)); _battle.suns.add_child(sun)

## [param action]必须是真正准备就绪的唯一招；准备窗口不算入动作时长。
func _on_started(action: StringName) -> void:
	assert(action == _focus and not _started)
	_started = true; _action_begin = _clock
	_metrics.record_preparation(action, float(Time.get_ticks_usec() - _request_us) / 1000.0, _presentation.call("get_preparation_metrics"))
	_metrics.start_action(action, _realtime)
	print("FURNACE_ACTION_STARTED action=", action, " frame=", Engine.get_frames_drawn(), " tick_us=", Time.get_ticks_usec())
	if is_instance_valid(_capture): _capture.mark(&"action_started", action, 0.0)

## [param cue]仅登记同一原生事件，录音标记不重新触发技能。
func _on_cue(cue: StringName) -> void:
	_observer.cue(cue)
	if is_instance_valid(_capture): _capture.mark(cue, _focus, float(_presentation.get("elapsed")))

## [param action]完成全部原生时长才可结束，不能用手工stop冒充收势。
func _on_finished(action: StringName) -> void:
	assert(action == _focus and _started and not _finished and _presentation.get("action") == &"idle")
	var observed: float = _clock - _action_begin # 自然帧才可交付完成，末帧允许跨越精确终点。
	var expected: float = float(Timing.DURATIONS[action]) # 不允许缩短原动作。
	var last_delta: float = get_process_delta_time() # 只用于解释自然帧取整，不删改持续帧样本。
	_metrics.report.action_duration = {"expected": expected, "observed": observed, "overshoot": observed - expected, "completion_frame_delta": last_delta}
	assert(observed >= expected - .10 and observed <= expected + maxf(.10, last_delta + .002), "Action duration differs beyond final natural frame")
	_finished = true
	if is_instance_valid(_capture): _capture.mark(&"action_finished", action, expected)

## 一个自然帧只采样一次，不改变游戏处理或物理步长。
func _step() -> void:
	await get_tree().process_frame
	_clock += get_process_delta_time(); _metrics.sample()
	if _started and not _finished: _observer.sample(_focus) # 只做阈值比较；到点才读取一次场上实例。

## [param seconds]只供验收间隔，完整产品动作由其自己的控制器自然推进。
func _wait(seconds: float) -> void:
	var until: float = _clock + seconds # 当前观察时钟的有限目标。
	while _clock < until: await _step()
