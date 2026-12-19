## Real isolated battles: native ice-road selection/fallback and day/night effects.
extends Node

func _ready() -> void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(45.0,true,false,true).timeout.connect(func():
		push_error("Tundra test timeout")
		get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("tundra-runtime-test-user"))
	if "--geometry-only" in OS.get_cmdline_user_args():
		await _run_geometry_preview()
		return
	var nightmare: bool = "--nightmare" in OS.get_cmdline_user_args()
	var forest: bool = "--forest" in OS.get_cmdline_user_args()
	var index: int = AdventureStageRegistry.MUSHROOM_FOREST if forest else AdventureStageRegistry.FROZEN_TUNDRA
	Global.save_service.stop_autosave()
	var username: String = "tundra-test-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	AdventureStageCatalog.mark_cleared(state,&"wonderland.garden_airship",StagePhaseDefinition.Kind.NORMAL)
	AdventureStageCatalog.mark_cleared(state,&"wonderland.abandoned_school",StagePhaseDefinition.Kind.NORMAL)
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot["uid"]))
	assert(Global.adventure_inventory.set_deck(selected))
	if nightmare:
		var stage: StageDefinition = AdventureStageCatalog.load_stage(index)
		var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage,StagePhaseDefinition.Kind.NIGHTMARE)
		assert(AdventureSession._start_battle_attempt(index,stage,phase))
	else:
		assert(AdventureSession.enter_stage(index),AdventureSession.error_message)
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	var battle: MainGameManager = Global.main_game
	while battle.main_game_progress!=MainGameManager.E_MainGameProgress.CHOOSE_CARD or not battle.card_manager.is_norm_appeared:
		await get_tree().process_frame
	var chooser: CardSlotNorm = battle.card_manager.card_slot_norm
	for uid: String in state.selected_card_uids:
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(uid)
		assert(candidate!=null)
		candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	while battle.main_game_progress!=MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	var manager: ZombieManager = battle.zombie_manager
	var waves: ZombieWaveManager = manager.zombie_wave_manager
	waves.suspend_advancement(&"tundra_test")
	assert(battle.game_para.is_day==not forest and battle.game_para.is_day_sun==not forest)
	assert(battle.day_suns_manager.production_timer.is_stopped()==forest)
	var cell: PlantCell = battle.board.cell_at(Vector2i(2,4))
	assert(cell!=null)
	var mushroom: Plant000Base = cell.create_plant(CharacterRegistry.PlantType.P009PuffShroom,false,false)
	assert(is_instance_valid(mushroom) and mushroom.is_sleep_in_day)
	await get_tree().process_frame
	assert(mushroom.sleep_component.is_sleep_environment()==not forest)
	assert(mushroom.is_sleeping==not forest)
	if forest:
		print("PASS: Mushroom Forest actual %s night, no sky-sun timer, puff-shroom awake"%["nightmare" if nightmare else "normal"])
		get_tree().quit(0)
		return
	assert(battle.board.extent==Vector2i(5,11))
	_assert_art_alignment(battle)
	var creator: ZombieWaveCreateManager = waves.zombie_wave_create_manager
	var profile: WaveProfile = AdventureSession.get_active_wave_profile(battle.game_para)
	assert(profile!=null and profile.wave_count==(40 if nightmare else 30))
	for roads: Array in manager.all_ice_roads:
		assert(roads.is_empty(),"Snow rails must not be preexisting ice roads")
	# No prior ice. Each planned sled becomes exactly four same-tier ordinary zombies.
	var first: Array[Zombie000Base] = await creator.create_curr_wave_all_zombies(9,true)
	var first_count: int = first.size()
	var first_cars: int = 0
	var first_walkers: int = 0
	var cars_by_lane: Dictionary = {}
	for unit: Zombie000Base in first:
		assert(unit.zombie_type!=CharacterRegistry.ZombieType.Z014Bobsled)
		assert(unit.adventure_tier_id in [&"veteran",&"elite"] if nightmare else unit.adventure_tier_id==&"veteran")
		if unit is Zombie013Zamboni:
			first_cars+=1
			cars_by_lane[unit.lane]=cars_by_lane.get(unit.lane,0)+1
			# Place the actual living car inside the board and let its own update extend its own ice road.
			var car_cell: PlantCell = battle.board.cell_at(Vector2i(unit.lane,5))
			unit.global_position.x=car_cell.get_spawn_global_position().x
		elif unit.zombie_type==CharacterRegistry.ZombieType.Z001Norm:
			first_walkers+=1
	assert(first_count==(18 if nightmare else 16) and first_cars==5)
	assert(first_walkers==(10 if nightmare else 9) and cars_by_lane.size()==5)
	for frame: int in range(4):
		await get_tree().process_frame
	for roads: Array in manager.all_ice_roads:
		assert(roads.any(func(road: IceRoad) -> bool: return road.has_board_ice()),"Every flag lane must get actual car ice")
	# Retire first wave safely; native ice persists after its owner's departure.
	for unit: Zombie000Base in first:
		if is_instance_valid(unit) and not unit.is_death:unit.retire_from_battle()
	await get_tree().process_frame
	var final: Array[Zombie000Base] = await creator.create_curr_wave_all_zombies(profile.wave_count-1,true)
	var final_count: int = final.size()
	var final_cars: int = 0
	var sleds: Array[Zombie014Bobsled] = []
	var final_lanes: Dictionary = {}
	for unit: Zombie000Base in final:
		if unit is Zombie013Zamboni:
			final_cars+=1
			final_lanes[unit.lane]=final_lanes.get(unit.lane,0)+1
		elif unit is Zombie014Bobsled:
			sleds.append(unit)
			assert(manager.all_ice_roads[unit.lane].any(func(road: IceRoad) -> bool: return road.has_board_ice()))
	assert(final_count==(23 if nightmare else 21) and final_cars==5)
	assert(sleds.size()==4)
	for lane: int in range(5):
		assert(final_lanes.get(lane,0)==1)
	# Break one real sled's armor and observe four distinct living passengers of the same tier.
	var sled: Zombie014Bobsled=sleds[0]
	var tier: StringName=sled.adventure_tier_id
	var hp: HpComponentZombie=sled.hp_component as HpComponentZombie
	hp.apply_unblocked_loss(hp.curr_hp_armor1,BulletRegistry.AttackMode.Real,true,false)
	for frame: int in range(12):
		await get_tree().process_frame
	var crew: int=0
	for unit: Zombie000Base in manager.all_zombies_1d:
		if is_instance_valid(unit) and unit.zombie_type==CharacterRegistry.ZombieType.Z1001BobsledSingle and not unit.is_death:
			assert(unit.adventure_tier_id==tier)
			crew+=1
	assert(crew==4,"Actual sled crew count: %d"%crew)
	print("PASS: %s first flag no-ice %d, final flag on real ice %d (%d cars, %d sleds), four same-tier crew; daytime sun and sleeping mushrooms"%["nightmare" if nightmare else "normal",first_count,final_count,final_cars,sleds.size()])
	get_tree().quit(0)


## Read-only direct preview also runs when another game instance holds the save writer gate.
func _run_geometry_preview() -> void:
	Global.save_service.stop_autosave()
	var scene := load("res://scenes/adventure/frozen_tundra_battle.tscn") as PackedScene
	var battle := scene.instantiate() as MainGameManager
	get_tree().root.add_child(battle)
	for frame: int in range(3):
		await get_tree().process_frame
	assert(battle.board.configured and battle.board.extent == Vector2i(5,11))
	_assert_art_alignment(battle)
	battle.queue_free()
	await get_tree().process_frame
	get_tree().quit(0)


## Golden source-pixel seams measured on the 1600x800 frozen tundra art.
## Independent of the board resource: catches old equal-width geometry and canvas drift.
func _assert_art_alignment(battle: MainGameManager) -> void:
	var ys: Array[int] = [205, 300, 398, 498, 597, 723]
	var xs: Array = [
		[290,410,508,630,728,842,940,1034,1099,1164,1288,1396],
		[272,398,501,620,726,845,942,1027,1102,1177,1300,1411],
		[254,387,495,613,719,846,949,1020,1105,1190,1316,1427],
		[236,377,491,606,716,838,944,1013,1108,1203,1330,1443],
		[218,359,480,600,719,836,951,1006,1111,1216,1334,1460],
		[199,350,477,602,722,834,957,999,1116,1233,1350,1478],
	]
	var art := battle.get_node("CanvasLayerBG/BoardArt") as Sprite2D
	assert(art.texture.get_size() == Vector2(1600,800) and not art.centered)
	# Both canvas transforms are live, including the active battle camera.
	var source_to_world: Transform2D = battle.get_canvas_transform().affine_inverse() * art.get_global_transform_with_canvas()
	var samples: int = 0
	for row: int in range(5):
		for column: int in range(11):
			var cell: PlantCell = battle.board.cell_at(Vector2i(row,column))
			assert(cell != null and cell.combat_lane == row)
			assert(cell.is_terrain_planting_allowed() == (column != 7 and column != 8))
			var corners := PackedVector2Array([Vector2(xs[row][column],ys[row]),Vector2(xs[row][column+1],ys[row]),Vector2(xs[row+1][column+1],ys[row+1]),Vector2(xs[row+1][column],ys[row+1])])
			var polygon: PackedVector2Array = cell.board_definition.hit_polygon
			assert(polygon.size() == corners.size())
			for index: int in range(4):
				assert((cell.get_global_transform() * polygon[index]).distance_to(source_to_world * corners[index]) < 0.02, "Art corner mismatch: %s" % cell.cell_id)
			for v: float in [0.2,0.5,0.8]:
				var left: Vector2 = corners[0].lerp(corners[3],v)
				var right: Vector2 = corners[1].lerp(corners[2],v)
				for u: float in [0.15,0.5,0.85]:
					var point: Vector2 = source_to_world * left.lerp(right,u)
					assert(battle.board.pick_cell(point) == cell, "Art pick mismatch: %s" % cell.cell_id)
					assert(cell.contains_world_point(point))
					samples += 1
			var foot: Vector2 = cell.get_spawn_global_position()
			assert(cell.contains_world_point(foot))
			assert(battle.board.cell_at_ground_point(foot,row) == cell)
			assert(foot.distance_to(cell.get_slot_anchor_global_position(CharacterRegistry.PlacePlantInCell.Norm)) < 0.02)
			var lane: BoardLaneDefinition = battle.board.lanes[row]
			assert(absf(battle.to_local(foot).y-lane.spawn_position.y)<0.02)
			assert(absf(lane.mower_position.y-lane.spawn_position.y)<0.02)
	print("PASS: tundra artwork projection, 220 corners, %d pick samples, 55 feet, 10 blocked rail cells" % samples)
