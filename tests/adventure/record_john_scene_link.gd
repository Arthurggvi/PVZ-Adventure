## 约翰环境联动的真实熔炉验收；完整原生时钟录片，同次演出保存少量代表帧和资源证据。
extends Node
## 复用正式选卡、十二株植物和两名 IsNorm 僵尸的场景入口。
const Stage := preload("res://tests/adventure/joe_acceptance_stage.gd")
## 复用真实资源监视器和瞬时 SubViewport 生命周期检查，不创建采样渲染目标。
const Metrics := preload("res://tests/adventure/joe_acceptance_metrics.gd")
## 默认完整演出的四招；--focus=barrage 仅执行弹幕的完整十八点五秒。
const ACTIONS: Array[StringName] = [&"stomp", &"stellar", &"earthbreaker", &"barrage"]
## 含起手、施法和复位的原生动作时长，单位秒。
const DURATION := {&"stomp": 14.4, &"stellar": 21.7, &"earthbreaker": 15.5, &"barrage": 18.5}
## 原动作信号的秒制时点；只观察，绝不写入角色时钟。
const CUES := {&"stomp_impact": 9.7, &"stellar_release": 15.9, &"earthbreaker_impact": 8.4, &"earthbreaker_eruption": 9.42, &"barrage_fire": 9.9, &"barrage_stop": 15.5}
## 四招默认共十二张自然代表帧，覆盖真实接触、喷发和同表落雷。
const SHOTS := {&"stomp": [9.70, 9.88, 10.20], &"stellar": [15.85, 15.93, 16.20], &"earthbreaker": [8.43, 8.60, 9.44], &"barrage": [9.93, 10.07, 15.13]}
## 单招模式保留十张，从起手到复位均由实际逐帧演出采样。
const FOCUS_SHOTS := {&"stomp": [0.3, 4.0, 8.7, 9.55, 9.70, 9.85, 10.20, 11.0, 12.3, 14.3], &"stellar": [0.8, 1.5, 5.0, 10.0, 15.85, 15.92, 16.15, 16.7, 18.5, 21.6], &"earthbreaker": [0.5, 7.9, 8.35, 8.43, 8.6, 9.44, 10.1, 11.5, 13.8, 15.4], &"barrage": [0.75, 6.0, 9.85, 9.93, 10.07, 11.77, 13.33, 15.13, 15.6, 18.35]}
## 正式切场接纳的唯一战斗，始终保持同一实例和原生演员。
var _battle: MainGameManager
## 从正式注册表创建的约翰角色根。
var _john: Node2D
## 只读动作名、elapsed 和信号的真实表现控制器。
var _presentation: Node2D
## 原场景导演，保留旧约翰光通道。
var _director: Node
## 场景原有的有限多源租约池，仅观察其上传结果。
var _pool: Node
## 原有平台合成材质引用，不复制演员材质。
var _light_material: ShaderMaterial
## 共用采样器只保留弱角色引用和数值证据。
var _metrics := Metrics.new()
## 从场景预热起累计的自然游戏秒数，不用于驱动任何动作。
var _clock := 0.0
## 初始场景身份、真实演员和共享受光裁片的不可变快照。
var _arena_before: Dictionary = {}
## 少量原生 PNG 的输出目录；缺省为隔离 user://。
var _shots_dir := ""
## JSON 证据路径；每次代表帧后同步写出已有观测。
var _report_path := ""
## 空值运行四招；指定动作仍执行其完整原生演出。
var _focus := StringName()
## 原生结束信号计数，不能以超时强行代替完成。
var _finished := 0
## 当前动作实际发出的关键事件和时点。
var _cues: Dictionary = {}
## 当前动作逐绘制帧观测到的共享光槽峰值。
var _light_peak := 0
## 实时模式不截屏、不启用MovieMaker。
var _realtime: bool = false
## 真正action_started时的自然观察秒数，准备等待不混入演出。
var _started_clock: float = -1.0
## 请求开始的真实墙钟微秒。
var _request_tick: int = 0
## 自身不成为正式场景的替代入口；外部启动器仍须限制日志到八 MiB 并设置墙钟超时。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(240.0, true, false, true).timeout.connect(func():
		push_error("John scene-link acceptance timeout")
		get_tree().quit(1))
	_run.call_deferred()
## 返回命令行中 [param prefix] 后的值，未指定时为空。
func _argument(prefix: String) -> String:
	for argument: String in OS.get_cmdline_user_args(): # 本次隔离录制的明确参数。
		if argument.begins_with(prefix): return argument.substr(prefix.length())
	return ""
## 正常入场、完整演出、释放；不使用 seek、倍速、展示演员或录片帧率冒充实时性能。
func _run() -> void:
	assert(DisplayServer.get_name() != "headless" and is_equal_approx(Engine.time_scale, 1.0))
	_focus = StringName(_argument("--focus="))
	_realtime = "--realtime" in OS.get_cmdline_user_args()
	assert(_focus.is_empty() or _focus in ACTIONS, "Unknown focus action")
	_shots_dir = _argument("--shots=")
	_report_path = _argument("--report=")
	if _shots_dir.is_empty(): _shots_dir = ProjectSettings.globalize_path("user://john_scene_link_frames")
	if _report_path.is_empty(): _report_path = ProjectSettings.globalize_path("user://john_scene_link.json")
	assert(DirAccess.make_dir_recursive_absolute(_shots_dir) == OK)
	_metrics.report.merge({"subject": "john_scene_link", "passed": false, "sampling": "natural_native_clock_no_seek", "focus": _focus, "frames": [], "clips": []})
	_battle = await Stage.open(self, "--low" in OS.get_cmdline_user_args(), "--nightmare" in OS.get_cmdline_user_args())
	_director = _battle.get_node("FurnaceDirector")
	_pool = _director.get("_skill_lights") as Node
	assert(_pool != null)
	_light_material = (_pool.get("_materials") as Array)[0]
	_metrics.report["shared_material_ids"] = _light_state().material_ids
	_arena_before = _arena()
	_metrics.report["arena_before"] = _arena_before.duplicate(true)
	_metrics.begin(get_tree(), Stage.actor_counts(_battle), _realtime, "--profile-viewports" in OS.get_cmdline_user_args())
	await _wait(1.0)
	_metrics.end_baseline()
	_john = Stage.comparison(_battle, _battle.board.cell_at(Vector2i(3, 8)).get_spawn_global_position())
	_metrics.watch_node(_john, &"john")
	await _wait(0.15)
	_presentation = _john.get("presentation") as Node2D
	assert(_presentation != null and is_equal_approx(float(_presentation.get("body_height")), 310.0))
	_metrics.watch_node(_presentation, &"john_presentation")
	_metrics.report["john_owner_id"] = _presentation.get_instance_id()
	_presentation.connect("action_started", _on_started)
	_presentation.connect("action_cue", _on_cue)
	_presentation.connect("action_finished", _on_finished)
	for action: StringName in ACTIONS: # 顺序演出，待机间隙亦保留在连续原片中。
		if _focus.is_empty() or action == _focus: await _play(action)
	_john.queue_free(); _john = null; _presentation = null
	await _wait(0.55)
	_metrics.begin_release()
	await _wait(0.5)
	assert(_arena() == _arena_before and _director.get("_john_visual_owner") == 0)
	_metrics.report["released_lights"] = _light_state()
	assert(_metrics.report.released_lights.count == 0 and _metrics.report.released_lights.owners.is_empty())
	_metrics.finish(get_tree(), Stage.actor_counts(_battle))
	_metrics.report.merge({"arena_same": true, "zero_leaked_after_idle": true, "no_new_subviewport": true, "passed": true}, true)
	_metrics.save_report(_report_path)
	await Stage.close(self, _battle)
	print("JOHN_SCENE_LINK_ACCEPTANCE_OK report=", _report_path)
	get_tree().quit(0)
## [param action] 完整播放原生技能；前后各保留零点七五秒，弹幕连续区间约二十秒。
func _play(action: StringName) -> void:
	assert(StringName(_presentation.get("action")) == &"idle")
	var clip: Dictionary = {"action": action, "start_draw_frame": Engine.get_frames_drawn(), "start_seconds": _clock} # 原片连续区间；帧号为引擎实际绘制计数。
	await _wait(0.75)
	var started_at: float = _clock # 完整动作的观察起点，不写回控制器。
	var expected_finished: int = _finished + 1 # 本招必须且只能收到一次结束信号。
	var moments: Array = [] if _realtime else (FOCUS_SHOTS[action] if not _focus.is_empty() else SHOTS[action]) # 单招十张、四招共十二张。
	var shot_index: int = 0 # 下一张代表帧，超出目标时刻后的首个自然帧采集。
	_light_peak = 0; _cues.clear()
	_started_clock = -1.0; _request_tick = Time.get_ticks_usec(); _metrics.begin_preparation(action)
	assert(bool(_john.call("play_action", action)))
	clip.request_call_ms = float(Time.get_ticks_usec() - _request_tick) / 1000.0
	while _started_clock < 0.0:
		await _step(); assert(_clock - started_at < 45.0, "John preparation did not start")
	started_at = _started_clock
	while StringName(_presentation.get("action")) != &"idle":
		await _step()
		assert(_clock - started_at < float(DURATION[action]) + 0.25, "Native action failed to settle")
		var elapsed: float = float(_presentation.get("elapsed")) # 已完成同帧绘制的原生动作时间。
		if shot_index < moments.size() and elapsed >= float(moments[shot_index]):
			_capture(action, shot_index, float(moments[shot_index]), elapsed)
			shot_index += 1
	assert(_finished == expected_finished and shot_index == moments.size() and _light_peak > 0)
	assert(absf(_clock - started_at - float(DURATION[action])) < maxf(0.075, get_process_delta_time() * 2.0))
	assert(_cues.size() == (2 if action in [&"earthbreaker", &"barrage"] else 1))
	clip["native_seconds"] = _clock - started_at
	_metrics.report_action(action, get_tree())
	await _wait(0.75)
	var lights: Dictionary = _light_state() # 原生待机后的实际租约和三个材质计数。
	assert(_arena() == _arena_before and lights.count == 0 and lights.owners.is_empty())
	clip.merge({"end_draw_frame": Engine.get_frames_drawn(), "seconds": _clock - float(clip.start_seconds), "expected_native_seconds": float(DURATION[action]), "cues": _cues.duplicate(), "lights_peak": _light_peak, "idle_lights": lights, "arena_same": true, "zero_leaked_after_idle": true})
	_metrics.report.clips.append(clip)
	_metrics.save_report(_report_path)
	print("JOHN_SCENE_LINK_CLIP ", JSON.stringify(clip))
## 观察一个完整实际渲染帧；延迟 uniform 上传完成后再采样，不创建新视口。
func _step() -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_clock += get_process_delta_time()
	_metrics.sample()
	_light_peak = maxi(_light_peak, int(_light_material.get_shader_parameter("furnace_skill_count")))
## [param seconds] 为自然待机时长，保持原引擎时间比例和身体更新。
func _wait(seconds: float) -> void:
	var until: float = _clock + seconds # 此次观察间隙的自然结束时点。
	while _clock < until: await _step()
## [param cue] 必须来自原动作事件且不重复；采样容差最多为当前两帧或七十五毫秒。
func _on_cue(cue: StringName) -> void:
	assert(CUES.has(cue) and not _cues.has(cue))
	var elapsed: float = float(_presentation.get("elapsed")) # 信号发出当帧的真实事件时间。
	assert(absf(elapsed - float(CUES[cue])) < maxf(0.075, get_process_delta_time() * 2.0))
	_cues[cue] = elapsed
## [param action]由同一原控制器正式启动；单独记录资源等待与真实游戏帧。
func _on_started(action: StringName) -> void:
	_started_clock = _clock
	var details: Dictionary = _presentation.call("get_preparation_metrics") if _presentation.has_method("get_preparation_metrics") else {} # 旧同步版与新异步版共用观察入口。
	_metrics.record_preparation(action, float(Time.get_ticks_usec() - _request_tick) / 1000.0, details)
	_metrics.start_action(action, _realtime)
## [param action] 必须已自然回到待机；不在信号回调里干预身体或光场。
func _on_finished(action: StringName) -> void:
	assert(action in ACTIONS and StringName(_presentation.get("action")) == &"idle")
	_finished += 1
## 返回现有三份共享材质的真实 uniform 和 owner；世界位置、半径、增益及颜色均数值化入 JSON。
func _light_state() -> Dictionary:
	var result: Dictionary = {"counts": [], "material_ids": [], "world_sources": [], "tints": []} # 只存值，不把材质资源放入报告。
	for material: ShaderMaterial in _pool.get("_materials"): # 原平台合成器和两份共享演员材质。
		result.counts.append(int(material.get_shader_parameter("furnace_skill_count"))); result.material_ids.append(material.get_instance_id())
	assert(result.counts.size() == 3 and result.counts[0] >= 0 and result.counts[0] <= 8)
	for count: int in result.counts: # 三条真实渲染通道必须收到同一份有界光源。
		assert(count == result.counts[0])
	assert(result.material_ids == _metrics.report.get("shared_material_ids", result.material_ids))
	var leases: Dictionary = _pool.get("_leases") # 仅观察独立租约身份。
	result.merge({"count": result.counts[0], "owners": leases.keys(), "self_lease": leases.has(int(_metrics.report.get("john_owner_id", 0)))})
	for index: int in range(result.count): # 固定最多八项，保存实际已上传的世界源和色压参数。
		var source: Vector4 = (_pool.get("_source_buffer") as Array)[index] # x、y、半径和增益。
		var tint: Vector4 = (_pool.get("_tint_buffer") as Array)[index] # 红、绿、蓝和局部场压。
		result.world_sources.append([source.x, source.y, source.z, source.w]); result.tints.append([tint.x, tint.y, tint.z, tint.w])
	return result
## 返回原生场景和演员身份；每次还确认真实受光裁片存在，不制造 IsShow 替身。
func _arena() -> Dictionary:
	assert(Global.main_game == _battle and _battle.board.extent == Vector2i(4, 11))
	var actors: Array[Character000Base] = [] # 函数内临时引用，不跨帧延长演员寿命。
	for cell: PlantCell in _battle.board.cells(): # 正式棋盘仍持有的活植物。
		for plant: Plant000Base in cell.living_plants(): actors.append(plant) # 保留真实占位演员。
	for zombie: Zombie000Base in _battle.zombie_manager.all_zombies_1d: # 正常登记的有机与铁器僵尸。
		if is_instance_valid(zombie) and not zombie.is_death and zombie != _john: actors.append(zombie)
	assert(actors.size() == 14, "Native acceptance actors changed")
	var ids: Array[int] = [] # 排序后的稳定实例身份用于逐段比较。
	var lit_parts: Dictionary = {} # 每名演员实际使用共享受光 shader 的裁片数。
	for actor: Character000Base in actors: # 十二植物与两僵尸始终是同一批场内实体。
		assert(not actor.is_show and not actor.is_queued_for_deletion() and Stage._lit_parts(actor) > 0)
		ids.append(actor.get_instance_id()); lit_parts[str(actor.get_instance_id())] = Stage._lit_parts(actor)
	ids.sort()
	return {"battle_id": _battle.get_instance_id(), "scene": _battle.scene_file_path, "board": [4, 11], "actor_ids": ids, "lit_parts": lit_parts}
## [param action]、[param index] 命名代表帧；[param target] 与 [param elapsed] 区分请求时刻和真实采样时刻。
func _capture(action: StringName, index: int, target: float, elapsed: float) -> void:
	assert(_arena() == _arena_before)
	var filename: String = "%s_%02d.png" % [action, index] # 每张只是验收证据，不能当作运行时动画资源。
	var screenshot: Image = get_viewport().get_texture().get_image() # 已完成本帧绘制的实际战场，临时 CPU 图像。
	assert(screenshot.save_png(_shots_dir.path_join(filename)) == OK)
	_metrics.report.frames.append({"file": filename, "action": action, "target_seconds": target, "native_elapsed": elapsed, "draw_frame": Engine.get_frames_drawn(), "arena_same": true, "lights": _light_state()})
	_metrics.save_report(_report_path)
