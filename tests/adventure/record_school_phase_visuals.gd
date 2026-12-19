## Real-school render acceptance. The test supplies an ordinary board formation; all attacks and phase transitions remain native.
extends "res://tests/adventure/test_school_combat_tasks.gd"

const Zombie = CharacterRegistry.ZombieType
var _preview_dir: String
var _presentation: Node
var _first_frame: int

## Use the registered school environment, rather than the generic headless lawn fixture.
func _open() -> bool:
	var stage: StageDefinition = AdventureStageRegistry.resolve(AdventureStageRegistry.ABANDONED_SCHOOL)
	var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL)
	var level: ResourceLevelData = AdventureBattleEnvironmentAdapter.build(stage, phase)
	if not _check(level != null and level.battle_background_texture != null, "registered school background and board"):
		return false
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.start_sun = 10000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, PEA)]
	Global.game_para = level
	if not _check(get_tree().change_scene_to_file(stage.battle_scene) == OK, "real school scene"):
		return false
	for i: int in range(1200):
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			_runtime = _game.battle_phase_policy as Runtime
			return _check(_runtime != null, "real battle owns phase policy")
	return false

func _make_enemy(kind: CharacterRegistry.ZombieType, lane: int, col: int, shift: float = 0.0) -> Zombie000Base:
	var cell: PlantCell = _game.board.cell_at(Vector2i(lane, col))
	var zombie: Zombie000Base = _game.zombie_manager.create_skill_zombie(kind, lane, cell.get_spawn_global_position().x + shift)
	if is_instance_valid(zombie):
		zombie.hp_component.max_hp = maxi(zombie.hp_component.max_hp, 4200)
		zombie.hp_component.curr_hp = zombie.hp_component.max_hp
	return zombie

func _screen(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = _game.get_viewport().get_texture().get_image()
	img.save_png(_preview_dir.path_join(name + ".png"))
	print("SCHOOL_SHOT ", name, " frame=", Engine.get_process_frames(), " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))

func _report(label: String) -> void:
	print("SCHOOL_VISUAL ", label, " surfaces=", _presentation._surfaces.size(),
		" history=", _presentation.history._tracks.size(),
		" pending=", _runtime.payload_buffer.pending_count(), " unsupported=", _presentation.pool.unsupported.keys())
	var faces: RefCounted = _presentation.pool.faces
	var actors: Array = _presentation._surfaces.values()
	var plant_faces: int = faces.bound_count(0, actors)
	var zombie_faces: int = faces.bound_count(1, actors)
	print("SCHOOL_FACES ", label, " plant_parts=", plant_faces, " zombie_parts=", zombie_faces)
	_check(plant_faces > 0 and zombie_faces > 0, "both factions have actual face material bindings")

func _run() -> void:
	_preview_dir = OS.get_environment("SCHOOL_PREVIEW_DIR")
	if not _check(OS.get_user_data_dir().contains("school_phase_20261202") and not _preview_dir.is_empty() and DisplayServer.get_name() != "headless", "isolated graphical preview"):
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	var user: String = "school-visual-" + str(Time.get_ticks_usec())
	if not _check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "new isolated profile"):
		get_tree().quit(2)
		return
	if not await _open():
		get_tree().quit(1)
		return
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"school_visual")
	_presentation = _game.get_node_or_null("SchoolTemporalController/PhasePresentation")
	if not _check(is_instance_valid(_presentation), "visual subscriber installed"):
		get_tree().quit(1)
		return
	_runtime.remaining = 6.0
	# Move the capture fixture out of the way of the normal arrival UI; the actual stage art stays untouched.
	var kinds: Array[CharacterRegistry.PlantType] = [
		Species.P019ThreePeater, Species.P008PeaShooterDouble, Species.P040MelonPult,
		Species.P001PeaShooterSingle, Species.P035CornPult, Species.P029SplitPea]
	for lane: int in range(6):
		_place(kinds[lane], lane, 1)
		_place(Species.P001PeaShooterSingle if lane % 2 == 0 else Species.P033CabbagePult, lane, 3)
		_place(WALL, lane, 5)
	_place(Species.P055Snapdragon, 2, 4)
	_place(Species.P002SunFlower, 0, 0)
	_place(Species.P030StarFruit, 1, 0)
	_place(Species.P051Bloomerang, 2, 0)
	_place(Species.P054Dandelion, 3, 0)
	_place(Species.P052ElectricPeashooter, 4, 0)
	_place(Species.P050LightningReed, 5, 0)
	var enemies: Array[CharacterRegistry.ZombieType] = [Zombie.Z001Norm, Zombie.Z005Bucket, Zombie.Z008Football, Zombie.Z007ScreenDoor, Zombie.Z003Cone, Zombie.Z024Gargantuar]
	for lane: int in range(6):
		_make_enemy(enemies[lane], lane, 8)
		_make_enemy(Zombie.Z001Norm, lane, 10)
	_first_frame = Engine.get_process_frames()
	print("SCHOOL_VIDEO_START ", _first_frame)
	await _frames(175)
	_report("monochrome")
	await _screen("01_monochrome")
	await _frames(150)
	await _screen("02_exposure")
	_check(await _wait_settle(Runtime.Phase.FILM), "film phase rendered")
	await _frames(22)
	_report("film")
	var visible_native: bool = true
	for enemy: Zombie000Base in _game.zombie_manager.all_zombies_1d:
		if not enemy.hp_component.has_native_damage_immunity() and enemy.body.change_color.has(BodyCharacter.E_ChangeColors.DamageImmunity):
			visible_native = false
	_check(visible_native, "film does not inherit red phase-immunity tint")
	await _screen("03_release")
	await _frames(80)
	await _screen("04_film")
	# Return before the native last-flight bullets finish, then capture the real frozen history.
	_runtime.request_switch()
	_check(await _wait_settle(Runtime.Phase.MONOCHROME), "return phase rendered")
	await _frames(18)
	_report("frozen_history")
	await _screen("05_frozen_history")
	await _frames(90)
	await _screen("06_monochrome_again")
	_check(_presentation.pool.unsupported.is_empty(), "all visible native body materials composable in preview")
	print("SCHOOL_VIDEO_DONE ", Engine.get_process_frames())
	print("SCHOOL_VISUAL_RESULT=", "PASS" if _failures == 0 else "FAIL", " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
