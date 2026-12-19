## 以隔离的清场边界驱动真实续战事务；不修改正式关卡文件，不假称完整波次实战。
extends Node

## 在隔离草坪首胜中操作现有剧情面板，等待对应持久收据。
const FirstVictory := preload("res://tests/support/lawn_first_victory.gd")

func _ready() -> void:
	get_tree().current_scene = null
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r2-phase-handoff"))
	Global.save_service.stop_autosave()
	seed(20261201)
	var username := "r2-phase"
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var no_key := OS.get_cmdline_user_args().has("--no-key") # 首胜前的钥匙库存决定是否出现续战确认。
	var decline := OS.get_cmdline_user_args().has("--decline") # 玩家拒绝时保留库存与普通阶段奖励。
	var key_count := 0 if no_key else 2 # 两把钥匙才能在重复提交时实际暴露二次扣款。
	if key_count > 0:
		assert(Global.adventure_inventory.add_item("lawn_nightmare_key", key_count))
	assert(get_tree().change_scene_to_file(AdventureSession.MAP_SCENE) == OK)
	assert(await _wait_scene(AdventureSession.MAP_SCENE))
	var transition: Node = get_tree().current_scene.get_node("SceneTransition")
	assert(AdventureSession.enter_stage(1, StagePhaseDefinition.Kind.NORMAL, transition))
	assert(await _wait_scene(Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.MainGameFront]))
	var game: MainGameManager = Global.main_game
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and (game.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not game.card_manager.is_norm_appeared):
		await get_tree().process_frame
	assert(game.main_game_progress == MainGameManager.E_MainGameProgress.CHOOSE_CARD)
	var chooser: CardSlotNorm = game.card_manager.card_slot_norm
	chooser._on_re_card_button_pressed()
	chooser._on_texture_button_pressed()
	deadline = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	assert(game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME)
	assert(chooser.card_slot_candidate.get_all_candidates().is_empty())
	var first_card: Card = chooser.card_slot_battle.curr_cards[0]
	var roots = Global.character_registry._battle_scope
	var retired: String = CharacterRegistry.ZombieInfo[7][CharacterRegistry.ZombieInfoAttribute.ZombieScenes]
	# 构造旧阶段独占铁门僵尸根；正式下一阶段名单不含铁门。
	AdventureSession.active_phase.wave_profile.bands[0].zombie_weights[7] = 1
	Global.character_registry.retain_prepared_battle(game, [load(retired)])
	assert(roots._resources.has(retired))
	# 注入清场边界，而非跳过奖励/钥匙/续战接口。
	var waves: ZombieWaveManager = game.zombie_manager.zombie_wave_manager
	waves.stop_wave_refresh()
	assert(game.zombie_manager.curr_zombie_num == 0)
	waves.curr_wave = waves.max_wave - 1
	game.zombie_manager.is_end_wave = true
	assert(AdventureSession.can_accept_victory())
	game.adventure_continuation.complete_checkpoint(Vector2.ZERO)
	assert(await FirstVictory.read_home_opening(game.adventure_continuation), "首次通关的家园对白和赠礼应在续战前完成")
	if not no_key:
		deadline = Time.get_ticks_msec() + 12000
		while Time.get_ticks_msec() < deadline and not is_instance_valid(game.adventure_continuation.dialog):
			await get_tree().process_frame
		assert(is_instance_valid(game.adventure_continuation.dialog))
		assert(Global.adventure_inventory.get_item_count("lawn_nightmare_key") == key_count)
		if decline:
			game.adventure_continuation.dialog.dismiss()
		else:
			var button: Button = game.adventure_continuation.dialog._confirm_button # 连按也只应派发一次钥匙事务。
			button.pressed.emit()
			button.pressed.emit()
	if no_key or decline:
		deadline = Time.get_ticks_msec() + 12000
		while Time.get_ticks_msec() < deadline and not game.canvas_layer_temp.has_node("Trophy"):
			await get_tree().process_frame
		assert(game.canvas_layer_temp.get_node_or_null("Trophy") is Trophy and not get_tree().paused)
		assert(AdventureSession.challenge_state == AdventureSession.ChallengeState.COMPLETE)
		assert(AdventureSession.active_phase_kind == StagePhaseDefinition.Kind.NORMAL and not is_instance_valid(game.adventure_continuation.dialog))
		assert(Global.adventure_inventory.get_item_count("lawn_nightmare_key") == key_count)
		print("R2_PHASE_END_PASS no_key=", no_key, " decline=", decline)
		get_tree().quit(0)
		return
	deadline = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline and (AdventureSession.active_phase_kind != StagePhaseDefinition.Kind.NIGHTMARE or get_tree().paused or game.adventure_runtime == null):
		await get_tree().process_frame
	assert(AdventureSession.active_phase_kind == StagePhaseDefinition.Kind.NIGHTMARE and not get_tree().paused)
	assert(Global.main_game == game and game.adventure_runtime != null)
	assert(Global.adventure_inventory.get_item_count("lawn_nightmare_key") == key_count - 1)
	assert(is_instance_valid(first_card) and chooser.card_slot_battle.curr_cards[0] == first_card)
	assert(not roots._resources.has(retired), "completed exclusive root should retire")
	assert(Global.bullet_registry._battle_scope._resources.size() == 2)
	print("R2_PHASE_HANDOFF_PASS: real checkpoint and continuation; synthetic cleared-wave fixture; card identity; key consumption; exclusive enemy root released")
	get_tree().quit(0)

func _wait_scene(path: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		var scene: Node = get_tree().current_scene
		if is_instance_valid(scene) and scene.scene_file_path == path and not scene.get_node("SceneTransition").busy:
			return true
		await get_tree().process_frame
	return false
