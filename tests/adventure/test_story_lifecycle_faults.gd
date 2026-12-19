## 真实地图与切场故障回归；只在隔离 user:// 注入时钟故障，不触碰正式档。
extends Node

const Steps = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
const Story = preload("res://scripts/adventure/quests/quest_onboarding_service.gd")
const Permit = preload("res://scripts/adventure/tutorial/journey_route_permit.gd")
const N := StagePhaseDefinition.Kind.NORMAL
const T := StagePhaseDefinition.Kind.TERMINAL

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("story-fault-test"))
	assert(Global.start_profile_services())
	assert(Global.user_manager.add_user("faults").is_empty())
	assert(Global.user_manager.set_current_user("faults") and Global.reload_session_for_current_user())
	assert(AdventureSession.prepare_adventure() and AdventureSession.complete_intro())
	assert(get_tree().change_scene_to_file(AdventureSession.MAP_SCENE) == OK)
	await get_tree().scene_changed
	await _wait_ready()
	var state: AdventureState = Global.global_game_state.adventure_state
	AdventureStageCatalog.mark_cleared(state, AdventureStageCatalog.LAWN_ID, N)
	assert(Global.save_service.save_now())
	assert(GameTimeService.checkpoint_unix_seconds() > 0)
	var anchor := FileAccess.get_file_as_bytes(GameTimeService.ANCHOR_PATH)
	assert(not anchor.is_empty())
	# 删除/损坏行为只允许在上面的隔离目录进行；原主档完全正常。
	var file := FileAccess.open(GameTimeService.ANCHOR_PATH, FileAccess.WRITE)
	assert(file != null)
	file.store_string("{audit_fault")
	file.close()
	assert(GameTimeService.checkpoint_unix_seconds() == -1)
	assert(Global.save_service.is_current_profile_loaded())
	Global.refresh_quests()
	await _drive(Steps.HOME_OPENING)
	assert(Steps.story_resolved(state, Steps.HOME_OPENING) and not Steps.home_gift_granted(state))
	assert(not state.tutorial_steps.get(Steps.HOME_OPENING, false))
	assert(not AdventureToolbar.scene_entries_blocked() and AdventureToolbarFeatures.can_open_home())
	assert(Story.battle_entry_error(state, AdventureSession.MAP_SCENE, AdventureStageRegistry.REGION_ID).is_empty())
	print("PASS clock failure cannot lock main map; actual home dialogue saved separately")
	# 恢复隔离时钟文件，模拟服务修复后进入家园；真实交付不可重复。
	file = FileAccess.open(GameTimeService.ANCHOR_PATH, FileAccess.WRITE)
	file.store_buffer(anchor)
	file.close()
	assert(GameTimeService.checkpoint_unix_seconds() > 0)
	assert(Global.reload_session_for_current_user())
	state = Global.global_game_state.adventure_state
	assert(Steps.story_resolved(state, Steps.HOME_OPENING) and not Steps.home_gift_granted(state))
	var home := HomeRepository.current_profile()
	assert(home.prepare_opening())
	assert(Steps.home_gift_granted(state))
	var snapshot: Dictionary = home.view()
	assert(int(snapshot.owned.get(String(HomePlantingRules.POT_ASSET), 0)) == HomeRepository.OPENING_POTS)
	assert(int(snapshot.seeds.get(HomePlantingRules.seed_key(HomePlantingRules.OPENING_PLANT, HomePlantingRules.OPENING_QUALITY), 0)) == 1)
	assert(home.prepare_opening() and home.view() == snapshot)
	print("PASS pending gift survives reload; voluntary home entry delivers exactly once")
	await _verify_navigation(state)
	get_tree().quit(0)

## 同一真实切场器故障注入：先接受申请，再让新的强制剧情变为待播。
func _verify_navigation(state: AdventureState) -> void:
	await _wait_ready()
	var source: Node = get_tree().current_scene
	var transition: Node = source.get_node("SceneTransition")
	var permit := Permit.new(source)
	assert(permit.allows(RiftModeAccess.TOWN))
	var flags := {"failed":false, "committed":false}
	transition.transition_failed.connect(func(): flags.failed = true, CONNECT_ONE_SHOT)
	assert(transition.change_scene(RiftModeAccess.TOWN, func(): flags.committed = true, PackedStringArray(), 0.0, true, {}, permit.allows.bind(RiftModeAccess.TOWN)))
	AdventureStageCatalog.mark_cleared(state, AdventureStageRegistry.EDGAR_TEMPLE_ID, T)
	state.regions[AdventureStageRegistry.REGION_ID][Steps.DOCTOR_DEFEATED] = true
	assert(Global.save_service.save_now())
	Global.refresh_quests()
	assert(not permit.allows(RiftModeAccess.TOWN))
	var deadline := Time.get_ticks_msec() + 20000
	while not flags.failed and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert(flags.failed and not flags.committed and get_tree().current_scene == source)
	await _wait_ready()
	assert(not AdventureToolbar.request_feature("map"))
	await _drive(Steps.EDGAR_ESCAPE)
	assert(AdventureStageCatalog.wonderland_unlocked(state))
	var fresh := Permit.new(source)
	assert(fresh.allows(Story.WONDERLAND_SCENE))
	fresh.revoke()
	assert(not fresh.allows(Story.WONDERLAND_SCENE))
	# 正常路径使用真正的权限和切场；不是只检查纯函数。
	fresh = Permit.new(source)
	assert(transition.change_scene(Story.WONDERLAND_SCENE, Callable(), PackedStringArray(), 0.0, true, {}, fresh.allows.bind(Story.WONDERLAND_SCENE)))
	await get_tree().scene_changed
	assert(get_tree().current_scene.scene_file_path == Story.WONDERLAND_SCENE)
	await _drive(Steps.WONDERLAND_ARRIVAL)
	AdventureStageCatalog.mark_cleared(state, AdventureStageRegistry.stage_id(101), N)
	assert(Global.save_service.save_now())
	Global.refresh_quests()
	await _drive(Steps.TELEPORTER_ACCIDENT)
	assert(RiftModeAccess.available() and not AdventureQuestService.claimed(state, AdventureQuestCatalog.Extra.GHOSTLY_LEAD_ID))
	print("PASS revoked async route cannot commit; actual map arrival and accident progress normally")

func _wait_ready() -> void:
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		var scene := get_tree().current_scene
		var transition := scene.get_node_or_null("SceneTransition") if is_instance_valid(scene) else null
		if is_instance_valid(transition) and not transition.busy and is_instance_valid(AdventureToolbar._onboarding):
			await get_tree().process_frame
			return
		await get_tree().process_frame
	assert(false, "map not ready")

func _drive(step: String) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	var seen := false
	while Time.get_ticks_msec() < deadline:
		var layer: CanvasLayer = AdventureToolbar._onboarding
		if is_instance_valid(layer) and is_instance_valid(layer._dialogue):
			var dialogue: Control = layer._dialogue
			assert(dialogue.step == step, "unexpected story " + dialogue.step)
			seen = true
			var c: Control = dialogue._conversation
			if is_instance_valid(c) and not c.closing and c.line_index >= 0 and c.hold_timer.is_stopped():
				if step != Steps.TELEPORTER_ACCIDENT or c.line_index != c.dialogue_resource.dialog_detail_list.size() - 1:
					c.request_advance()
		elif seen and Steps.story_resolved(Global.global_game_state.adventure_state, step):
			await get_tree().process_frame
			return
		await get_tree().process_frame
	assert(false, "story did not close: " + step)
