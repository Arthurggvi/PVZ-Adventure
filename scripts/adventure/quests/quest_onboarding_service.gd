## 剧情资格、显示顺序和通行约束由同一业务事实派生。支线经济失败不得阻塞主线。
extends RefCounted

const Progress = preload("res://scripts/adventure/tutorial/tutorial_progress.gd")
const WONDERLAND_SCENE := "res://scenes/adventure/wonderland_map.tscn"
const SHOP := "shop_dave"
## 主线因果链先于积压的设施邀请；正常首胜时家园仍是第一段。
const REQUIRED := [Progress.EDGAR_ESCAPE, Progress.WONDERLAND_ARRIVAL, Progress.TELEPORTER_ACCIDENT]
const OPTIONAL := [Progress.HOME_OPENING, SHOP, Progress.LADDER_INVITATION]

static func is_story_host(scene_path: String) -> bool:
	return scene_path in [AdventureSession.MAP_SCENE, WONDERLAND_SCENE, RiftModeAccess.TOWN]

static func eligible(state: AdventureState, step: String) -> bool:
	if state == null or Progress.story_resolved(state, step):
		return false
	match step:
		Progress.HOME_OPENING:
			return Progress.home_opening_pending(state)
		SHOP:
			return not state.facilities_unlocked_by_cheat and AdventureQuestService.claimed(state, "strike_at_the_heart")
		Progress.LADDER_INVITATION:
			return not LadderEntry.is_unlocked(state) and AdventureStageCatalog.is_cleared(state, AdventureStageRegistry.EDGAR_TEMPLE_ID, StagePhaseDefinition.Kind.NORMAL) \
				and AdventureQuestService.claimed(state, AdventureQuestCatalog.BESIEGED_CAMP)
		Progress.EDGAR_ESCAPE:
			return Progress.temple_doctor_defeated(state)
		Progress.WONDERLAND_ARRIVAL:
			return state.tutorial_steps.get(Progress.EDGAR_ESCAPE, false)
		Progress.TELEPORTER_ACCIDENT:
			return Progress.story_resolved(state, Progress.WONDERLAND_ARRIVAL) \
				and AdventureStageCatalog.is_cleared(state, AdventureStageRegistry.stage_id(AdventureStageRegistry.PSYCHEDELIC_CURRENT), StagePhaseDefinition.Kind.NORMAL) \
				and not RiftModeAccess.is_unlocked(state) and RiftModeAccess.has_content()
	return false

## 已经有大陆进度时不补播已过期的航海前情；事故仍在实际洋流通关后待播。
static func _next(state: AdventureState, scene_path: String, order: Array, deferred: Array = []) -> String:
	if not is_story_host(scene_path):
		return ""
	for step: String in order:
		if step in deferred or (step == Progress.WONDERLAND_ARRIVAL and scene_path != WONDERLAND_SCENE):
			continue
		if eligible(state, step):
			return step
	return ""

## 强制剧情具有通行约束；可选设施仅在实际显示的对话期间借用输入。
static func blocking_story_step(state: AdventureState, scene_path: String) -> String:
	return _next(state, scene_path, REQUIRED)

static func story_step(state: AdventureState, scene_path: String, deferred: Array = []) -> String:
	var required := blocking_story_step(state, scene_path)
	return required if not required.is_empty() else _next(state, scene_path, OPTIONAL, deferred)

static func battle_entry_error(state: AdventureState, scene_path: String, stage_region: String) -> String:
	if state == null or state.all_stages_unlocked_by_cheat:
		return ""
	if not blocking_story_step(state, scene_path).is_empty():
		return "请先完成当前戴夫剧情。"
	if stage_region == "wonderland":
		if not AdventureStageCatalog.wonderland_unlocked(state):
			return "请先在僵尸岛找到埃德加。"
		if not Progress.story_resolved(state, Progress.WONDERLAND_ARRIVAL):
			return "请先抵达奇境大陆并完成戴夫对话。"
	return ""

## 短提示可关闭；不参与功能开放。
static func next_step(state: AdventureState) -> String:
	if state == null or not AdventureQuestService.quests_unlocked(state) or state.tutorial_steps.get("adventure_guides_disabled", false):
		return ""
	if AdventureQuestService.completed(state, "first_expedition") and not AdventureQuestService.claimed(state, "first_expedition") \
			and not state.tutorial_steps.get("guide_first_reward", false):
		return "first_reward"
	if AdventureQuestService.feature_unlocked(state, "library") and not state.tutorial_steps.get("guide_library_intro", false):
		return "library_intro"
	return ""

static func mark_step(state: AdventureState, wallet: GlobalGameState, persist: Callable, step: String) -> bool:
	return Progress.complete_story(state, wallet, persist, step)
