## 水面备战的显式返回动作；导航登记不代替原来的离场事务。
extends RefCounted

const Destination = preload("res://scripts/adventure/quests/quest_destination.gd")

## [param chooser]、[param level]、[param state] 必须仍属于本次真实主线选卡。
static func request(chooser: Control, level: ResourceLevelData, state: AdventureState) -> bool:
	if not is_instance_valid(chooser) or not chooser._is_choosing() \
			or not AdventureSession.owns_battle(level) or AdventureSession.is_stage_preview \
			or Global.global_game_state.adventure_state != state or AdventureSession.active_stage == null:
		return false
	if AdventureSession.active_stage.stage_id != &"wonderland.psychedelic_current" \
			or AdventureSession.active_phase_kind != StagePhaseDefinition.Kind.NORMAL:
		return false
	var scene: Node = chooser.get_tree().current_scene # 必须由当前真实战场持有统一过渡。
	if scene != Global.main_game or not scene.is_ancestor_of(chooser):
		return false
	var transition: Node = scene.get_node_or_null("SceneTransition") # 不提供另一个 Loader 或直接跳转后门。
	if transition == null or transition.busy:
		return false
	var destination: Dictionary = Destination.water(state, Global.adventure_inventory, Global.global_game_state)
	if destination.is_empty():
		return false
	var stage: StageDefinition = AdventureSession.active_stage # 返图目的地与 Session.return_to_map 一致。
	var return_path: String = stage.return_scene if not stage.return_scene.is_empty() else AdventureSession.MAP_SCENE
	if not AdventureToolbar.resume_quest_after_battle(destination, return_path):
		return false
	var canceled: Callable = AdventureToolbar.cancel_quest_navigation # 加载失败立即撤销待办，防止以后误导航。
	if not transition.transition_failed.is_connected(canceled):
		transition.transition_failed.connect(canceled, CONNECT_ONE_SHOT)
	# 成功交接才由会话清理战斗；后台加载失败只撤销导航，原运行时保持可用。
	if not AdventureSession.return_from_preparation(level):
		if transition.transition_failed.is_connected(canceled):
			transition.transition_failed.disconnect(canceled)
		AdventureToolbar.cancel_quest_navigation()
		return false
	return true
