## 隔离存档验证熔炉末波、清场触发、精英增援和乔的召唤上限。
extends Node
## 冒险地图正式使用的剧情进度键。
const Progress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
## 乔的召唤入口与资源清单。
const Summon = preload("res://scripts/character/zombie_boss/joe/joe_summon_combat.gd")

func _ready() -> void:
	get_tree().current_scene=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(100.0,true,false,true).timeout.connect(func():
		push_error("Furnace config test timeout")
		get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("furnace-config-test-user"))
	var nightmare: bool = "--nightmare" in OS.get_cmdline_user_args()
	var index: int = AdventureStageRegistry.JOHN_FURNACE
	Global.save_service.stop_autosave()
	var username: String = "furnace-config-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps[Progress.WONDERLAND_ARRIVAL] = true
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	AdventureStageCatalog.mark_cleared(state,&"wonderland.badlands",StagePhaseDefinition.Kind.NORMAL)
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
	var waves: ZombieWaveManager=manager.zombie_wave_manager
	waves.suspend_advancement(&"furnace_config_test")
	assert(battle.board.extent==Vector2i(4,11))
	assert(not battle.game_para.is_day and battle.game_para.is_day_sun and not battle.game_para.is_lawn_mover)
	var profile: WaveProfile=AdventureSession.get_active_wave_profile(battle.game_para)
	assert(profile!=null and profile.wave_count==50)
	var creator: ZombieWaveCreateManager=waves.zombie_wave_create_manager
	# The real final wave factory assigns tiers, equipment, lane registration and native resource caches.
	var final: Array[Zombie000Base]=await creator.create_curr_wave_all_zombies(49,true)
	var count: int=final.size() # 第 50 波包含本波固定生成的旗帜僵尸。
	assert(count==(17 if nightmare else 16))
	var giant_count: int=0
	var fifth_count: int=0
	var giant_rows: Dictionary={}
	for z: Zombie000Base in final:
		if z.zombie_type==24:
			giant_count+=1
			giant_rows[z.lane]=true
			assert(z.adventure_tier_id in [&"veteran",&"elite"] and z.hp_component.max_hp==(9000 if z.adventure_tier_id==&"elite" else 4500))
			if nightmare:assert(z.adventure_tier_id==&"elite")
		if z.adventure_tier_id==&"tier5":fifth_count+=1
		z.move_component.set_move_rate_source(get_instance_id(),0.0)
	assert(giant_count==(3 if nightmare else 2) and giant_rows.size()==giant_count and fifth_count==0)
	await get_tree().process_frame
	for z: Zombie000Base in final:
		if z.zombie_type==24:assert(z.hp_component.bonus_armor==(1000 if z.adventure_tier_id==&"elite" else 0))
	assert(manager.get_living_bosses().is_empty(),"Boss must not appear before final-wave clearance")
	print("PASS: %s final %d real zombies, bounded tier-2/3 giants, tier5=%d"%["nightmare" if nightmare else "normal",count,fifth_count])
	if not nightmare:
		get_tree().quit(0)
		return
	# Kill the real wave through the native health/retirement entry; runtime receives its natural-count signal.
	for z: Zombie000Base in final.duplicate():
		if is_instance_valid(z) and not z.is_death:z.retire_from_battle()
	var deadline: int=Time.get_ticks_msec()+35000
	while manager.get_living_bosses().size()!=2 and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	assert(manager.get_living_bosses().size()==2,"Natural final wave clear failed to activate the pair")
	var joe: ZB009Joe
	for boss: ZB000Base in manager.get_living_bosses():
		assert(boss.hp_component.max_hp==(140000 if boss is ZB009Joe else 160000))
		boss.get_node("FurnaceBossRuntime").set_process(false)
		if boss is ZB009Joe:joe=boss
	assert(is_instance_valid(joe))
	var support: Node=manager.get_node_or_null("FurnaceBossReinforcements")
	assert(support!=null)
	deadline=Time.get_ticks_msec()+35000
	while int(support.call("report").spawned)<4 and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	var report: Dictionary=support.call("report")
	assert(report.owners==2 and report.spawned>=4 and report.alive<=16 and report.catapults<=2 and report.alive_budget==16 and report.catapult_budget==2 and not report.resource_failed)
	var support_count: int=0
	for z: Zombie000Base in manager.all_zombies_1d:
		if not is_instance_valid(z) or z.is_death:continue
		assert(z.adventure_tier_id==&"elite" and not z.participates_natural_refresh)
		support_count+=1
	assert(support_count>=4)
	print("PASS: natural wave clearance -> 160000/140000 HP, one shared elite support controller, actual elite spawns=",support_count)
	# Check the actual Joe resource path and actual prepared actor in both phases without forcing a cinematic.
	var combat: Node=joe.get_node("JoeCombat")
	var first_paths: PackedStringArray=combat.resource_paths(&"summon")
	assert(first_paths==Summon.resource_paths())
	joe.phase_two_authority=true # Isolated test changes only the phase flag, not the summon implementation.
	assert(combat.resource_paths(&"summon")==Summon.resource_paths(&"tier4", battle))
	var scene: PackedScene=load(Summon.SCENE) as PackedScene
	var foot: Vector2=battle.board.cell_at(Vector2i(2,8)).get_spawn_global_position()
	var ctx: Dictionary={"summon_points":PackedVector2Array([foot])}
	var driver: Node2D=combat.create_summon(ctx,scene)
	assert(driver!=null)
	joe.add_child(driver)
	deadline=Time.get_ticks_msec()+10000
	while not driver.call("is_prepared") and Time.get_ticks_msec()<deadline:
		assert(driver.call("prepare_next")!=ResourceLoader.THREAD_LOAD_FAILED)
		await get_tree().process_frame
	assert(driver.call("is_prepared"))
	driver.call("land",0)
	await get_tree().process_frame
	var found: bool=false
	for z: Zombie000Base in manager.all_zombies_1d:
		if is_instance_valid(z) and z.zombie_type==24 and not z.is_death:
			assert(z.adventure_tier_id==&"tier4" and z.hp_component.max_hp==15000 and not z.participates_natural_refresh)
			found=true
	assert(found)
	print("PASS: Joe phase-two skill giant uses tier 4 art and 15000 HP")
	get_tree().quit(0)
