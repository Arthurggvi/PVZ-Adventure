## Isolated end-to-end battle entry/return via the canonical threaded transition.
## This driver is intentionally outside current_scene so it survives scene changes.
extends Node

const ProjectilePlan = preload("res://scripts/ui/transitions/battle_projectile_plan.gd")

func _ready() -> void:
	assert(OS.get_user_data_dir().contains("startup-battle-test"), "测试必须使用隔离玩家目录")
	get_tree().current_scene = null
	get_tree().create_timer(65.0, true, false, true).timeout.connect(func():
		push_error("FAIL: battle route timeout")
		get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	Global.save_service.stop_autosave()
	var username: String = "boot-battle-%d" % Time.get_ticks_usec()
	if not _check(Global.user_manager.add_user(username).is_empty(), "create profile"):
		return
	if not _check(Global.user_manager.set_current_user(username), "select profile"):
		return
	if not _check(Global.reload_session_for_current_user(), "load profile"):
		return
	if not _check(AdventureSession.prepare_adventure(), "prepare adventure"):
		return
	if not _check(AdventureSession.complete_intro(), "grant cards and complete intro"):
		return
	if not _check(get_tree().change_scene_to_file(AdventureSession.MAP_SCENE) == OK, "open map"):
		return
	if not await _wait_for_scene(AdventureSession.MAP_SCENE):
		return
	var map: Node = get_tree().current_scene
	var transition: Node = map.get_node("SceneTransition")
	while transition.busy:
		await get_tree().process_frame
	var expected: String = Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.MainGameFront]
	if not _check(Global.game_para == null, "game parameter must be absent on map"):
		return
	var accepted: bool = AdventureSession.enter_stage(1, StagePhaseDefinition.Kind.NORMAL, transition)
	if not _check(accepted, "stage loading accepted: " + AdventureSession.error_message):
		return
	if not _check(Global.game_para == null and transition.busy, "no premature battle commit"):
		return
	if not await _wait_for_scene(expected):
		return
	if not _check(AdventureSession.active_stage_number == 1 and Global.game_para != null
			and AdventureSession.owns_battle(Global.game_para), "battle handoff and identity"):
		return
	if not _check(is_instance_valid(Global.main_game) and Global.main_game.game_para == Global.game_para,
			"game manager reads authoritative battle level"):
		return
	# A player cannot click the pause/leave UI before the battle curtain reveals.
	# Reproduce that input boundary rather than issuing a synthetic mid-transition exit.
	var battle_transition: Node = get_tree().current_scene.get_node("SceneTransition")
	while battle_transition.busy:
		await get_tree().process_frame
	if not _check(_prepared_projectiles_match(), "battle owns prewarmed projectile scenes"):
		return
	# 测试专用档案已完成技能说明，避免教学锁遮挡待测菜单。
	Global.global_game_state.adventure_state.tutorial_steps["character_skill_desktop"] = true
	Global.global_game_state.adventure_state.tutorial_steps["character_skill_mobile"] = true
	if not await _enter_playable_battle():
		return
	var original_state: Dictionary = _asset_projection() # 入场后只比较资产、成长及其余完整性字段。
	# 从真实菜单重开，验证低刷新租约不会污染线程切场或新战斗。
	var old_battle: Node = get_tree().current_scene
	var old_id: int = old_battle.get_instance_id()
	var menu: Control = old_battle.get_node("CanvasLayerUI/All_UI/BattlePauseMenu")
	var original_cap: int = Engine.max_fps
	menu._set_menu_open(true)
	await get_tree().create_timer(1.2,true,false,true).timeout
	if not _check(get_tree().paused and Engine.max_fps == mini(original_cap if original_cap > 0 else 60,15),"pause idle before restart"):
		return
	menu.restart_battle()
	var restart_limit: int = Time.get_ticks_msec()+12000
	while Time.get_ticks_msec() < restart_limit:
		var scene: Node = get_tree().current_scene
		if is_instance_valid(scene) and scene.scene_file_path==expected and scene.get_instance_id()!=old_id:
			break
		await get_tree().process_frame
	if not _check(is_instance_valid(get_tree().current_scene) and get_tree().current_scene.get_instance_id()!=old_id and get_tree().current_scene.scene_file_path==expected,"restart created new battle"):
		return
	battle_transition = get_tree().current_scene.get_node("SceneTransition")
	while battle_transition.busy:
		await get_tree().process_frame
	if not _check(_prepared_projectiles_match(), "battle owns prewarmed projectile scenes"):
		return
	if not _check(not get_tree().paused and Engine.max_fps==original_cap,"restart restores original cap"):
		return
	if not await _enter_playable_battle():
		return
	menu = get_tree().current_scene.get_node("CanvasLayerUI/All_UI/BattlePauseMenu")
	menu._set_menu_open(true)
	await get_tree().create_timer(1.2,true,false,true).timeout
	if not _check(get_tree().paused and Engine.max_fps==mini(original_cap if original_cap>0 else 60,15),"pause idle before return"):
		return
	menu.return_main_menu()
	if not _check(Global.game_para != null, "failed to defer map state reset"):
		return
	if not await _wait_for_scene(AdventureSession.MAP_SCENE):
		return
	if not _check(Global.game_para == null and AdventureSession.active_stage_number == 0
			and AdventureSession.adventure_active, "return to map cleared battle state"):
		return
	# 新档首战和重开各耗一次每日高升名额。只调整快照中这个字段，保留其余进度的完整比较。
	var ascent: Dictionary = original_state.quests.records.get(AdventureQuestCatalog.DAILY_ASCENT.id, {}) # 首局已入场的隔离档快照。
	var first_use: int = int(ascent.get("double_battles_used", -1)) # 丢失首局扣次也必须失败。
	ascent["double_battles_used"] = 2
	if not _check(first_use == 1 and _asset_projection() == original_state,
			"restart must consume only the second daily bonus entry; abandoning must preserve inventory and progress"):
		return
	if not _check(not get_tree().paused and Engine.time_scale == 1.0 and Engine.max_fps==original_cap,
			"battle pause and speed restored"):
		return
	if not _check(Global.bullet_registry._battle_scope._owner_id == 0 and Global.bullet_registry._battle_scope._resources.is_empty(), "projectile lease released on return"):
		return
	print("PASS: projectile lease retained across reveal, renewed on restart and cleared on exit")
	print("PASS: threaded map→battle→restart→map, pause cap restoration, deferred state handoff, profile continuity")
	get_tree().quit(0)

## 整份独立快照只排除挑战起止材料，保留所有其他字段作逐值比较。
func _asset_projection() -> Dictionary:
	var snapshot: Dictionary = Global.global_game_state.adventure_state.to_dict() # 本地投影不会改变运行态。
	snapshot.integrity.erase("challenge_evidence")
	return snapshot

## 先通过正式候选卡和确认入口进入可操作战斗；重开沿用第一次所选UID。
func _enter_playable_battle() -> bool:
	var deadline: int = Time.get_ticks_msec()+18000
	var game: MainGameManager = Global.main_game
	while Time.get_ticks_msec() < deadline and game.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD:
		if game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME:
			return true
		await get_tree().process_frame
	if not _check(game.main_game_progress==MainGameManager.E_MainGameProgress.CHOOSE_CARD,"real card choosing phase"):
		return false
	var slot: CardSlotNorm = game.card_manager.card_slot_norm
	while (not is_instance_valid(slot) or not slot.card_slot_candidate.is_content_ready()) and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
		slot=game.card_manager.card_slot_norm
	if not _check(is_instance_valid(slot) and slot.card_slot_candidate.is_content_ready(),"candidate cards ready"):
		return false
	slot._on_re_card_button_pressed()
	if slot.card_slot_battle.curr_cards.is_empty():
		for container: CardCandidateContainer in slot.card_slot_candidate.get_all_candidates():
			if not container.card.card_reference.is_imitater:
				slot._on_card_click(container.card)
				if not slot.card_slot_battle.curr_cards.is_empty():
					break
	if not _check(not slot.card_slot_battle.curr_cards.is_empty(),"real deck selected"):
		return false
	slot._on_texture_button_pressed()
	while Time.get_ticks_msec()<deadline and game.main_game_progress!=MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	if not _check(game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME and not get_tree().paused,"playable battle ready"):
		return false
	var expected: PackedStringArray = ProjectilePlan.native_paths(game.game_para, AdventureSession.battle_loadout)
	if not _check(slot.card_slot_candidate.get_all_candidates().is_empty() and _lease_matches(expected), "confirmed cards survive; retired candidates and unused projectile leases released"):
		return false
	var card: Card = slot.card_slot_battle.curr_cards[0]
	var cell: PlantCell = game.plant_cell_manager.all_plant_cells[2][0]
	if not _check(is_instance_valid(card) and card.is_can_click, "selected card is interactive after candidate retirement"):
		return false
	game.hand_manager._click_card(card)
	# 无头进程没有真实鼠标坐标；直接提交原生格子落点，保留持卡、条件、费用及冷却事务。
	if not _check(game.hand_manager.hm_character.click_cell(cell), "native hand placement transaction"):
		return false
	for i: int in 4:
		await get_tree().process_frame
	return _check(game.plant_cell_manager.get_cell_have_plant().size() > 0, "real planting after candidate retirement")

func _wait_for_scene(path: String) -> bool:
	var limit: int = Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < limit:
		var scene: Node = get_tree().current_scene
		if is_instance_valid(scene) and scene.scene_file_path == path:
			return true
		await get_tree().process_frame
	push_error("FAIL: scene did not activate: " + path)
	get_tree().quit(1)
	return false

func _check(ok: bool, reason: String) -> bool:
	if not ok:
		push_error("FAIL: battle route: " + reason)
		get_tree().quit(1)
	return ok

## 对照权威入场计划，不能把无关弹种当成验收条件。
func _prepared_projectiles_match() -> bool:
	return _lease_matches(ProjectilePlan.native_paths(Global.game_para, Global.adventure_inventory.list_cards()))

## [param paths] 当前阶段必需的注册根；确认后不允许无关预热强引用。
func _lease_matches(paths: PackedStringArray) -> bool:
	var scope = Global.bullet_registry._battle_scope
	if scope._owner_id != get_tree().current_scene.get_instance_id() or scope._resources.size() != paths.size():
		return false
	for path: String in paths:
		if not scope._resources.has(path):
			return false
	return true
