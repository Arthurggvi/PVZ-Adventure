## 本场保存与离场交接；已发布的回执等待玩家下一次主动继续。
extends RefCounted
class_name RiftBattleReturn
## [param host] 冻结的战果。成功清除 pending 并展示同一份已保存回执，失败保留原始事务。
static func submit_result(host: RiftBattleRuntime) -> bool:
	if host._bridge!=null:
		if not host._bridge.submit(host._pending_result):
			return false
	elif not host._settlement.is_valid() or not bool(host._settlement.call(host._pending_result.victory, host._pending_result.build, int(host._pending_result.affix_sun), host._pending_result.classic_rewards)):
		return false
	var victory: bool = bool(host._pending_result.victory) # 成功后清除冻结事务，仅呈现这次已保存的结果。
	host._pending_result.clear()
	if host._panel is RiftBattleHud and host._bridge != null:
		host._panel.refresh(host._bridge.result_message(), false, true)
		host._panel.show_battle_receipt(host._bridge.battle_receipt())
	else:
		host._panel.refresh("胜利" if victory else "失败", false, true)
	return true

## [param host] 当前正式战场。主动结束成功后冻结操作并打开结算。
## 返回终局是否已保存。切场失败时保留重试入口。
static func retire(host: RiftBattleRuntime) -> bool:
	if not is_instance_valid(host) or not host._prepared or host._finished or host._bridge == null:
		return false
	var transition: Node = host._game.get_node_or_null("SceneTransition") # 避免与在途离场同时提交。
	if transition == null or transition.busy or not host._bridge.retire():
		return false
	host._finished = true
	host.set_physics_process(false)
	host._game.main_game_progress = MainGameManager.E_MainGameProgress.GAME_OVER
	TreePauseManager.start_tree_pause(TreePauseManager.E_PauseFactor.GameOver)
	host._panel.refresh("旅程已结束，前往结算。", false, true)
	request(host)
	return true

## [param host] 当前仍在树中的战场；失败重试成功先呈现回执，再次继续才切场。
static func request(host: RiftBattleRuntime) -> bool:
	if not host._pending_result.is_empty():
		if not host._submit_result():
			host._panel.refresh("结算保存失败，请重试", false, true)
			return false
		if host._panel is RiftBattleHud:
			return true # 本次点击用于确认保存并展示回执，下一次继续才切场。
	var transition: Node=host._game.get_node_or_null("SceneTransition") # 原战场切场器，不创建第二套路由。
	if transition==null or transition.busy:
		host._return_failed()
		return false
	if host._bridge!=null and host._bridge.is_formal():
		transition.cover_seconds=0.10
		if not transition.transition_failed.is_connected(host._return_failed):
			transition.transition_failed.connect(host._return_failed,CONNECT_ONE_SHOT)
	var visual: Dictionary = {} # 提前退出或非路线去向不传牌。
	var hud: RiftBattleHud = host._panel as RiftBattleHud # 只在正式结算舞台有物理画面。
	if hud!=null and is_instance_valid(hud._result):
		visual = hud._result.route_visual()
	var accepted: bool=host._bridge.leave(transition,host._return_scene,visual) if host._bridge!=null else transition.change_scene(host._return_scene,TreePauseManager.end_tree_pause_clear_all_pause_factors) # 原生同步受理结果。
	if not accepted: host._return_failed()
	return accepted
