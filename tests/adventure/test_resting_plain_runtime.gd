## 真实战场验收：隔离档案；普通走正式入口，噩梦直接建立测试阶段，避免重刷全部普通波次。
extends Node

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(40.0,true,false,true).timeout.connect(func():
		push_error("Resting Plain runtime timeout")
		get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("resting-plain-runtime-user"))
	var nightmare: bool = "--nightmare" in OS.get_cmdline_user_args()
	Global.save_service.stop_autosave()
	var username: String = "plain-test-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	AdventureStageCatalog.mark_cleared(state, &"wonderland.snow_mountains", StagePhaseDefinition.Kind.NORMAL)
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot["uid"]))
	assert(Global.adventure_inventory.set_deck(selected))
	if nightmare:
		var stage: StageDefinition = AdventureStageCatalog.load_stage(AdventureStageRegistry.RESTING_PLAIN)
		var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NIGHTMARE)
		assert(AdventureSession._start_battle_attempt(AdventureStageRegistry.RESTING_PLAIN, stage, phase))
	else:
		assert(AdventureSession.enter_stage(AdventureStageRegistry.RESTING_PLAIN), AdventureSession.error_message)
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
	assert(battle.board.extent == Vector2i(5,10))
	assert(not battle.game_para.zombie_refresh_types.has(21) and battle.game_para.zombie_refresh_types.has(22) == nightmare)
	assert(not manager.is_bungi)
	# 空场无有效目标，旗帜事件不会凭空生成蹦极。
	waves.adventure_wave_started.emit(10)
	assert(_bungees(manager).is_empty())
	for lane: int in range(5):
		var cell: PlantCell = battle.board.cell_at(Vector2i(lane,1))
		assert(is_instance_valid(cell) and is_instance_valid(cell.create_plant(CharacterRegistry.PlantType.P002SunFlower,false,false)))
	# 实际末旗编队经原有自然生成工厂登记，不跳过入树过程。
	var final_wave: int = 40 if nightmare else 30
	var creator: ZombieWaveCreateManager = waves.zombie_wave_create_manager
	var units: Array[Zombie000Base] = await creator.create_curr_wave_all_zombies(final_wave-1,true)
	var counts: Dictionary = {}
	for unit: Zombie000Base in units:
		assert(unit.participates_natural_refresh)
		counts[unit.zombie_type] = counts.get(unit.zombie_type,0)+1
	var expected: Dictionary = {1:12,6:18,5:4,7:4,22:2} if nightmare else {1:12,6:16,5:4,7:4}
	assert(counts == expected, "Actual final flag: " + str(counts))
	var natural_before: int = manager.get_natural_wave_count(final_wave-1)
	waves.adventure_wave_started.emit(final_wave)
	# Even with valid plant targets, every flag must leave bungee events disabled.
	for wave: int in ([10,20,30,40] if nightmare else [10,20,30]):
		waves.adventure_wave_started.emit(wave)
		assert(_bungees(manager).is_empty())
	assert(manager.get_natural_wave_count(final_wave-1) == natural_before)
	print("PASS: %s final wave %d natural, no bungees; refresh counts preserved" % ["nightmare" if nightmare else "normal", units.size()])
	get_tree().quit(0)

func _bungees(manager: ZombieManager) -> Array[Zombie021Bungi]:
	var result: Array[Zombie021Bungi] = []
	for unit: Zombie000Base in manager.all_zombies_1d:
		if is_instance_valid(unit) and unit is Zombie021Bungi and not unit.is_death:
			result.append(unit)
	return result
