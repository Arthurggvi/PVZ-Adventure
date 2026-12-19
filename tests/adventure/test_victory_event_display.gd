## 正式神殿普通胜利：隔离档案、真实事件/结算/实体接口；仅注入已清场的战斗边界。
extends Node

const DiskFault = preload("res://tests/support/save_disk_fault.gd")
const Art = preload("res://scripts/adventure/ui/inventory_item_art.gd")
const KEY_IDS: Array[String] = [
	"lawn_nightmare_key", "zombie_island.fallen_camp.nightmare_key",
	"zombie_island.grave_upstream.nightmare_key", "zombie_island.grave_downstream.nightmare_key",
	"zombie_island.sewer.nightmare_key"
]

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(70.0, true, false, true).timeout.connect(func():
		push_error("VICTORY_EVENT_DISPLAY_TIMEOUT")
		get_tree().quit(1))
	_run.call_deferred()

## 正式资源的抽奖数量、互异性及图标可用性；同 ID 的保底和事件数量必须相加。
func _verify_plan(stage: StageDefinition) -> void:
	var normal: StagePhaseDefinition = AdventureStageCatalog.find_phase(stage, StagePhaseDefinition.Kind.NORMAL)
	var event: StageEventDefinition
	for candidate: StageEventDefinition in normal.events:
		if candidate.event_id == &"zombie_island.edgar_temple.normal.clear_keys":
			event = candidate
	assert(event != null and event.trigger == StageEventDefinition.Trigger.BATTLE_END)
	var rng := RandomNumberGenerator.new()
	for trial: int in range(128):
		rng.seed = trial
		var result: Dictionary = AdventureRewardService.roll(event.action_drop_table, rng)
		assert(result.ok and result.items.size() == 2)
		for id: String in result.items:
			assert(id in KEY_IDS and result.items[id] == 1)
			assert(not Art.icon_uri(id).is_empty())
	var entry := DropEntryDefinition.new()
	entry.entry_id = &"test.floor"
	entry.asset_kind = DropEntryDefinition.AssetKind.ITEM
	entry.asset_id = &"pea_stem"
	entry.rule = DropEntryDefinition.Rule.GUARANTEED
	entry.quantity_min = 1
	entry.quantity_max = 1
	var table := DropTable.new()
	table.table_id = &"test.floor"
	table.entries.append(entry)
	table.min_material_count = 1
	var claimed: Dictionary = {AdventureRewardService.first_clear_claim_id(normal): true}
	var result: Dictionary = AdventureRewardService.prepare(normal, table, claimed, false, rng,
		null, {"pea_stem": 2, KEY_IDS[0]: 1})
	assert(result.ok and result.items["pea_stem"] == 3 and result.floor_items["pea_stem"] == 1)
	assert(result.display_items["pea_stem"] == 3 and result.display_items[KEY_IDS[0]] == 1)
	assert(not AdventureRewardService.prepare(normal, table, claimed, false, rng,
		null, {KEY_IDS[0]: 0}).ok)
	print("PASS_PLAN_128_DRAWS_AND_OVERLAP")

func _keys() -> Dictionary:
	var result: Dictionary = {}
	for id: String in KEY_IDS:
		var count: int = Global.adventure_inventory.get_item_count(id)
		if count > 0:
			result[id] = count
	return result

func _run() -> void:
	assert(OS.get_user_data_dir().contains("victory-event-display-test"))
	Global.save_service.stop_autosave()
	var username: String = "temple-display-%d" % Time.get_ticks_usec()
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	for index: int in range(1, 6):
		AdventureStageCatalog.mark_cleared(state, AdventureStageRegistry.stage_id(index), StagePhaseDefinition.Kind.NORMAL)
	var stage: StageDefinition = AdventureStageCatalog.load_stage(6)
	_verify_plan(stage)
	assert(_keys().is_empty())
	var continuation: bool = "--continuation" in OS.get_cmdline_user_args()
	if continuation:
		assert(Global.adventure_inventory.add_item(str(stage.nightmare_key_id), stage.nightmare_key_count))
	var selected: Array[String] = []
	for snapshot: Dictionary in Global.adventure_inventory.list_cards():
		selected.append(str(snapshot["uid"]))
	assert(Global.adventure_inventory.set_deck(selected))
	assert(AdventureSession.enter_stage(6), AdventureSession.error_message)
	while not is_instance_valid(Global.main_game):
		await get_tree().process_frame
	var game: MainGameManager = Global.main_game
	while game.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not game.card_manager.is_norm_appeared:
		await get_tree().process_frame
	var chooser: CardSlotNorm = game.card_manager.card_slot_norm
	chooser._on_re_card_button_pressed()
	chooser._on_texture_button_pressed()
	while game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	if TreePauseManager.is_paused_for(TreePauseManager.E_PauseFactor.CharacterSkillTutorial):
		TreePauseManager.end_tree_pause(TreePauseManager.E_PauseFactor.CharacterSkillTutorial)
	var waves: ZombieWaveManager = game.zombie_manager.zombie_wave_manager
	waves.stop_wave_refresh()
	assert(game.zombie_manager.curr_zombie_num == 0)
	waves.curr_wave = waves.max_wave - 1
	game.zombie_manager.is_end_wave = true
	assert(AdventureSession.can_accept_victory(), str(AdventureSession.victory_blocker()))
	assert(Global.save_service.save_now())
	assert(Global.save_service.save_now())
	# 真实备份晋升故障：失败不发放、不展示；重试复用同一次抽奖结果。
	var backup: String = "user://" + username + "/GlobalSaveGame.json" + SaveFileStore.BACKUP_SUFFIX
	assert(DiskFault.install(backup))
	print("EXPECTED_SAVE_FAILURE_BEGIN")
	assert(not AdventureSession.settle_victory())
	print("EXPECTED_SAVE_FAILURE_END")
	assert(_keys().is_empty() and AdventureSession.take_victory_display_items().is_empty())
	var event_items: Dictionary = game.adventure_runtime.requested_items.duplicate()
	assert(event_items.size() == 2)
	for id: String in event_items:
		assert(id in KEY_IDS and event_items[id] == 1)
	assert(DiskFault.remove(backup))
	game.adventure_continuation.complete_checkpoint(Vector2(650, 310))
	if continuation:
		await _verify_continuation(game, event_items)
		return
	while AdventureSession.challenge_state != AdventureSession.ChallengeState.COMPLETE:
		await get_tree().process_frame
	assert(_keys() == event_items)
	assert(AdventureSession.settle_victory() and _keys() == event_items)
	print("PASS_SAVE_ROLLBACK_RETRY_AND_SINGLE_GRANT ", event_items)
	# 等正式奖杯与胜利实体出现，而非调用测试专用生成器。
	var pickups: Array[MaterialPickup] = []
	while pickups.size() < 2:
		pickups.clear()
		for node: Node in game.drop_item_manager.dim_coin.all_drop_coin_parent.get_children():
			if node is MaterialPickup and str(node.item_id) in KEY_IDS:
				pickups.append(node)
		await get_tree().process_frame
	assert(pickups.size() == 2 and AdventureSession.take_victory_display_items().is_empty())
	for pickup: MaterialPickup in pickups:
		assert(pickup.settled_reward and pickup.quantity == 1 and pickup.icon.texture != null)
	assert(pickups[0].item_id != pickups[1].item_id)
	# 图形模式截取真实游戏视口，保留掉落物落地后的原始画面。
	await get_tree().create_timer(1.8, true, false, true).timeout
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var preview: String = ProjectSettings.globalize_path("user://temple_victory_preview.png")
		assert(get_viewport().get_texture().get_image().save_png(preview) == OK)
		print("PREVIEW_PATH ", preview)
	pickups[0].collect_now()
	game.drop_item_manager.finish_victory_collection()
	assert(_keys() == event_items)
	assert(Global.save_service.save_now())
	assert(Global.reload_session_for_current_user())
	assert(_keys() == event_items)
	print("VICTORY_EVENT_DISPLAY_PASS: actual settled key entities, collection, reload and idempotent retry")
	get_tree().quit(0)


## 正式续战交接不能清除普通阶段已入账的展示账本，也不能再次发放其事件奖励。
func _verify_continuation(game: MainGameManager, event_items: Dictionary) -> void:
	while not is_instance_valid(game.adventure_continuation.dialog):
		await get_tree().process_frame
	assert(AdventureSession.challenge_state == AdventureSession.ChallengeState.NORMAL_COMPLETE)
	assert(_keys() == event_items)
	var display: Dictionary = AdventureSession._victory_display_items.duplicate()
	for id: String in event_items:
		assert(display.get(id, 0) == 1)
	assert(AdventureSession.settle_victory() and AdventureSession._victory_display_items == display)
	game.adventure_continuation.dialog.confirmed.emit(1)
	while AdventureSession.active_phase_kind != StagePhaseDefinition.Kind.NIGHTMARE or get_tree().paused or game.adventure_runtime == null:
		await get_tree().process_frame
	assert(AdventureSession.pending_reward.is_empty())
	assert(game.adventure_runtime.requested_items.is_empty())
	assert(AdventureSession._victory_display_items == display and _keys() == event_items)
	assert(Global.adventure_inventory.get_item_count(str(AdventureSession.active_stage.nightmare_key_id)) == 0)
	assert(AdventureSession.take_victory_display_items() == display)
	assert(AdventureSession.take_victory_display_items().is_empty())
	print("VICTORY_EVENT_CONTINUATION_PASS: real stage transition retains settled display and does not regrant")
	get_tree().quit(0)