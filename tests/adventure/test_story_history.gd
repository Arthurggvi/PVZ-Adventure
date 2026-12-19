## 独立回归：真实登录迁移、博士任务证据、设施延迟对白。
extends Node

const Steps = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
const Story = preload("res://scripts/adventure/quests/quest_onboarding_service.gd")
const DialogueCatalog = preload("res://scripts/adventure/tutorial/story_dialogue_catalog.gd")
const Migration = preload("res://scripts/adventure/tutorial/story_history.gd")
const N := StagePhaseDefinition.Kind.NORMAL
const NM := StagePhaseDefinition.Kind.NIGHTMARE
const T := StagePhaseDefinition.Kind.TERMINAL
const QUEST := AdventureQuestCatalog.Extra.GHOSTLY_LEAD_ID
const DAY := "2026-12-05"

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("story-history-test"))
	assert(Global.start_profile_services())
	assert(Global.user_manager.add_user("history").is_empty())
	assert(Global.user_manager.set_current_user("history") and Global.reload_session_for_current_user())
	var state: AdventureState = Global.global_game_state.adventure_state
	# 未通关的默认迁移根节点不是资格。
	AdventureStageRegistry.WONDERLAND.migrate(state.regions)
	assert(not Migration.reconcile(state) and not AdventureStageCatalog.wonderland_unlocked(state))
	assert(DialogueCatalog.path_for(state, Story.SHOP) == DialogueCatalog.SHOP_EARLY)
	for number: int in [101, 104, 105]:
		AdventureStageCatalog.mark_cleared(state, AdventureStageRegistry.stage_id(number), N)
	assert(Global.save_service.save_now())
	assert(Global.reload_session_for_current_user())
	state = Global.global_game_state.adventure_state
	assert(state.tutorial_steps.get(Steps.LEGACY_WONDERLAND_ROUTE, false))
	assert(not state.tutorial_steps.get(Steps.EDGAR_ESCAPE, false) and not state.tutorial_steps.get(Steps.WONDERLAND_ARRIVAL, false))
	assert(not AdventureStageCatalog.temple_doctor_defeated(state))
	assert(AdventureStageCatalog.wonderland_unlocked(state) and Steps.story_resolved(state, Steps.WONDERLAND_ARRIVAL))
	assert(AdventureQuestService.completed(state, QUEST))
	assert(Story.story_step(state, Story.WONDERLAND_SCENE) == Steps.TELEPORTER_ACCIDENT)
	assert(DialogueCatalog.path_for(state, Story.SHOP) == DialogueCatalog.SHOP_LATE)
	assert(DialogueCatalog.resolve(state, Story.SHOP).dialog_detail_list.size() == 4)
	assert(not Migration.reconcile(state))
	assert(Global.reload_session_for_current_user())
	assert(Global.global_game_state.adventure_state.tutorial_steps.get(Steps.LEGACY_WONDERLAND_ROUTE, false))
	print("PASS legacy route migration + historical quest + late shop resource")
	_verify_doctor()
	_verify_legacy_home()
	get_tree().quit(0)

func _verify_doctor() -> void:
	var state := AdventureState.new()
	var temple := AdventureStageRegistry.EDGAR_TEMPLE_ID
	# 实时事件到达过早、任务尚未激活。
	AdventureQuestService.record_event(state, "adventure_boss_defeated", str(AdventureStageRegistry.EDGAR_DOCTOR_ID), DAY)
	for number: int in range(1, 7):
		AdventureStageCatalog.mark_cleared(state, AdventureStageRegistry.stage_id(number), N)
	AdventureStageCatalog.mark_cleared(state, temple, NM)
	AdventureStageCatalog.mark_cleared(state, temple, T)
	state.regions[AdventureStageRegistry.REGION_ID][Steps.DOCTOR_DEFEATED] = false
	AdventureQuestService.synchronize(state, DAY)
	assert(AdventureQuestService.completed(state, "unravel_the_clues"))
	assert(state.quests.records.has("hundred_night_battle") and not AdventureQuestService.completed(state, "hundred_night_battle"))
	# 事件本身不能在正式结算前完成。
	AdventureQuestService.record_event(state, "adventure_boss_defeated", str(AdventureStageRegistry.EDGAR_DOCTOR_ID), DAY)
	assert(not AdventureQuestService.completed(state, "hundred_night_battle"))
	state.regions[AdventureStageRegistry.REGION_ID][Steps.DOCTOR_DEFEATED] = true
	AdventureQuestService.synchronize(state, DAY)
	assert(AdventureQuestService.completed(state, "hundred_night_battle"))
	print("PASS boss event cannot preempt settlement; true history completes task")

func _verify_legacy_home() -> void:
	var state := AdventureState.new()
	state.tutorial_steps[Steps.HOME_OPENING] = true
	assert(Steps.story_resolved(state, Steps.HOME_OPENING) and Steps.home_gift_granted(state))
	assert(not Steps.home_opening_pending(state))
	print("PASS old combined home receipt preserved")
