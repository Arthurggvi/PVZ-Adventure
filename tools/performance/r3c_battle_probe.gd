## 原生战斗混合工作压力：6辆雪橇散队、18只延迟出生、外观预热/图集。
## 只测调度器及相邻优先级的实际主线程墙钟；不是全游戏帧时间。
extends Node

class BeforeScheduler extends Node:
	var stamp: int = 0
	func _process(_delta: float) -> void:
		stamp = Time.get_ticks_usec()

var _before: BeforeScheduler
var _recording: bool = false
var _samples: Array[Dictionary] = []
var _manager: ZombieManager
var _scheduler: ZombieUpdateScheduler
var _spawned: int = 0
var _order: Array[int] = []

func _ready() -> void:
	get_tree().current_scene = null
	process_priority = 21
	set_process(false)
	_run.call_deferred()

func _process(_delta: float) -> void:
	if not _recording:
		return
	var spent: int = maxi(0, Time.get_ticks_usec() - _before.stamp)
	_samples.append({"usec":spent,"spawned":_spawned,"zombies":_manager.curr_zombie_num})
	if _scheduler.has_method("frame_work_report"):
		_samples[-1]["budget"] = _scheduler.call("frame_work_report")

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r3c-battle-probe"))
	Global.save_service.stop_autosave()
	seed(20261202)
	var level: ResourceLevelData = load("res://resources/adventure/island_lawn.tres").duplicate(true)
	level.is_day = false
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.init_tombstone_num = 0
	level.start_sun = 5000
	level.prechosen_cards.clear()
	level.prechosen_cards.append(ResourceCardReference.create(ResourceCardReference.CardType.Plant, CharacterRegistry.PlantType.P002SunFlower))
	Global.game_para = level
	assert(get_tree().change_scene_to_file("res://scenes/main/MainGame01Front.tscn") == OK)
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and (not is_instance_valid(Global.main_game) or Global.main_game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME):
		await get_tree().process_frame
	var game: MainGameManager = Global.main_game
	assert(is_instance_valid(game) and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME)
	_manager = game.zombie_manager
	_scheduler = _manager.periodic_updates
	_before = BeforeScheduler.new()
	_before.process_priority = 19
	add_child(_before)
	var sleds: Array[Zombie014Bobsled] = []
	for i: int in 6:
		var sled: Zombie014Bobsled = _spawn(CharacterRegistry.ZombieType.Z014Bobsled, &"tier5", i % 5) as Zombie014Bobsled
		assert(is_instance_valid(sled))
		sleds.append(sled)
	# 正常资源准备入口：先保证五阶子队员已就绪，再制造三阶预热与散队竞争。
	deadline = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline and (_scheduler.has_pending_appearance_producers() or int(_scheduler.atlas_usage().pending) > 0):
		await get_tree().process_frame
	assert(not _scheduler.has_pending_appearance_producers())
	_scheduler.request_bobsled_crew(&"elite")
	for sled: Zombie014Bobsled in sleds:
		sled._queue_crash()
	for i: int in 18:
		_scheduler.enqueue_battle_spawn(_spawn_deferred.bind(i))
	_recording = true
	set_process(true)
	var started: int = Time.get_ticks_usec()
	var drain_frames: int = 0
	deadline = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		drain_frames += 1
		if not _scheduler.has_pending_appearance_producers() and int(_scheduler.atlas_usage().pending) == 0:
			break
	_recording = false
	set_process(false)
	assert(not _scheduler.has_pending_appearance_producers() and int(_scheduler.atlas_usage().pending) == 0)
	assert(_spawned == 18 and _order == range(18))
	var crews: int = 0
	for unit: Zombie000Base in _manager.all_zombies_1d:
		if is_instance_valid(unit) and unit.zombie_type == CharacterRegistry.ZombieType.Z1001BobsledSingle:
			crews += 1
			assert(unit.adventure_tier_id == &"tier5")
	assert(crews == 24)
	assert(_manager.curr_zombie_num == 42)
	var result := {"samples":_samples, "drain_frames":drain_frames,
		"wall_ms":float(Time.get_ticks_usec()-started)/1000.0,"deferred":_spawned,"crew":crews,"zombies":_manager.curr_zombie_num}
	var args: PackedStringArray = OS.get_cmdline_user_args()
	assert(args.size() == 1)
	var file: FileAccess = FileAccess.open(args[0], FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify(result)); file.close()
	get_tree().current_scene = null
	game.queue_free()
	for i: int in 12:
		await get_tree().process_frame
	assert(not is_instance_valid(game) and not is_instance_valid(_scheduler))
	print("R3C_BATTLE_PROBE_PASS frames=",drain_frames," crew=",crews," deferred=",_spawned)
	get_tree().quit(0)

func _spawn_deferred(index: int) -> void:
	var species: int = [1,3,5,7,8,12][index % 6]
	var unit: Zombie000Base = _spawn(species, &"elite", index % 5)
	assert(is_instance_valid(unit))
	_spawned += 1
	_order.append(index)

func _spawn(species: int, tier: StringName, lane: int) -> Zombie000Base:
	var row: ZombieRow = _manager.all_zombie_rows[lane]
	return _manager.create_norm_zombie(species, row, {
		Zombie000Base.E_ZInitAttr.CharacterInitType: Character000Base.E_CharacterInitType.IsNorm,
		Zombie000Base.E_ZInitAttr.Lane: lane,
		Zombie000Base.E_ZInitAttr.CurrWave: -1,
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
	}, Vector2(850.0, row.zombie_create_position.global_position.y), Callable(), AdventureZombieTierBinding.new(tier))
