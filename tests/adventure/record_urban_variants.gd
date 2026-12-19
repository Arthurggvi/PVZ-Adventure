## Isolated recording fixture: official city environment, native actor scenes and attack callbacks.
extends "res://tests/adventure/test_squash_promotions.gd"

const Z = CharacterRegistry.ZombieType
const P = CharacterRegistry.PlantType
var _label: Label
var _stage: StageDefinition
var _group: Array[Zombie000Base] = []
var _out: String
var _frame_start: int

func _run() -> void:
	if not OS.get_user_data_dir().contains("urban-variant-preview"):
		push_error("PREVIEW REQUIRES ISOLATED PROFILE")
		get_tree().quit(2)
		return
	Global.save_service.stop_autosave()
	_out = OS.get_environment("URBAN_PREVIEW_DIR")
	_stage = load("res://resources/adventure/stages/midnight_city_boulevard.tres") as StageDefinition
	var phase := AdventureStageCatalog.find_phase(_stage, StagePhaseDefinition.Kind.NORMAL)
	var level := AdventureBattleEnvironmentAdapter.build(_stage, phase)
	assert(level != null)
	level.look_show_zombie = false
	level.can_choosed_card = false
	level.monster_mode = ConstLevelData.E_MonsterMode.Null
	level.is_day_sun = false
	level.start_sun = 5000
	level.prechosen_cards = [ResourceCardReference.create(ResourceCardReference.CardType.Plant, P.P004WallNut), ResourceCardReference.create(ResourceCardReference.CardType.Plant, P.P001PeaShooterSingle)]
	Global.game_para = level
	assert(get_tree().change_scene_to_file(_stage.battle_scene) == OK)
	for i in range(1200):
		await get_tree().physics_frame
		_game = Global.main_game
		if is_instance_valid(_game) and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			break
	assert(is_instance_valid(_game) and _game.zombie_manager.is_game_running())
	_game.zombie_manager.zombie_wave_manager.suspend_advancement(&"urban_preview")
	Global.config_service.display_zombie_HP_label = false
	Global.config_service.display_plant_HP_label = false
	var overlay := CanvasLayer.new()
	overlay.layer = 90
	add_child(overlay)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 19)
	_label.add_theme_color_override("font_color", Color(0.94,0.97,1.0))
	_label.add_theme_color_override("font_shadow_color", Color(0.04,0.06,0.10,0.95))
	_label.add_theme_constant_override("shadow_offset_x", 2)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_label.position = Vector2(24, 48)
	overlay.add_child(_label)
	var leader := _spawn_variant(Z.Z046UrbanJackson, 1, 7)
	var dancer := _spawn_variant(Z.Z047UrbanDancer, 3, 5)
	var paper := _spawn_variant(Z.Z049UrbanPaper, 2, 8)
	var balloon := _spawn_variant(Z.Z050UrbanBalloon, 0, 8)
	_place(P.P004WallNut, 2, 2)
	_place(P.P004WallNut, 3, 1)
	_label.text = "MIDNIGHT CITY   /   URBAN VARIANTS"
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	_frame_start = Engine.get_frames_drawn()
	print("URBAN_RECORD_START ", _frame_start)
	_snap("01_entrance")
	await get_tree().create_timer(0.8).timeout
	leader.state_machine.begin_first_summon()
	await get_tree().create_timer(0.75).timeout
	_label.text = "DANCE KING  /  OFFICE DANCERS"
	dancer.hp_component.Hp_loss(dancer.hp_component.max_hp+500, BulletRegistry.AttackMode.Norm, false, false)
	await get_tree().create_timer(0.5).timeout
	_snap("02_recovery")
	paper.hp_component.Hp_loss(1000, BulletRegistry.AttackMode.Norm, false, false)
	await get_tree().create_timer(0.55).timeout
	for i in range(5):
		balloon.hp_component.Hp_loss(100, BulletRegistry.AttackMode.Norm, false, false)
	_label.text = "REVIVAL  /  PAPER RAGE  /  BALLOON GLIDE"
	await get_tree().create_timer(4.4).timeout
	_snap("03_stand")
	_clear_group()
	await get_tree().process_frame
	for row in range(4):
		_place(P.P004WallNut, row, 3)
	var pole := _spawn_variant(Z.Z048UrbanPole, 0, 5)
	var thrower := _spawn_variant(Z.Z048UrbanPole, 3, 8)
	var giant := _spawn_variant(Z.Z051UrbanGargantuar, 2, 4)
	_label.text = "CARBON POLE  /  BILLBOARD GARGANTUAR"
	await get_tree().create_timer(1.2).timeout
	thrower.hp_component.Hp_loss(ceili(thrower.hp_component.max_hp*0.5), BulletRegistry.AttackMode.Norm, false, false)
	await get_tree().create_timer(1.1).timeout
	_snap("04_pole_giant")
	# Feed the native health threshold; the production animation selects its throw.
	giant.hp_component.Hp_loss(roundi(giant.hp_component.max_hp * 0.35), BulletRegistry.AttackMode.Norm, false, false)
	await get_tree().create_timer(4.5).timeout
	_snap("05_giant")
	print("URBAN_RECORD_END ", Engine.get_frames_drawn())
	var file := FileAccess.open(_out.path_join("capture.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"start":_frame_start,"end":Engine.get_frames_drawn()}))
	file.close()
	get_tree().quit(0)

func _spawn_variant(kind: CharacterRegistry.ZombieType, row: int, col: int) -> Zombie000Base:
	var cell := _game.board.cell_at(Vector2i(row,col))
	var actor := _game.zombie_manager.create_skill_zombie(kind, row, cell.get_spawn_global_position().x)
	assert(is_instance_valid(actor))
	_group.append(actor)
	return actor

func _place(kind: CharacterRegistry.PlantType, row: int, col: int) -> void:
	var cell := _game.board.cell_at(Vector2i(row,col))
	if cell.living_plants().is_empty():
		cell.create_plant(kind,false,false,false,false,null,PlantCell.PlacementOrigin.LevelSetup)

func _clear_group() -> void:
	for actor: Zombie000Base in _game.zombie_manager.all_zombies_1d.duplicate():
		if is_instance_valid(actor):
			actor.queue_free()
	_group.clear()

func _snap(name: String) -> void:
	var frame := get_viewport().get_texture().get_image()
	if frame != null:
		frame.save_png(_out.path_join(name+".png"))
