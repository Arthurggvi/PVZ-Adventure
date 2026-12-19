## 一次导航意图的通行许可。不是全局开关：捕获来源和档案，所有异步阶段共用同一资格。
extends RefCounted

const Story = preload("res://scripts/adventure/quests/quest_onboarding_service.gd")
var state: AdventureState
var _source: WeakRef
var _profile: String
var _revoked := false

func _init(source: Node) -> void:
	_source = weakref(source)
	state = Global.global_game_state.adventure_state
	_profile = Global.user_manager.curr_user_name

## 目标入场后的定位只需验证档案；不会将已离树的来源当成新场景。
func profile_matches() -> bool:
	return not _revoked and state != null and Global.save_service.is_current_profile_loaded() \
		and Global.global_game_state.adventure_state == state and Global.user_manager.curr_user_name == _profile

## 不检查普通模态或导航自己的遮幕，避免请求等待自己的输入锁。
static func story_blocks(scene: Node) -> bool:
	if not is_instance_valid(scene):
		return true
	if not Story.is_story_host(scene.scene_file_path):
		return false
	if scene.has_method("is_adventure_toolbar_blocked") and scene.call("is_adventure_toolbar_blocked") == true:
		return true
	return AdventureToolbar.story_input_owned() or not Story.blocking_story_step( \
		Global.global_game_state.adventure_state, scene.scene_file_path).is_empty()

## 同一检查用于请求、资源交接和切场前；目标权限每次重新读取当前事实。
func allows(target: String = "", stage_number: int = 0) -> bool:
	if not profile_matches():
		return false
	var source: Node = _source.get_ref()
	if not is_instance_valid(source) or not source.is_inside_tree() or source.get_tree().current_scene != source or story_blocks(source):
		return false
	if stage_number > 0:
		var region := AdventureStageRegistry.region_for(AdventureStageRegistry.stage_id(stage_number))
		return AdventureStageCatalog.is_unlocked(stage_number, state) and Story.battle_entry_error(state, source.scene_file_path, region).is_empty()
	match target:
		Story.WONDERLAND_SCENE:
			return AdventureStageCatalog.wonderland_unlocked(state)
		RiftModeAccess.SCENE:
			return RiftModeAccess.is_unlocked(state)
		LadderEntry.PAGE_SCENE:
			return LadderEntry.is_unlocked(state)
		HomeEntry.HOME:
			return AdventureToolbarFeatures.can_open_home()
		AdventureToolbarFeatures.DAILY_TRIAL_LOBBY:
			return AdventureToolbarFeatures.can_open_daily_trial()
	return true

## 单次直达路线无需另一个导航控制器；闭包强持有本次许可至过渡结束。
func guard_for(target: String = "", stage_number: int = 0) -> Callable:
	var captured: RefCounted = self
	return func() -> bool: return captured.allows(target, stage_number)

## 用户取消或请求被替换时立即撤销；加载完成也不再有提交资格。
func revoke() -> void:
	_revoked = true
