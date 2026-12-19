## 正式资源和出生工厂的独立性能基线。禁止读取实际玩家档案。
extends SceneTree

## 只读计数器及采样窗口。
const Metrics = preload("res://tools/performance/metrics.gd")
## 固定随机种子与历史僵尸行走压测的物种组成。
const SEED := 20261124
const SPECIES: Array[int] = [1, 3, 5, 7, 8, 6]
## 样本数据仅在此进程内保存，退出前一次写出。
var _metrics := Metrics.new()
var _result: Dictionary = {}
## 稳态样本窗口长度，单位真实秒。
var _seconds: float = 5.0

func _initialize() -> void:
	_run.call_deferred()

## [param count] 为等待的游戏帧数；不把等待时间计入稳态分布。
func _frames(count: int) -> void:
	for index: int in count:
		await process_frame

## [param label] 为稳定场景阶段；[param scene] 仅用于窗口外快照。
func _sample(label: String, scene: Node, settle_frames: int = 30) -> void:
	await _frames(settle_frames)
	await RenderingServer.frame_post_draw
	var before: Dictionary = _metrics.snapshot(scene) # 资源枚举在计时前。
	var deadline: int = Time.get_ticks_usec() + int(_seconds * 1000000.0) # 固定真实秒数。
	_metrics.begin()
	while Time.get_ticks_usec() < deadline:
		await process_frame
		_metrics.tick()
	var summary: Dictionary = _metrics.finish() # 排序不进入采样。
	summary["before"] = before
	summary["after"] = _metrics.snapshot(scene)
	_result[label] = summary
	print("BASELINE_SAMPLE ", label, " frames=", summary.frames, " p95=", summary.frame_ms.p95)

## 启动、正式城镇稳态、离场回收。不会加载真实存档。
func _menu() -> void:
	await _frames(8)
	_result["autoload"] = _metrics.snapshot(null)
	var started: int = Time.get_ticks_usec() # 不含引擎 Autoload 启动。
	assert(change_scene_to_file("res://scenes/main/00Bootstrap.tscn") == OK)
	var clicked := await preload("res://tests/support/startup_input.gd").confirm(self) # 阅读后点击的单调微秒时间。
	var deadline: int = started + 30000000
	while Time.get_ticks_usec() < deadline:
		var scene: Node = current_scene # 只接受真实正式入口及已揭幕状态。
		if is_instance_valid(scene) and scene.scene_file_path.ends_with("01StartMenuCoastal.tscn") and scene.is_visual_ready() and not scene.get_node("SceneTransition").busy:
			break
		await process_frame
	assert(is_instance_valid(current_scene) and current_scene.scene_file_path.ends_with("01StartMenuCoastal.tscn"))
	assert(current_scene.is_visual_ready() and not current_scene.get_node("SceneTransition").busy)
	await RenderingServer.frame_post_draw
	var ready_usec := Time.get_ticks_usec() # 整段启动和点击后交接使用同一视觉就绪终点。
	_result["boot_to_menu_ms"] = (ready_usec - started) / 1000.0
	_result["click_to_menu_ms"] = (ready_usec - clicked) / 1000.0
	await _sample("menu", current_scene)
	await _release_scene()

## 原生草坪空场和真实波次工厂的行走压力；不等同满阵攻击或实际关卡难度。
func _crowd() -> void:
	var game_global: Node = root.get_node("Global") # 只操作隔离进程的运行态。
	var level = load("res://resources/adventure/island_lawn.tres").duplicate(true)
	level.is_day = false
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.init_tombstone_num = 0
	level.start_sun = 5000
	level.prechosen_cards.clear()
	level.prechosen_cards.append(ResourceCardReference.create(ResourceCardReference.CardType.Plant, CharacterRegistry.PlantType.P002SunFlower))
	game_global.game_para = level
	var started: int = Time.get_ticks_usec() # 直接原生战场装配，非正式导航测速。
	assert(change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK)
	var deadline: int = started + 20000000
	while Time.get_ticks_usec() < deadline and (not is_instance_valid(game_global.main_game) or game_global.main_game.main_game_progress != 3):
		await process_frame
	var battle = game_global.main_game # 使用真实工厂、动画、碰撞、状态。
	assert(is_instance_valid(battle) and battle.main_game_progress == 3)
	_result["direct_battle_ready_ms"] = float(Time.get_ticks_usec() - started) / 1000.0
	var binding: Script = load("res://scripts/adventure/adventure_zombie_tier_binding.gd") # 原生五阶绑定。
	var manager = battle.zombie_manager
	var maker = manager.zombie_wave_manager.zombie_wave_create_manager
	var zombies: Array[Node] = []
	await _sample("empty", battle)
	for count: int in [60, 150, 300]:
		var spawn_started: int = Time.get_ticks_usec() # 包含每六只让帧，不是纯工厂 CPU 时间。
		for index: int in range(zombies.size(), count):
			var lane: int = index % manager.all_zombie_rows.size()
			var unit = maker.wave_create_zombie(SPECIES[index % SPECIES.size()], lane, -1, Callable(), false, binding.new(&"tier5"))
			assert(is_instance_valid(unit))
			unit.global_position.x = 800.0 + float((index * 19) % 160)
			zombies.append(unit)
			if index % 6 == 5:
				await process_frame
		var spawn_ms: float = float(Time.get_ticks_usec() - spawn_started) / 1000.0
		await _frames(65)
		for index: int in zombies.size(): # 五秒窗口重新定位到战场右侧，不改变单位速度或行为。
			zombies[index].global_position.x = 800.0 + float((index * 19) % 160)
		assert(manager.curr_zombie_num == count)
		var label: String = "crowd_%d" % count
		await _sample(label, battle, 0)
		assert(manager.curr_zombie_num == count, "Crowd count changed: expected %d, actual %d" % [count, manager.curr_zombie_num])
		_result[label]["spawn_wall_ms"] = spawn_ms
		_result[label]["actual_zombies"] = manager.curr_zombie_num
	zombies.clear()
	await _release_scene()

## 显式离场但不清理生产资源缓存；用于检查真实所有权释放。
func _release_scene() -> void:
	var scene: Node = current_scene # 保持原节点退出机制。
	current_scene = null
	scene.queue_free()
	await _frames(60)
	await RenderingServer.frame_post_draw
	_result["released"] = _metrics.snapshot(null)

## 参数：场景名称、资源清单 JSON、结果 JSON、采样秒数、隔离目录标记。
func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	assert(args.size() == 5 and OS.get_user_data_dir().contains(args[4]) and args[4].begins_with("pvz-perf-"))
	assert(DisplayServer.get_name() != "headless")
	root.get_node("Global").save_service.stop_autosave()
	seed(SEED)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_seconds = float(args[3])
	assert(_seconds >= 1.0 and _seconds <= 30.0)
	_metrics.paths = PackedStringArray(JSON.parse_string(FileAccess.get_file_as_string(args[1])))
	_result["environment"] = {"engine": Engine.get_version_info(), "adapter": RenderingServer.get_video_adapter_name(),
		"viewport": str(root.size), "physics_hz": Engine.physics_ticks_per_second, "seed": SEED,
		"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method"), "window_seconds": _seconds}
	_result["mode"] = args[0]
	if args[0] == "menu":
		await _menu()
	elif args[0] == "crowd":
		await _crowd()
	else:
		assert(false, "Unknown baseline mode")
	var required: Array = ["autoload", "boot_to_menu_ms", "menu", "released"] if args[0] == "menu" else ["direct_battle_ready_ms", "empty", "crowd_60", "crowd_150", "crowd_300", "released"]
	for key: String in required: # 任何子协程中断都不能成为成功样本。
		if not _result.has(key):
			push_error("Missing baseline phase: " + key)
			quit(1)
			return
	var file: FileAccess = FileAccess.open(args[2], FileAccess.WRITE) # 仅在计时窗口外写一次。
	assert(file != null)
	file.store_string(JSON.stringify(_result))
	file.close()
	print("BASELINE_PASS ", args[0])
	quit(0)
