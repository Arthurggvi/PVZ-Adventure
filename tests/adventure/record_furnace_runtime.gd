## 真实战斗演示，独立存档；只加速旗帜信号，不改正式波次。
extends Node

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(50.0,true,false,true).timeout.connect(func():
		push_error("Furnace review timeout")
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
	var renderer = battle.get_node("CanvasLayerBG/BoardArt")
	var victims: Array[Zombie000Base] = [] # 真实死亡演出目标。
	var species: Array[CharacterRegistry.PlantType] = [CharacterRegistry.PlantType.P001PeaShooterSingle,CharacterRegistry.PlantType.P002SunFlower,CharacterRegistry.PlantType.P004WallNut,CharacterRegistry.PlantType.P001PeaShooterSingle]
	var enemies: Array[CharacterRegistry.ZombieType] = [CharacterRegistry.ZombieType.Z005Bucket,CharacterRegistry.ZombieType.Z001Norm,CharacterRegistry.ZombieType.Z024Gargantuar,CharacterRegistry.ZombieType.Z013Zamboni]
	for row in range(4): # 不同材质、不同景深的正式战斗单位。
		for col in [1,3]:
			var cell: PlantCell = battle.board.cell_at(Vector2i(row,col))
			assert(is_instance_valid(cell.create_plant(species[row],false,false)))
		var spawn_cell: PlantCell = battle.board.cell_at(Vector2i(row,4 if row==2 else 8))
		var unit = manager.create_skill_zombie(enemies[row],row,spawn_cell.get_spawn_global_position().x)
		assert(is_instance_valid(unit))
		var victim = manager.create_skill_zombie(CharacterRegistry.ZombieType.Z001Norm,row,battle.board.cell_at(Vector2i(row,6)).get_spawn_global_position().x)
		if is_instance_valid(victim):
			victims.append(victim)
	await get_tree().create_timer(.35).timeout
	# 开始记录前重置表演时钟，仍由原生关卡导演渲染。
	var director = battle.get_node("FurnaceDirector")
	director._elapsed = 0.0
	director._event_at = 2.9
	director._hit = false
	renderer.reset_clock()
	await get_tree().process_frame
	var audit := "--audio-audit" in OS.get_cmdline_user_args() # 仅显式混音验收时录制独立声部。
	var records: Dictionary = {} # 总线身份映射到验收录音效果。
	var audio_bus: StringName = director._audio._bus # 本局临时环境总线。
	var music_idx := AudioServer.get_bus_index(&"BGM") # 实际音乐总线。
	var effects_before := AudioServer.get_bus_effect_count(music_idx)-1 # 排除本局临时音乐衰减效果。
	var bus_count_before := AudioServer.bus_count-1 # 排除本局环境总线。
	var levels_before := Vector2(AudioServer.get_bus_volume_db(music_idx),AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"SFX"))) # 玩家音量不得变动。
	if audit:
		for bus in [&"BGM",audio_bus]:
			var bus_idx := AudioServer.get_bus_index(bus) # 在真实音频链增益效果之后录制。
			var rec := AudioEffectRecord.new() # 验收专用录音，不纳入正式场景。
			AudioServer.add_bus_effect(bus_idx,rec)
			rec.set_recording_active(true)
			records[bus] = rec
		print("AUDIO_AUDIT sliders=",levels_before," bus_send=",AudioServer.get_bus_send(AudioServer.get_bus_index(audio_bus))," bgm=",SoundManager.bgm_play.stream.resource_path if SoundManager.bgm_play.stream else "none")
	print("FURNACE_CAPTURE_BEGIN ", Engine.get_frames_drawn())
	var marks: Array[int] = phase.wave_profile.flag_wave_numbers()
	var elapsed := 0.0
	var next_flag := 0
	var frames := 0
	var ms := Time.get_ticks_msec()
	var duration := 13.0 if nightmare else 9.0
	var did_death := false # 单次真实致死。
	var did_cherry := false # 原生樱桃引信。
	var did_ice := false # 原生寒冰引信。
	while elapsed < duration:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		frames += 1
		if not did_death and elapsed>2.45:
			did_death = true
			for i in [0,1]:
				if i<victims.size() and is_instance_valid(victims[i]) and not victims[i].is_death:
					victims[i].be_attack_to_death(false)
		if not did_cherry and elapsed>4.0:
			did_cherry = true
			battle.board.cell_at(Vector2i(0,7)).create_plant(CharacterRegistry.PlantType.P003CherryBomb,false,false)
		if not did_ice and elapsed>6.0:
			did_ice = true
			var ice: Plant000Base = battle.board.cell_at(Vector2i(1,4)).create_plant(CharacterRegistry.PlantType.P015IceShroom,false,false)
			if is_instance_valid(ice):
				await get_tree().create_timer(.35).timeout
				if is_instance_valid(ice) and not ice.is_death:
					ice.sleep_component.wake_permanently()
					ice.bomb_component.bomb_once()
		if nightmare and next_flag < marks.size() and elapsed >= 0.7+next_flag*2.0:
			waves.adventure_wave_started.emit(marks[next_flag])
			next_flag += 1
	print("FURNACE_CAPTURE_END ",Engine.get_frames_drawn()," target_bytes=",renderer.target_bytes()," frame_count=",frames," wall_ms=",Time.get_ticks_msec()-ms," render_memory=",Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)," texture_memory=",Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
	print("PASS: actual battle, 4x11, native units, actual effect director, flags=",next_flag)
	print("ACTOR_LINKS installed=",director._actors.installed_count," falls=",director._fall.captured," contacts=",director._contact.emitted," types=",director._contact.counts," ember_hits=",director._embers.hits)
	assert(director._actors.installed_count>0 and director._fall.captured>0 and director._contact.counts[0]>0 and director._contact.counts[1]>0 and director._contact.counts[2]>0)
	if audit:
		for bus in records:
			var rec: AudioEffectRecord = records[bus] # 停止并输出真实声部。
			rec.set_recording_active(false)
			var wav := rec.get_recording() # 原始PCM供相对响度分析。
			assert(wav!=null and wav.data.size()>0)
			var name := "music" if bus==&"BGM" else "environment" # 不覆盖其他验收文件。
			var dest := ProjectSettings.globalize_path("user://furnace_audio_"+name+".wav")
			assert(wav.save_to_wav(dest)==OK)
			print("AUDIO_STEM ",name," ",dest," bytes=",wav.data.size())
			var idx := AudioServer.get_bus_index(bus) # 仅删除本次验收效果。
			AudioServer.remove_bus_effect(idx,AudioServer.get_bus_effect_count(idx)-1)
		records.clear()
	# Movie Maker uses fixed simulation time; do not treat capture throughput as device FPS.
	var memory_before := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	get_tree().paused = true
	for i in range(12):
		await get_tree().process_frame
	print("PAUSED memory_before=",memory_before," memory_after=",Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)," disk_update=",renderer._disk.render_target_update_mode," deposit_update=",renderer._deposit.render_target_update_mode)
	get_tree().paused = false
	battle.queue_free()
	for i in range(6):
		await get_tree().process_frame
	assert(AudioServer.get_bus_index(audio_bus)==-1 and AudioServer.bus_count==bus_count_before)
	assert(AudioServer.get_bus_effect_count(music_idx)==effects_before)
	assert(Vector2(AudioServer.get_bus_volume_db(music_idx),AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"SFX"))).is_equal_approx(levels_before))
	print("AUDIO_SCOPE PASS: scene bus removed; music effects restored; sliders unchanged")
	get_tree().quit(0)
