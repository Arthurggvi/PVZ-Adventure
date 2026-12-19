## 钟楼专项。由隔离工具直接挂入原生关卡，计时段内保持完整光照、暂停演出和战斗更新。
extends Node

## 正式钟楼场景的根脚本。
const Battle := preload("res://scripts/adventure/clock_tower_battle.gd")
## 读取真实时间领主的当前乐章与坠落状态。
const Lord := preload("res://scripts/adventure/clock_tower/eternity/time_lord.gd")
## 统一分位数和资源计数。
const Metrics := preload("res://tools/performance/metrics.gd")
## 固定进场、部署与普通末波的随机种子，噩梦末波使用相邻种子。
const SEED := 18420142
## 普通、铁桶、铁门、发条、怀表、修表匠和调表师的正式编号。
const ROSTER := [1, 59, 60, 61, 62, 63, 64]
## 演出采用真实乐章编号，转阶段后仍由正式调度器排入休止段。
const Song := Lord.Fugue.Bird.Song
## 本局唯一战场，退出后检查弱引用。
var _game: Battle
## 采样器只在窗口内逐帧采样，窗口外记录视口。
var _metrics := Metrics.new()
## 每段目标长度，单位为物理步。
var _steps: int
## 各段的计时、游戏状态和场景释放结果。
var _report: Dictionary
## 仅计入进入原生弹道根的子弹。
var _shots := 0


## 保持探针在过场暂停期间可用，战场本身沿用项目暂停策略。
func _ready() -> void:
	get_tree().current_scene = null
	process_mode = PROCESS_MODE_ALWAYS
	_run.call_deferred()


## 从 [param child] 识别原生弹道，不给命中或伤害路径挂钩。
func _shot(child: Node) -> void:
	if child is Bullet000Base:
		_shots += 1


## 读取窗口两端实际游戏状态，核对计时覆盖的机制、进度和活体负载。
func _state() -> Dictionary:
	var chief := _game.crew.angel as Lord # 夜间临界波前为空。
	var motion := _game.tower.lift.motion # 同一套控制台时钟和机位。
	var show := chief.performance if is_instance_valid(chief) else null # 不跨窗口保留角色。
	return {"action": _game.action_time, "turn": motion.turn, "beat": motion.beat,
		"sliding": motion.sliding, "plunge": motion.plunge, "spiders": _game.crew.spiders.size(),
		"night": _game.tower.cathedral != null, "zombies": _game.zombie_manager.curr_zombie_num,
		"shots": _shots, "tracked_actors": _game.crew.actors.size(), "paused": get_tree().paused, "song": show.movement if show else -1,
		"song_time": show.time if show else -1.0, "boss_time": show.total if show else -1.0,
		"abyss": show.abyss if show else -1.0}


## 统计 [param label] 指定的完整显示帧。自由帧保留最后一次补步，固定帧必须逐帧吻合。
func _sample(label: String) -> void:
	await get_tree().process_frame
	var start := _state() # 只在两端读取真实状态。
	var first := Engine.get_physics_frames() # 补步总数不依赖显示频率。
	_metrics.begin()
	while Engine.get_physics_frames() - first < _steps:
		await get_tree().process_frame
		_metrics.tick()
	var result := _metrics.finish() # 帧间隔以单调时钟计量。
	result.physics_steps = Engine.get_physics_frames() - first
	result.start = start
	result.end = _state()
	assert(result.frames > 0 and result.draw_calls.max > 0)
	assert(_game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME)
	assert(not _report.environment.fixed or (result.frames == _steps and result.physics_steps == _steps))
	_report[label] = result
	print("BASELINE_SAMPLE ", label, " frames=", result.frames, " p95=", result.frame_ms.p95)


## 在后场布置两列原生植物。保留换位碾压和受击，后续不补种。
func _deploy() -> void:
	for row: int in 7: # 七阶盘的真实行索引。
		for col: int in 2: # 每行双发与单发各一株。
			var cell := _game.board.cell_at(Vector2i(row, col)) # 使用正式地块索引。
			var unit := cell.create_plant(8 if col == 0 else 1, false, false, false, false, null, PlantCell.PlacementOrigin.LevelSetup) # 不改射速。
			assert(is_instance_valid(unit))


## 以正式工种填入七行，确保升降和噩梦两段均有真实目标。
func _workers() -> void:
	for row: int in 7: # 固定种类和行，保留工种原生行动。
		var enemy := _game.zombie_manager.create_skill_zombie(ROSTER[row], row, 1320.0, &"elite") # 各工种仍有正常移动、受击和死亡。
		assert(is_instance_valid(enemy))


## 仅在窗口之间击败普通敌人，避免快速跳波时叠加多段来敌。保留坠塔、复活、历史和技能召唤。
func _clear_workers() -> void:
	for unit: Zombie000Base in _game.zombie_manager.all_zombies_1d.duplicate(): # 死亡会改变原列表。
		if is_instance_valid(unit) and not unit.is_death:
			unit.hp_component.Hp_loss_death(false)


## 将波号推进到末段，保留关卡原生出怪、末波清场及续战控制器。
## [param normal] 为真时确认进入噩梦，否则等待时间领主的正式入场。
func _end_waves(normal: bool) -> void:
	var manager := _game.zombie_manager # 本场的正式刷新器。
	_clear_workers()
	var waves := manager.zombie_wave_manager # 该阶段正式刷新器。
	waves.stop_wave_refresh()
	# 切阶段会单独重置出怪器，指定末波种子后仍走正式的选行、装备和刷新过程。
	waves.zombie_wave_create_manager.set_adventure_seed(SEED + (0 if normal else 1))
	waves.curr_wave = waves.max_wave - 2
	waves.adventure_battle_started.emit()
	waves.flag_progress_bar.show()
	await waves.start_next_wave()
	var until := _game.action_time + (2.756 if normal else 4.032) # 避开首批工种尚未入场的时段。
	while _game.action_time < until:
		await get_tree().process_frame
	_clear_workers()
	if normal:
		var continuation := _game.adventure_continuation # 使用与玩家确认相同的入口。
		while not is_instance_valid(continuation.dialog):
			await get_tree().process_frame
		continuation.dialog.confirmed.emit(1)
		var gate := _game.phase_presentation as Battle.NightGate # 收到正式续战结果且闸门退场后才开始噩梦采样。
		while gate.age >= 0.0 or AdventureSession.active_phase_kind != StagePhaseDefinition.Kind.NIGHTMARE:
			await get_tree().process_frame
		waves.stop_wave_refresh()
	else:
		while manager.get_living_bosses().is_empty():
			await get_tree().process_frame


## 打开隔离档案和正式关卡，依次测量升降、重组、噩梦、登场、钟声、织布机、无尽下坠和回溯。
func _run() -> void:
	var args := OS.get_cmdline_user_args() # 输出、每段秒数、时间模式。
	assert(args.size() == 3 and OS.get_user_data_dir().contains("pvz-perf-appdata"))
	assert(DisplayServer.get_name() != "headless" and Global.start_profile_services())
	Global.save_service.stop_autosave()
	var user := "tower-" + str(Time.get_ticks_usec()) # 独立进程的临时用户。
	assert(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user())
	Global.global_game_state.adventure_state.tutorial_steps["character_skill_desktop"] = true
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	seed(SEED)
	_game = load("res://scenes/adventure/clock_tower_battle.tscn").instantiate()
	get_tree().root.add_child(_game)
	get_tree().current_scene = _game
	_game.tree_exiting.connect(_unexpected_exit, CONNECT_ONE_SHOT)
	while _game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	_game.zombie_manager.zombie_wave_manager.stop_wave_refresh()
	var seconds := float(args[1]) # 与五列专项一样接受小数，按物理步长就近取整。
	assert(not _game.tower.economical and not get_tree().paused and seconds >= 1.0 and seconds <= 5.0)
	_steps = roundi(seconds * Engine.physics_ticks_per_second)
	_report = {"mode": "tower", "environment": {"engine": Engine.get_version_info().string,
		"adapter": RenderingServer.get_video_adapter_name(), "viewport": str(get_tree().root.size),
		"physics_hz": Engine.physics_ticks_per_second, "speed": Engine.time_scale, "seed": SEED,
		"last_wave_seeds": [SEED, SEED + 1],
		"fixed": args[2] == "fixed", "max_fps": Engine.max_fps, "vsync": DisplayServer.window_get_vsync_mode(),
		"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method")}}
	_game.bullets.child_entered_tree.connect(_shot)
	seed(SEED)
	_deploy()
	_workers()
	while _game.action_time < 2.0:
		await get_tree().process_frame
	await _sample("ascent")
	assert(_shots > 0)
	_report.normal = _metrics.snapshot(_game)
	_clear_workers()
	_workers()
	while _game.action_time < 8.0:
		await get_tree().process_frame
	await _sample("exchange")
	await _end_waves(true)
	assert(_game.tower.cathedral != null)
	_workers()
	await _sample("nightmare")
	await _end_waves(false)
	var chief := _game.zombie_manager.get_living_bosses()[0] as Lord # 时间领主的动作使用原生驱动。
	var show := chief.performance # 只固定乐章顺序，保留过场、召唤和攻击逻辑。
	show.sequence.assign([Song.CHIME, Song.GLARE, Song.FLIGHT, Song.ZENITH])
	await _sample("arrival")
	while show.movement != Song.CHIME:
		await get_tree().process_frame
	await _sample("bells")
	_clear_workers()
	while show.movement != Song.GLARE:
		await get_tree().process_frame
	assert(_game.crew.spiders.size() >= 2)
	await _sample("looms")
	_report.encounter = _metrics.snapshot(_game)
	_clear_workers()
	chief.be_attacked_bullet(158201)
	while show.movement != Song.FLIGHT:
		await get_tree().process_frame
	assert(show.abyss >= 0.0)
	await _sample("fall")
	_clear_workers()
	while show.movement != Song.ZENITH:
		await get_tree().process_frame
	_clear_workers()
	show.reverse(1)
	await _sample("vault")
	_report.abyss = _metrics.snapshot(_game)
	assert(not get_tree().paused and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME)
	_game.bullets.child_entered_tree.disconnect(_shot)
	var old_game: WeakRef = weakref(_game) # 检查释放，避免持有战斗节点。
	get_tree().current_scene = null
	_game.tree_exiting.disconnect(_unexpected_exit)
	_game.queue_free()
	_game = null
	for frame: int in 60: # 和其余专项使用相同的离场窗口。
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	assert(old_game.get_ref() == null)
	_report.released = _metrics.snapshot(null)
	_report.released.orphans = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if _report.released.orphans > 0:
		Node.print_orphan_nodes() # 给偶发的退场残留保留具体节点名，退出诊断仍由统一运行器判定。
	var output := FileAccess.open(args[0], FileAccess.WRITE) # 退出也成功才发布结果。
	assert(output != null)
	output.store_string(JSON.stringify(_report))
	output.close()
	print("BASELINE_PASS tower")
	get_tree().quit(0)


## 目标窗口之前战斗退场属于失败，不能把主菜单计时算作钟楼。
func _unexpected_exit() -> void:
	push_error("钟楼在采样结束前离场")
	get_tree().quit(1)
