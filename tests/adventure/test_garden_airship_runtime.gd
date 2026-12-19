## Real isolated battle: use the canonical stage entry and the production wave/event factories.
extends Node

## 飞艇开放依赖的地图剧情记录，使用正式档案键。
const Progress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(35.0, true, false, true).timeout.connect(func():
		push_error("Garden airship runtime timeout")
		get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("airship-runtime-test"))
	Global.save_service.stop_autosave()
	var username: String = "airship-test-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps[Progress.EDGAR_ESCAPE] = true
	state.tutorial_steps[Progress.WONDERLAND_ARRIVAL] = true
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	AdventureStageCatalog.mark_cleared(state, &"wonderland.resting_plain", StagePhaseDefinition.Kind.NORMAL)
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot["uid"]))
	assert(Global.adventure_inventory.set_deck(selected))
	assert(AdventureSession.enter_stage(AdventureStageRegistry.GARDEN_AIRSHIP), AdventureSession.error_message)
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	var battle: MainGameManager = Global.main_game
	while battle.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not battle.card_manager.is_norm_appeared:
		await get_tree().process_frame
	var chooser: CardSlotNorm = battle.card_manager.card_slot_norm
	for uid: String in state.selected_card_uids:
		var candidate: CardCandidateContainer = chooser.card_slot_candidate.get_adventure_candidate(uid)
		assert(candidate != null)
		candidate.card._on_button_pressed()
	chooser._on_texture_button_pressed()
	while battle.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	var manager: ZombieManager = battle.zombie_manager
	var waves: ZombieWaveManager = manager.zombie_wave_manager
	assert(battle.adventure_runtime != null and manager.is_game_running())
	assert(battle.board.extent == Vector2i(5, 17))
	# Keep all explicit stage species in the preview roster, not the legacy random pool.
	var species: Array[int] = [34, 38, 39, 40, 41, 42]
	for kind: int in species:
		assert(battle.game_para.zombie_refresh_types.has(kind))
		assert(not battle.game_para.whitelist_refresh_zombie_types.has(kind))
	# Exercise the real event signal without replaying 20 waves.
	waves.adventure_wave_started.emit(20)
	var stations: Array[Zombie000Base] = []
	for unit: Zombie000Base in manager.all_zombies_1d:
		if unit.zombie_type == CharacterRegistry.ZombieType.Z040TransportAirship:
			stations.append(unit)
	assert(stations.size() == 4, "Expected four registered transports, got %d" % stations.size())
	var expected: Array[Vector2i] = [Vector2i(4, 11), Vector2i(0, 11), Vector2i(4, 6), Vector2i(0, 6)]
	for unit: Zombie000Base in stations:
		assert(unit.adventure_tier_id == &"veteran" and not unit.participates_natural_refresh)
		var matched := false
		for station: Vector2i in expected:
			if station.x != unit.lane:
				continue
			for cell: PlantCell in battle.board.cells():
				if cell.row_col.y == station.y and is_equal_approx(cell.get_global_rect().get_center().x, unit.global_position.x):
					matched = true
					expected.erase(station)
					break
			if matched:
				break
		assert(matched, "Station X/lane mismatch")
	assert(expected.is_empty())
	waves.adventure_wave_started.emit(20)
	var repeat_count: int = 0
	for unit: Zombie000Base in manager.all_zombies_1d:
		if unit.zombie_type == CharacterRegistry.ZombieType.Z040TransportAirship:
			repeat_count += 1
	assert(repeat_count == 4, "Air raid must fire once")
	# 飞艇主线在原生等阶和火箭头盔结算后保留七成血量。
	var creator: ZombieWaveCreateManager = waves.zombie_wave_create_manager
	var plan: Array[Zombie000Base] = await creator.create_curr_wave_all_zombies(0, false)
	assert(plan.size() >= 2 and plan.size() <= 3)
	var rockets: int = 0
	for unit: Zombie000Base in plan:
		assert(unit.participates_natural_refresh and unit.adventure_tier_id in [&"veteran", &"elite"])
		if unit is Zombie042RocketZombie:
			rockets += 1
			var factor: float = AdventureZombieTierCatalog.get_tier(unit.adventure_tier_id).hp # 本体与头盔共用当前等阶倍率。
			assert(unit.hp_component.max_hp == roundi(roundi(810 * factor) * 0.7))
			var armor: int = [0, 370, 1100][unit.spawn_armor] # 裸头、路障和铁桶各自的一阶防具血量。
			assert(unit.hp_component.max_hp_armor1 == roundi(roundi(armor * factor) * 0.7))
	print("PASS: actual 4-station raid, one-shot guard, %d real wave zombies (%d rockets)" % [plan.size(), rockets])
	# Validate the mixed-formation big wave with the same actual spawn factory.
	var big_wave: Array[Zombie000Base] = await creator.create_curr_wave_all_zombies(9, true)
	var counts: Dictionary = {}
	for unit: Zombie000Base in big_wave:
		counts[unit.zombie_type] = counts.get(unit.zombie_type, 0) + 1
	assert(big_wave.size() == 8, "Actual wave 10 did not spawn all 8 units: %s" % str(counts))
	assert(counts.get(39, 0) == 1 and counts.get(38, 0) == 1 and counts.get(40, 0) == 0, str(counts))
	print("PASS: actual normal wave 10, 8 units with turret and arbiter formation")
	get_tree().quit(0)
