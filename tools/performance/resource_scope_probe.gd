## R2真实地图、备战、确认、开战及回图的资源基线；重开另由路线回归覆盖。
extends Node

## 采样器仅用于验证进程；没有正式运行入口。
const Metrics = preload("res://tools/performance/metrics.gd")
## 额外库存不进入最终卡组，固定物种构成，保护对照条件。
const EXTRA_SPECIES: Array[int] = [6, 9, 11, 14, 19, 23, 27, 30, 33, 35, 40, 44, 45, 48, 51]
## 本次结果与资源路径。
var _metrics := Metrics.new()
var _report: Dictionary = {}

func _ready() -> void:
	get_tree().current_scene = null
	_run.call_deferred()

## 等真实场景接纳且统一揭幕结束。
func _wait_scene(path: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		var scene: Node = get_tree().current_scene
		if is_instance_valid(scene) and scene.scene_file_path == path and not scene.get_node("SceneTransition").busy:
			return true
		await get_tree().process_frame
	return false

## 在阶段边界读取租约、候选界面和原生渲染统计。
func _capture(label: String, game: MainGameManager = null) -> void:
	for index: int in 20:
		await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	var value: Dictionary = _metrics.snapshot(get_tree().current_scene)
	value["bullet_lease"] = Global.bullet_registry._battle_scope._resources.keys()
	value["character_lease"] = Global.character_registry._battle_scope._resources.keys()
	value["candidate_count"] = game.card_manager.card_slot_norm.card_slot_candidate.get_all_candidates().size() if game != null else 0
	_report[label] = value
	print("SCOPE_SAMPLE ", label, " bullets=",value.bullet_lease.size()," characters=",value.character_lease.size()," candidates=",value.candidate_count," nodes=",value.nodes," video_bytes=",value.video_bytes)

## 执行真实选卡而非自行写入战斗快照。
func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	assert(args.size() == 1 and OS.get_user_data_dir().contains("r2-scope-probe"))
	Global.save_service.stop_autosave()
	seed(20261201)
	var username: String = "r2-scope"
	assert(Global.user_manager.add_user(username).is_empty())
	assert(Global.user_manager.set_current_user(username) and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	var state: AdventureState = Global.global_game_state.adventure_state
	state.tutorial_steps["character_skill_desktop"] = true
	state.tutorial_steps["character_skill_mobile"] = true
	var starter: Array[String] = state.selected_card_uids.duplicate()
	assert(starter.size() == 2)
	for species: int in EXTRA_SPECIES:
		assert(not Global.adventure_inventory.add_card(species).is_empty())
	assert(Global.adventure_inventory.set_deck(starter))
	assert(get_tree().change_scene_to_file(AdventureSession.MAP_SCENE) == OK)
	assert(await _wait_scene(AdventureSession.MAP_SCENE))
	await _capture("map")
	var transition: Node = get_tree().current_scene.get_node("SceneTransition")
	var started: int = Time.get_ticks_usec()
	assert(AdventureSession.enter_stage(1, StagePhaseDefinition.Kind.NORMAL, transition))
	var expected: String = Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.MainGameFront]
	assert(await _wait_scene(expected))
	var battle: MainGameManager = Global.main_game
	var deadline: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and (battle.main_game_progress != MainGameManager.E_MainGameProgress.CHOOSE_CARD or not battle.card_manager.is_norm_appeared):
		await get_tree().process_frame
	assert(battle.main_game_progress == MainGameManager.E_MainGameProgress.CHOOSE_CARD)
	_report["entry_ms"] = float(Time.get_ticks_usec() - started) / 1000.0
	await _capture("chooser", battle)
	var slot: CardSlotNorm = battle.card_manager.card_slot_norm
	slot._on_re_card_button_pressed()
	# 等正式卡片移动结束，模拟玩家完成选择后点击确认。
	await get_tree().create_timer(0.5).timeout
	assert(slot.card_slot_battle.curr_cards.size() == 2)
	started = Time.get_ticks_usec()
	slot._on_texture_button_pressed()
	deadline = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and battle.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME:
		await get_tree().process_frame
	assert(battle.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME)
	_report["confirm_ms"] = float(Time.get_ticks_usec() - started) / 1000.0
	await _capture("battle", battle)
	assert(slot.card_slot_battle.curr_cards.size() == 2 and state.selected_card_uids == starter)
	var menu: Control = battle.get_node("CanvasLayerUI/All_UI/BattlePauseMenu")
	menu._set_menu_open(true)
	await get_tree().create_timer(1.2, true, false, true).timeout
	menu.return_main_menu()
	assert(await _wait_scene(AdventureSession.MAP_SCENE))
	await _capture("returned")
	assert(Global.bullet_registry._battle_scope._resources.is_empty())
	assert(Global.character_registry._battle_scope._resources.is_empty())
	var file: FileAccess = FileAccess.open(args[0], FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify(_report))
	file.close()
	print("R2_SCOPE_PROBE_PASS")
	get_tree().quit(0)
