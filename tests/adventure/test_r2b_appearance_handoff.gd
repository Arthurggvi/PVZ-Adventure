## R2-B 原生阶段交接外观生命周期对照；使用真实注册场景及正式续战事务。
extends Node

## 在隔离草坪首胜中操作现有剧情面板，等待对应持久收据。
const FirstVictory := preload("res://tests/support/lawn_first_victory.gd")

var _report: Dictionary = {}
var _baseline := false
var _output: String = ""

func _ready() -> void:
	get_tree().current_scene = null
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r2b-handoff"))
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--baseline":
			_baseline = true
		elif arg.begins_with("--report="):
			_output = arg.trim_prefix("--report=")
	_report["baseline"] = _baseline
	_report["renderer"] = RenderingServer.get_video_adapter_name()
	Global.save_service.stop_autosave()
	seed(20261201)
	var username := "r2b-phase"
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	assert(Global.adventure_inventory.add_item("lawn_nightmare_key", 1))
	assert(get_tree().change_scene_to_file(AdventureSession.MAP_SCENE) == OK)
	assert(await _wait_scene(AdventureSession.MAP_SCENE))
	var transition: Node = get_tree().current_scene.get_node("SceneTransition")
	assert(AdventureSession.enter_stage(1, StagePhaseDefinition.Kind.NORMAL, transition))
	assert(await _wait_scene(Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.MainGameFront]))
	var game: MainGameManager = Global.main_game
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and (game.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not game.card_manager.is_norm_appeared):
		await get_tree().process_frame
	assert(game.main_game_progress == MainGameManager.E_MainGameProgress.CHOOSE_CARD)
	var chooser: CardSlotNorm = game.card_manager.card_slot_norm
	chooser._on_re_card_button_pressed()
	chooser._on_texture_button_pressed()
	deadline = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	assert(game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME)
	assert(chooser.card_slot_candidate.get_all_candidates().is_empty())
	var first_card: Card = chooser.card_slot_battle.curr_cards[0]
	var roots = Global.character_registry._battle_scope
	var retired: String = CharacterRegistry.ZombieInfo[7][CharacterRegistry.ZombieInfoAttribute.ZombieScenes]
	# 构造旧阶段独占铁门僵尸根；正式下一阶段名单不含铁门。
	AdventureSession.active_phase.wave_profile.bands[0].zombie_weights[7] = 1
	Global.character_registry.retain_prepared_battle(game, [load(retired)])
	assert(roots._resources.has(retired))
	# 真实等阶外观编译：铁门只属于旧阶段，普僵为后续共享物种。
	var manager: ZombieManager = game.zombie_manager
	var scheduler: ZombieUpdateScheduler = manager.periodic_updates
	var actor: Zombie000Base = (load(retired) as PackedScene).instantiate()
	actor.curr_zombie_row_type = CharacterRegistry.ZombieRowType.Land
	manager.apply_spawn_appearance(actor, &"elite")
	var key: String = retired + ":elite"
	assert(manager._appearances.has(key))
	# 两组执行同样的实例构造、释放和排队；仅候选版调用无副作用的保护断言。
	if not _baseline:
		assert(int(manager.call("retire_completed_appearances", PackedStringArray([retired]))) == 0)
	var copy: Zombie000Base = (load(retired) as PackedScene).instantiate()
	copy.curr_zombie_row_type = CharacterRegistry.ZombieRowType.Land
	manager.apply_spawn_appearance(copy, &"elite")
	actor.free()
	if not _baseline:
		assert(int(manager.call("retire_completed_appearances", PackedStringArray([retired]))) == 0)
	copy.free()
	scheduler.enqueue_battle_spawn(func(): pass)
	if not _baseline:
		assert(int(manager.call("retire_completed_appearances", PackedStringArray([retired]))) == 0)
	var common: String = CharacterRegistry.ZombieInfo[1][CharacterRegistry.ZombieInfoAttribute.ZombieScenes]
	var shared: Zombie000Base = (load(common) as PackedScene).instantiate()
	shared.curr_zombie_row_type = CharacterRegistry.ZombieRowType.Land
	manager.apply_spawn_appearance(shared, &"elite")
	shared.free()
	# 同样的渲染等待窗口；降低测试时间推进，仅防止首波在合图测量中抢入。
	var old_scale: float = Engine.time_scale
	Engine.time_scale = 0.2
	deadline = Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline and int(_atlas_usage(scheduler).pending) > 0:
		await get_tree().process_frame
	Engine.time_scale = old_scale
	assert(int(_atlas_usage(scheduler).pending) == 0, "atlas warmup complete")
	for frame: int in 20:
		await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	_report["before"] = _snapshot(manager)
	var retired_textures: Dictionary = _exclusive_atlases(manager, key)
	var old_bytes: int = 0
	for receipt: Dictionary in retired_textures.values():
		old_bytes += int(receipt.bytes)
	_report["exclusive_atlas_bytes"] = old_bytes
	if DisplayServer.get_name() != "headless":
		assert(old_bytes > 0, "real uploaded atlas in retired cache")
	# 注入清场边界，而非跳过奖励/钥匙/续战接口。
	var waves: ZombieWaveManager = game.zombie_manager.zombie_wave_manager
	waves.stop_wave_refresh()
	assert(game.zombie_manager.curr_zombie_num == 0)
	waves.curr_wave = waves.max_wave - 1
	game.zombie_manager.is_end_wave = true
	assert(AdventureSession.can_accept_victory())
	game.adventure_continuation.complete_checkpoint(Vector2.ZERO)
	assert(await FirstVictory.read_home_opening(game.adventure_continuation), "首次通关的家园对白和赠礼应在续战前完成")
	deadline = Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline and not is_instance_valid(game.adventure_continuation.dialog):
		await get_tree().process_frame
	assert(is_instance_valid(game.adventure_continuation.dialog))
	assert(Global.adventure_inventory.get_item_count("lawn_nightmare_key") == 1)
	game.adventure_continuation.dialog._confirm_button.pressed.emit()
	deadline = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline and (AdventureSession.active_phase_kind != StagePhaseDefinition.Kind.NIGHTMARE or get_tree().paused or game.adventure_runtime == null):
		await get_tree().process_frame
	assert(AdventureSession.active_phase_kind == StagePhaseDefinition.Kind.NIGHTMARE and not get_tree().paused)
	assert(Global.main_game == game and game.adventure_runtime != null)
	assert(Global.adventure_inventory.get_item_count("lawn_nightmare_key") == 0)
	assert(is_instance_valid(first_card) and chooser.card_slot_battle.curr_cards[0] == first_card)
	assert(not roots._resources.has(retired), "completed exclusive root should retire")
	assert(Global.bullet_registry._battle_scope._resources.size() == 2)
	for i: int in 20:
		await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	_report["after"] = _snapshot(manager)
	var retained_bytes: int = 0
	for receipt: Dictionary in retired_textures.values():
		if receipt.ref.get_ref() != null:
			retained_bytes += int(receipt.bytes)
	_report["exclusive_atlas_remaining_bytes"] = retained_bytes
	assert(retained_bytes == (old_bytes if _baseline else 0), "exclusive atlas lifetime")
	assert(manager._appearances.has(key) == _baseline, "retired root appearance")
	assert(manager._appearances.has(common + ":elite"), "shared future appearance preserved")
	# 旧物种仍有正式按需出生路径：资源退役不是禁用物种。
	var regenerated: Zombie000Base = (load(retired) as PackedScene).instantiate()
	regenerated.curr_zombie_row_type = CharacterRegistry.ZombieRowType.Land
	manager.apply_spawn_appearance(regenerated, &"elite")
	assert(manager._appearances.has(key))
	regenerated.free()
	if not _output.is_empty():
		var file: FileAccess = FileAccess.open(_output, FileAccess.WRITE)
		assert(file != null)
		file.store_string(JSON.stringify(_report))
		file.close()
	print("R2B_APPEARANCE_HANDOFF_PASS baseline=",_baseline," before=",_report.before," after=",_report.after)
	get_tree().quit(0)

func _wait_scene(path: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		var scene: Node = get_tree().current_scene
		if is_instance_valid(scene) and scene.scene_file_path == path and not scene.get_node("SceneTransition").busy:
			return true
		await get_tree().process_frame
	return false

## 兼容同一份探针在原版账本和候选账本执行，旧版只累计完成字节。
func _atlas_usage(scheduler: ZombieUpdateScheduler) -> Dictionary:
	if scheduler.has_method("atlas_usage"):
		return scheduler.call("atlas_usage")
	var queue: Array = scheduler.get("_atlas_queue")
	return {"pending": queue.size(), "resident_bytes": int(scheduler.get("_atlas_bytes")), "reserved_bytes": 0, "charged_bytes": int(scheduler.get("_atlas_bytes"))}

func _snapshot(manager: ZombieManager) -> Dictionary:
	return {"keys": manager._appearances.keys(), "atlas": _atlas_usage(manager.periodic_updates),
		"video_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		"texture_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"static_bytes": Performance.get_monitor(Performance.MEMORY_STATIC)}

## 只借用旧外观中实际图集的身份；报告弱引用而不是延长纹理寿命。
func _exclusive_atlases(manager: ZombieManager, key: String) -> Dictionary:
	var result: Dictionary = {}
	var appearance: AdventureZombieTierArt.PreparedAppearance = manager._appearances[key]
	for fields: Dictionary in appearance.properties.values():
		for value: Variant in fields.values():
			if value is AtlasTexture and value.atlas is ImageTexture and (value.atlas.resource_path.is_empty() or value.atlas.resource_path.begins_with("res://resources/adventure/baked_zombie_appearance/")):
				var texture: ImageTexture = value.atlas
				var size: Vector2i = Vector2i(texture.get_size())
				result[texture.get_instance_id()] = {"ref": weakref(texture), "bytes": size.x * size.y * 4}
	return result
