## 约翰四技能正式场景验收；通过公开动作请求录制实际引擎画面，禁止替换为离线预览。
extends Node

## 共用正式入场流程，所有修改只存在于本次隔离验收档。
const Stage := preload("res://tests/adventure/john_acceptance_stage.gd")
## 仅记录本次请求相关的显存、视口与绘制开销。
const Metrics := preload("res://tests/adventure/john_acceptance_metrics.gd")
## 四个已授权技能的正式调用顺序。
const ACTIONS: Array[StringName] = [&"stomp", &"stellar", &"earthbreaker", &"barrage"]
## 每段动作的完整时长，包含起手与复位，单位秒。
const DURATION := {&"stomp": 14.4, &"stellar": 21.7, &"earthbreaker": 15.5, &"barrage": 18.5}
## 关键帧与音效必须以动作时钟触发，不允许靠全局倍速缩短蓄力。
const CUES := {&"stomp_impact": 9.7, &"stellar_release": 15.9, &"earthbreaker_impact": 8.4, &"earthbreaker_eruption": 9.42, &"barrage_fire": 9.9, &"barrage_stop": 15.5}
## 可选少量原生截图，覆盖起手接缝、最强冲击与复位；不是序列帧资源。
const SHOTS := {&"stomp": [0.3, 8.7, 9.72, 14.3], &"stellar": [0.8, 1.49, 15.92, 21.6], &"earthbreaker": [0.5, 7.9, 8.35, 8.43, 8.6, 9.44, 10.1, 13.8, 15.4], &"barrage": [0.35, 0.75, 0.85, 1.0, 1.4, 9.93, 10.145, 10.4, 12.7, 15.6, 16.5, 17.0, 17.25, 17.5, 18.4]}
## 当前真实熔炉场景，只在本场验收存活。
var _battle: MainGameManager
## 从正式角色注册表实例化的唯一约翰。
var _john: Node2D
## 约翰正式动作控制器；验收不直接驱动任何网格或材质。
var _presentation: Node2D
## 熔炉导演负责共享光场，删除角色后必须清除所有权。
var _director: Node
## 显存采样器不持有任何游戏纹理。
var _metrics := Metrics.new()
## 从验收起点开始的动作时间，用于日志和裁片。
var _clock := 0.0
## 当前动作的起点，用于验证完整时长。
var _started_at := 0.0
## 原生结束信号计数，证明动作经过自己的复位路径。
var _finished := 0
## 当前动作已交付的事件，禁止关键帧重复触发。
var _cues_seen: Dictionary = {}
## 可选截图输出目录，空字符串表示不读回画面。
var _shots_dir := ""
## 当前动作下一张代表帧的序号。
var _shot_index := 0
## 仅明确指定实时模式时记录墙钟帧率；MovieMaker 录片不报告性能帧率。
var _realtime := false
## 实时模式的墙钟起点，单位微秒。
var _wall_start := 0
## 实时模式起点已经提交的引擎绘制帧数。
var _draw_start := 0

## 每次录制有明确超时；正式运行目录还应由外层启动器限制日志大小。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(120.0, true, false, true).timeout.connect(func():
		push_error("John four-skill acceptance timeout")
		get_tree().quit(1))
	_run.call_deferred()

## 返回命令行中 [param prefix] 后的值；缺省为空字符串。
func _argument(prefix: String) -> String:
	for argument: String in OS.get_cmdline_user_args(): # 本次录制指定的选项。
		if argument.begins_with(prefix):
			return argument.substr(prefix.length())
	return ""

## 只使用既有控制器，不模拟技能结果或改变战斗总时钟。
func _run() -> void:
	assert(DisplayServer.get_name() != "headless", "Acceptance requires the actual graphical renderer")
	_realtime = "--realtime" in OS.get_cmdline_user_args()
	if _realtime:
		for argument: String in OS.get_cmdline_args(): # 两种命令行参数写法均不能混作实时测量。
			assert(not argument.begins_with("--write-movie"), "Realtime metrics require a non-MovieMaker run")
	_shots_dir = _argument("--shots=")
	assert(not _realtime or _shots_dir.is_empty(), "Realtime metrics exclude screenshot readbacks")
	if not _shots_dir.is_empty():
		assert(DirAccess.make_dir_recursive_absolute(_shots_dir) == OK)
	_battle = await Stage.open(self, "--low" in OS.get_cmdline_user_args(), "--nightmare" in OS.get_cmdline_user_args())
	_metrics.begin(get_tree())
	_john = Stage.spawn_john(_battle)
	for frame: int in range(4): # 等待既有光照桥完成绑定。
		await get_tree().process_frame
	_presentation = _john.get("presentation") as Node2D
	_director = _battle.get_node("FurnaceDirector")
	assert(_presentation != null and _director.get("_john_visual_owner") == _presentation.get_instance_id())
	assert(is_equal_approx(float(_presentation.get("body_height")), 310.0))
	_presentation.connect("action_cue", _on_cue)
	_presentation.connect("action_finished", _on_finished)
	print("JOHN_CAPTURE_BEGIN frame=", Engine.get_frames_drawn(), " feet=", _john.global_position, " body_height=", _presentation.get("body_height"))
	if "--compare-size" in OS.get_cmdline_user_args():
		await _comparison()
	else:
		await _wait(2.0)
		var focus := StringName(_argument("--focus=")) # 空值录四个技能；指定值只录完整一招。
		assert(focus.is_empty() or focus in ACTIONS, "Unknown focus action")
		for action: StringName in ACTIONS: # 原有两招与新增两招分别完整演出。
			if focus.is_empty() or action == focus:
				await _play(action)
	print("JOHN_CAPTURE_END frame=", Engine.get_frames_drawn(), " clock=", _clock)
	_john.queue_free()
	_john = null
	_presentation = null
	for frame: int in range(16): # 等待引用退出和图形服务器延迟释放。
		await get_tree().process_frame
	assert(_director.get("_john_visual_owner") == 0)
	_metrics.finish(get_tree())
	await Stage.close(self, _battle)
	_battle = null
	_director = null
	print("JOHN_FOUR_SKILLS_ACCEPTANCE_OK")
	get_tree().quit(0)

## [param action] 从待机启动单次技能，等待原生结束信号并检查时长。
func _play(action: StringName) -> void:
	assert(StringName(_presentation.get("action")) == &"idle")
	_started_at = _clock
	_shot_index = 0
	_cues_seen.clear()
	var expected_finished := _finished + 1 # 每次动作只应完成一次。
	_metrics.start_action(action)
	var preparation_start := Time.get_ticks_usec() # 首次按需加载耗时，单独记录，避免误算为持续帧率。
	assert(bool(_john.call("play_action", action)))
	print("JOHN_ACTION_PREPARE ", action, " milliseconds=", float(Time.get_ticks_usec()-preparation_start)/1000.0)
	assert(not bool(_john.call("play_action", action)), "Busy action must reject reentry")
	_wall_start = Time.get_ticks_usec()
	_draw_start = Engine.get_frames_drawn()
	print("JOHN_ACTION_START ", action, " frame=", _draw_start, " total=", _clock)
	while StringName(_presentation.get("action")) != &"idle":
		await _step()
		assert(_clock - _started_at < float(DURATION[action]) + 0.2, "Action failed to settle")
		var elapsed := float(_presentation.get("elapsed")) # 控制器的真实动作时钟。
		var moments: Array = SHOTS[action] # 本招少量代表帧。
		if not _shots_dir.is_empty() and _shot_index < moments.size() and elapsed >= float(moments[_shot_index]):
			_save_shot.call_deferred("%s_%02d.png" % [action, _shot_index])
			_shot_index += 1
	assert(_finished == expected_finished)
	assert(absf(_clock - _started_at - float(DURATION[action])) < 0.075)
	assert(_cues_seen.size() == (2 if action in [&"earthbreaker", &"barrage"] else 1))
	_metrics.report_action(action, get_tree())
	if _realtime:
		var wall_seconds := float(Time.get_ticks_usec() - _wall_start) / 1000000.0 # 真实时间，不受录片固定步长影响。
		print("JOHN_REALTIME ", action, " mean_draw_fps=", float(Engine.get_frames_drawn() - _draw_start) / maxf(0.001, wall_seconds), " wall_seconds=", wall_seconds)
	print("JOHN_ACTION_END ", action, " frame=", Engine.get_frames_drawn(), " total=", _clock)
	await _wait(1.4)

## 一个实际引擎帧；显存峰值采样覆盖事件帧而非只查秒级日志。
func _step() -> void:
	await get_tree().process_frame
	_clock += get_process_delta_time()
	_metrics.sample()

## [param seconds] 保留自然待机间隙，不修改 Engine.time_scale。
func _wait(seconds: float) -> void:
	var until := _clock + seconds # 当前间隙的结束时间。
	while _clock < until:
		await _step()

## [param cue] 必须在规定动作时间只触发一次，允许三帧内的采样边界误差。
func _on_cue(cue: StringName) -> void:
	assert(CUES.has(cue) and not _cues_seen.has(cue), "Unexpected or repeated cue")
	var elapsed := float(_presentation.get("elapsed")) # 事件发出的原生动作时间。
	assert(absf(elapsed - float(CUES[cue])) < 0.065, "Cue timing drift")
	_cues_seen[cue] = elapsed
	print("JOHN_CUE ", cue, " elapsed=", elapsed, " frame=", Engine.get_frames_drawn())

## [param action] 标识已回到原生待机的动作；不在此强制切换姿势。
func _on_finished(action: StringName) -> void:
	assert(action in ACTIONS and StringName(_presentation.get("action")) == &"idle")
	_finished += 1

## [param filename] 只用于可选验收截图；等待本帧真实绘制完成再读回。
func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var frame := get_viewport().get_texture().get_image() # 单次读回的实际战斗画面。
	assert(frame.save_png(_shots_dir.path_join(filename)) == OK)

## 同一地面下展示正式妇人一阶段与310像素约翰，结束后独立释放比较角色。
func _comparison() -> void:
	var reference := Stage.comparison(_battle, _john.global_position) # 原生比例的尺寸参照。
	await _wait(1.0)
	if not _shots_dir.is_empty():
		await _save_shot("john_size_comparison.png")
	print("JOHN_SIZE_COMPARISON john=310 reference_cailleach=275.2 ratio=1.12645")
	await _wait(3.0)
	reference.queue_free()
