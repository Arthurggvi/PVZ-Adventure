## Isolated real scene test: health-driven speed, pulse, mutation, rebirth, cleanup and exact HP.
extends Node

const MUSHROOM := CharacterRegistry.ZombieType.Z043Mushroom
const BODY := CharacterRegistry.ZombieType.Z044FungalBody

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(45.0,true,false,true).timeout.connect(func():
		push_error("Mushroom test timeout")
		get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("mushroom-runtime-test"))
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
	assert(AdventureSession.enter_stage(AdventureStageRegistry.MUSHROOM_FOREST),AdventureSession.error_message)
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
	var center: PlantCell = battle.board.cell_at(Vector2i(2,4))
	assert(center!=null)
	var foot: Vector2 = center.get_spawn_global_position()
	var mushroom: Zombie000Base = manager.create_skill_zombie(MUSHROOM,center.combat_lane,foot.x)
	assert(mushroom!=null and mushroom.hp_component.max_hp==1500)
	assert(is_equal_approx(mushroom.move_component.ori_speed,40.0))
	mushroom.hp_component.Hp_loss(750,BulletRegistry.AttackMode.Norm,false,false)
	assert(is_equal_approx(mushroom.move_component.ori_speed,25.0))
	mushroom.hp_component.heal(300)
	assert(is_equal_approx(mushroom.move_component.ori_speed,31.0))
	var dead_at: Vector2 = mushroom.global_position
	mushroom.hp_component.apply_unblocked_loss(99999)
	assert(manager.has_pending_fungal_rebirth())
	await get_tree().process_frame
	await get_tree().process_frame
	var full: Zombie000Base = _find_body(manager,5000)
	assert(full!=null and not full.participates_natural_refresh and full.global_position.distance_to(dead_at)<1.0)
	assert(not full.move_component.is_enabling and not full.attack_component.is_enabling)
	assert(not manager.has_pending_fungal_rebirth())
	# Valid neighboring cells, exact body and no outside effects.
	var inside: PlantCell = battle.board.cell_at(Vector2i(2,3))
	var outside: PlantCell = battle.board.cell_at(Vector2i(2,8))
	assert(inside!=null and outside!=null)
	var plant: Plant000Base = inside.create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	var far_plant: Plant000Base = outside.create_plant(CharacterRegistry.PlantType.P004WallNut,false,false)
	assert(plant!=null and far_plant!=null)
	var start_hp: int = plant.hp_component.curr_hp
	var far_hp: int = far_plant.hp_component.curr_hp
	var friend: Zombie000Base = manager.create_skill_zombie(CharacterRegistry.ZombieType.Z001Norm,center.combat_lane,foot.x)
	var far_friend: Zombie000Base = manager.create_skill_zombie(CharacterRegistry.ZombieType.Z001Norm,center.combat_lane,outside.get_spawn_global_position().x)
	assert(friend!=null and far_friend!=null)
	friend.hp_component.apply_body_loss(100)
	far_friend.hp_component.apply_body_loss(100)
	var friend_hp: int = friend.hp_component.curr_hp
	var far_friend_hp: int = far_friend.hp_component.curr_hp
	full.call("_pulse")
	assert(start_hp-plant.hp_component.curr_hp==100)
	assert(far_plant.hp_component.curr_hp==far_hp)
	assert(friend.hp_component.curr_hp-friend_hp==roundi(float(friend.hp_component.max_hp)*0.05))
	assert(far_friend.hp_component.curr_hp==far_friend_hp and not far_friend.has_node("FungalMutation"))
	assert(friend.has_node("FungalMutation"))
	full.call("_pulse")
	assert(friend.get_node("FungalMutation")!=null)
	var friend_at: Vector2 = friend.global_position
	friend.hp_component.apply_unblocked_loss(99999)
	assert(manager.has_pending_fungal_rebirth())
	await get_tree().process_frame
	await get_tree().process_frame
	var weak: Zombie000Base = _find_body(manager,2000)
	assert(weak!=null and weak.global_position.distance_to(friend_at)<1.0)
	assert(not weak.participates_natural_refresh)
	var pulse_before: int = plant.hp_component.curr_hp
	weak.call("_pulse")
	assert(pulse_before-plant.hp_component.curr_hp==100)
	weak.hp_component.apply_unblocked_loss(99999)
	await get_tree().process_frame
	assert(_find_body(manager,2000)==null and not manager.has_pending_fungal_rebirth())
	var cleanup: Zombie000Base = manager.create_skill_zombie(MUSHROOM,center.combat_lane,foot.x)
	assert(cleanup!=null)
	cleanup.retire_from_battle()
	await get_tree().process_frame
	assert(not manager.has_pending_fungal_rebirth() and _find_body(manager,5000)==full)
	print("PASS: real mushroom 1500 HP / 40-25-31 speed, full 5000 and weak 2000, area 100, heal 5%, no recursive corpses or cleanup rebirth")
	get_tree().quit(0)

func _find_body(manager: ZombieManager, hp: int) -> Zombie000Base:
	for zombie: Zombie000Base in manager.all_zombies_1d:
		if is_instance_valid(zombie) and zombie.zombie_type==BODY and not zombie.is_death and zombie.hp_component.max_hp==hp:
			return zombie
	return null
