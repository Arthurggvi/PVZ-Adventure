## 真实雪橇出生、分帧准备、原生四人散队及退出取消。
extends Node

func _ready() -> void:
	get_tree().current_scene = null
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r2b-bobsled"))
	Global.save_service.stop_autosave()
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
	var manager: ZombieManager = game.zombie_manager
	var scheduler: ZombieUpdateScheduler = manager.periodic_updates
	var sled: Zombie014Bobsled = _spawn(manager, &"tier5", 2)
	assert(is_instance_valid(sled))
	# 同阶第二次请求不得重复准备；预热完成前不能退休。
	scheduler.request_bobsled_crew(&"tier5")
	assert(scheduler.has_pending_appearance_producers())
	var key: String = BobsledCrewWarmup.SCENE_PATH + ":tier5"
	deadline = Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline and (scheduler.has_pending_appearance_producers() or int(scheduler.atlas_usage().pending) > 0):
		await get_tree().process_frame
	assert(manager._appearances.has(key) and not scheduler.has_pending_appearance_producers())
	var appearance: AdventureZombieTierArt.PreparedAppearance = manager._appearances[key]
	var existing: Dictionary = scheduler.atlas_usage()
	sled._queue_crash()
	sled._queue_crash()
	for frame: int in 10:
		await get_tree().process_frame
	var crew: Array[Zombie000Base] = []
	for unit: Zombie000Base in manager.all_zombies_1d:
		if is_instance_valid(unit) and unit.zombie_type == CharacterRegistry.ZombieType.Z1001BobsledSingle:
			crew.append(unit)
	assert(crew.size() == 4 and not is_instance_valid(sled), "atomic four-member handoff")
	for member: Zombie000Base in crew:
		assert(member.adventure_tier_id == &"tier5")
	assert(manager._appearances[key] == appearance and appearance.has_consumers())
	assert(scheduler.atlas_usage().charged_bytes == existing.charged_bytes, "no duplicate atlas after actual crew spawn")
	assert(manager.retire_completed_appearances(PackedStringArray([BobsledCrewWarmup.SCENE_PATH])) == 0)
	# 第二种等阶的真实预热刚入队即离开战场；禁止迟到任务在旧管理器上发布。
	var another: Zombie014Bobsled = _spawn(manager, &"elite", 3)
	assert(is_instance_valid(another) and scheduler.has_pending_appearance_producers())
	crew.clear()
	appearance = null
	get_tree().current_scene = null
	game.queue_free()
	for frame: int in 12:
		await get_tree().process_frame
	assert(not is_instance_valid(game) and not is_instance_valid(scheduler))
	print("R2B_BOBSLED_PASS: prewarm, duplicate, four tier5 members, live pin, exit with pending elite")
	get_tree().quit(0)

## 直接走原生正式出生工厂；夹具不依赖雪地关卡的自然随机刷怪许可。
func _spawn(manager: ZombieManager, tier: StringName, lane: int) -> Zombie014Bobsled:
	var row: ZombieRow = manager.all_zombie_rows[lane]
	return manager.create_norm_zombie(CharacterRegistry.ZombieType.Z014Bobsled, row, {
		Zombie000Base.E_ZInitAttr.CharacterInitType: Character000Base.E_CharacterInitType.IsNorm,
		Zombie000Base.E_ZInitAttr.Lane: lane,
		Zombie000Base.E_ZInitAttr.CurrWave: -1,
		Zombie000Base.E_ZInitAttr.ParticipatesNaturalRefresh: false,
	}, Vector2(750.0, row.zombie_create_position.global_position.y), Callable(), AdventureZombieTierBinding.new(tier)) as Zombie014Bobsled
