## 真实战斗演示，独立存档；只加速旗帜信号，不改正式波次。
extends Node

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(120.0,true,false,true).timeout.connect(func():
		push_error("John review timeout")
		get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("furnace-review"))
	var nightmare := "--nightmare" in OS.get_cmdline_user_args()
	Global.save_service.stop_autosave()
	var username := "furnace-review-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	if "--low" in OS.get_cmdline_user_args():
		Global.config_service.optional_rendering_disabled = true
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	AdventureStageCatalog.mark_cleared(state,&"wonderland.frozen_tundra",StagePhaseDefinition.Kind.NORMAL)
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot["uid"]))
	assert(Global.adventure_inventory.set_deck(selected))
	var index := AdventureStageRegistry.JOHN_FURNACE
	var stage: StageDefinition = AdventureStageCatalog.load_stage(index)
	var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage,StagePhaseDefinition.Kind.NIGHTMARE if nightmare else StagePhaseDefinition.Kind.NORMAL)
	assert(AdventureSession._start_battle_attempt(index,stage,phase))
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
	waves.suspend_advancement(&"furnace_review")
	assert(battle.board.extent == Vector2i(4,11))
	var species: Array[CharacterRegistry.PlantType] = [CharacterRegistry.PlantType.P001PeaShooterSingle,CharacterRegistry.PlantType.P002SunFlower,CharacterRegistry.PlantType.P004WallNut,CharacterRegistry.PlantType.P001PeaShooterSingle]
	for row in range(4):
		for col in [1,3]:
			var cell: PlantCell = battle.board.cell_at(Vector2i(row,col))
			assert(is_instance_valid(cell.create_plant(species[row],false,false)))
	await get_tree().create_timer(.35).timeout
	print("JOHN_BASELINE ",Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)," ",Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
	var scene: PackedScene = Global.character_registry.get_zombie_boss_info(CharacterRegistry.ZombieBossType.ZB008John,CharacterRegistry.ZombieBossInfoAttribute.BossScenes)
	assert(scene!=null)
	var john=scene.instantiate()
	var feet:Vector2=battle.board.cell_at(Vector2i(3,8)).get_spawn_global_position()
	manager.zombie_boss_root.add_child(john)
	john.global_position=feet
	john.z_index=15
	await get_tree().process_frame
	var director= battle.get_node("FurnaceDirector") # 必须进入实际熔炉光场，而非测试替代场景。
	for i in range(3):await get_tree().process_frame
	print("JOHN_BIND_CHECK ",director._john_visual_owner," expected=",john.presentation.get_instance_id()," link=",john.presentation._furnace._director," source=",john.presentation._furnace._source_id," game_ancestor=",battle.is_ancestor_of(john.presentation))
	assert(director._john_visual_owner==john.presentation.get_instance_id())
	print("JOHN_LIGHT_BOUND disk=",director.john_disk_texture().get_size()," feet=",director._renderer._composite.get_shader_parameter("john_feet"))
	print("JOHN_CAPTURE_BEGIN ",Engine.get_frames_drawn()," ",john.boss_display_name," feet=",john.global_position," screen=",john.get_global_transform_with_canvas().origin)
	john.presentation.action_cue.connect(func(cue):
		var expected:=9.7 if cue==&"stomp_impact" else 15.9 # 起手 + 新蓄力 + 原速冲击。
		assert(absf(john.presentation.elapsed-expected)<.055)
		print("JOHN_CUE ",cue," frame=",Engine.get_frames_drawn()," elapsed=",john.presentation.elapsed))
	var focus:bool="--focus" in OS.get_cmdline_user_args() # 短片保留完整两个技能。
	var stomp_at:=3.0 if focus else 27.0
	var stellar_at:=19.2 if focus else 43.2
	var end_at:=43.4 if focus else 67.4
	var total:=0.0
	var stage_index:=0
	var next_report:=0.0
	var texture_peak:=0.0
	var video_peak:=0.0
	while total<end_at:
		await get_tree().process_frame
		total+=get_process_delta_time()
		if stage_index==0 and total>=stomp_at:
			assert(john.play_action(&"stomp"));stage_index=1
		elif stage_index==1 and total>=stellar_at:
			assert(john.play_action(&"stellar"));stage_index=2
		texture_peak=maxf(texture_peak,Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
		video_peak=maxf(video_peak,Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
		if total>=next_report:
			print("JOHN_SAMPLE ",total," ",john.presentation.action," texture=",Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)," video=",Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
			next_report+=1.0
	assert(stage_index==2 and john.presentation.action==&"idle")
	print("JOHN_CAPTURE_END ",Engine.get_frames_drawn()," texture_peak=",texture_peak," video_peak=",video_peak)
	john.queue_free()
	for i in range(10):await get_tree().process_frame
	assert(director._john_visual_owner==0 and float(director._renderer._composite.get_shader_parameter("john_contact"))==0.)
	print("JOHN_LIGHT_CLEANUP_OK")
	print("JOHN_CLEANUP ",Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)," ",Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	get_tree().quit(0)
