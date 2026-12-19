## Real isolated forest battle; actual wave factory, tier HP, encounter visibility and conversion.
extends Node

const MUSHROOM := CharacterRegistry.ZombieType.Z043Mushroom
const BODY := CharacterRegistry.ZombieType.Z044FungalBody

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(45.0,true,false,true).timeout.connect(func():
		push_error("Forest wave runtime timeout")
		get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("mushroom-forest-waves-test-user"))
	var nightmare: bool = "--nightmare" in OS.get_cmdline_user_args()
	Global.save_service.stop_autosave()
	var username: String = "mushroom-test-%s" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	AdventureStageCatalog.mark_cleared(state,&"wonderland.garden_airship",StagePhaseDefinition.Kind.NORMAL)
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot["uid"]))
	assert(Global.adventure_inventory.set_deck(selected))
	if nightmare:
		var stage: StageDefinition = AdventureStageCatalog.load_stage(AdventureStageRegistry.MUSHROOM_FOREST)
		var phase: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage,StagePhaseDefinition.Kind.NIGHTMARE)
		assert(AdventureSession._start_battle_attempt(AdventureStageRegistry.MUSHROOM_FOREST,stage,phase))
	else:
		assert(AdventureSession.enter_stage(AdventureStageRegistry.MUSHROOM_FOREST),AdventureSession.error_message)
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	var battle: MainGameManager = Global.main_game
	while battle.main_game_progress!=MainGameManager.E_MainGameProgress.CHOOSE_CARD or not battle.card_manager.is_norm_appeared:
		await get_tree().process_frame
	# First-time selection must not reveal the new species, while the real roster still contains it.
	assert(battle.game_para.zombie_refresh_types.has(43))
	for preview: Zombie000Base in battle.zombie_manager.zombie_show_in_start.show_zombies_array:
		assert(preview.zombie_type!=MUSHROOM)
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
	waves.suspend_advancement(&"forest_test")
	assert(battle.board.extent==Vector2i(6,11))
	var profile: WaveProfile = AdventureSession.get_active_wave_profile(battle.game_para)
	assert(profile != null and ZombieShowInStart.should_conceal_species(profile,43))
	var creator: ZombieWaveCreateManager = waves.zombie_wave_create_manager
	var before: Array[Zombie000Base] = await creator.create_curr_wave_all_zombies(8,false)
	assert(before.size()>=(4 if nightmare else 3) and before.size()<=(6 if nightmare else 4))
	for unit: Zombie000Base in before:
		assert(unit.zombie_type!=MUSHROOM and unit.zombie_type!=BODY)
		unit.retire_from_battle()
	await get_tree().process_frame
	var first: Array[Zombie000Base] = await creator.create_curr_wave_all_zombies(9,true)
	assert(first.size()==(12 if nightmare else 9),"First flag generated %d"%first.size())
	# The native creator reuses its returned array on the next call; snapshot the validated count.
	var first_count: int = first.size()
	var infected: Array[Zombie000Base] = []
	var second: int = 0
	var third: int = 0
	var lanes: Array[int] = []
	for unit: Zombie000Base in first:
		if unit.zombie_type==MUSHROOM:
			infected.append(unit)
			lanes.append(unit.lane+1)
			assert(unit.participates_natural_refresh)
			if unit.adventure_tier_id==&"veteran":
				second+=1
				assert(unit.hp_component.max_hp==2250)
			elif unit.adventure_tier_id==&"elite":
				third+=1
				assert(unit.hp_component.max_hp==4500)
	assert(infected.size()==(3 if nightmare else 2))
	assert(second==(3 if nightmare else 2) and third==0)
	assert(lanes==([1,3,5] if nightmare else [2,5]))
	assert(not ZombieShowInStart.should_conceal_species(profile,43),"First real spawn must record discovery")
	# Lethal hit on a real tier-bound mushroom creates the fixed 5000 HP body without natural-refresh membership.
	var victim: Zombie000Base = infected[0]
	var cell: PlantCell = battle.board.cell_at(Vector2i(victim.lane,4))
	victim.global_position.x = cell.get_spawn_global_position().x
	var foot: Vector2 = victim.global_position
	victim.hp_component.apply_unblocked_loss(99999)
	assert(manager.has_pending_fungal_rebirth())
	await get_tree().process_frame
	await get_tree().process_frame
	var converted: Zombie000Base
	for unit: Zombie000Base in manager.all_zombies_1d:
		if is_instance_valid(unit) and unit.zombie_type==BODY and unit.global_position.distance_to(foot)<2.0:
			converted=unit
			break
	assert(is_instance_valid(converted) and converted.hp_component.max_hp==5000)
	assert(not converted.participates_natural_refresh and not manager.has_pending_fungal_rebirth())
	for unit: Zombie000Base in first:
		if is_instance_valid(unit) and not unit.is_death:
			unit.retire_from_battle()
	converted.retire_from_battle()
	await get_tree().process_frame
	var final: Array[Zombie000Base] = await creator.create_curr_wave_all_zombies(profile.wave_count-1,true)
	assert(final.size()==(20 if nightmare else 16),"Final flag generated %d"%final.size())
	var final_mushroom: int = 0
	var final_elite: int = 0
	for unit: Zombie000Base in final:
		assert(unit.zombie_type!=BODY)
		if unit.zombie_type==MUSHROOM:
			final_mushroom+=1
			if unit.adventure_tier_id==&"elite":
				final_elite+=1
				assert(unit.hp_component.max_hp==4500)
			else:
				assert(unit.adventure_tier_id==&"veteran" and unit.hp_component.max_hp==2250)
	assert(final_mushroom==(5 if nightmare else 3) and final_elite==(2 if nightmare else 0))
	print("PASS: %s actual first flag %d (%d mushrooms), final flag %d (%d mushrooms, %d tier3), discovery and 5000 HP conversion"%["nightmare" if nightmare else "normal",first_count,infected.size(),final.size(),final_mushroom,final_elite])
	get_tree().quit(0)
