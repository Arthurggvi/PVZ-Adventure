## 冻结原始战果，失败重试同一事务；原生死亡演出结束后才展示结果。
extends RefCounted
class_name DailyTrialBattleSettlement

## 回到悬赏、重新出战和回城均交接实际画面。
const Travel = preload("res://scripts/daily_trial/ui/daily_trial_travel.gd")
## 当前战场。
var _game: MainGameManager
## 当前档案事务服务。
var _repo: DailyTrialRepository
## 当日不可变奖励。
var _offer: Dictionary
## 当前回合冻结的招募目标。
var _spec: DailyTrialBossDefinition
## 只有玩家主动撤退会给出撤离印章，保存语义仍为本次未获胜。
var _withdrawn := false
## 尚待持久化的原始战果。
var _pending: Dictionary = {}
## 已经完成持久化的战斗回执。
var _receipt: Dictionary = {}
## 结算界面。
var _dialog: DailyTrialResultDialog

## [param game]、[param repo]、[param offer] 和 [param spec] 归属于同一次入场。
func _init(game: MainGameManager, repo: DailyTrialRepository, offer: Dictionary,
		spec: DailyTrialBossDefinition) -> void:
	_game = game
	_repo = repo
	_offer = offer.duplicate(true)
	_spec = spec

## 记录主动退场的布置。不会重复提交也不会把规则失败改为胜利。
func record_withdrawal() -> void:
	_withdrawn = true

## [param attempt] 为挑战凭证，[param victory] 与 [param elapsed] 为已冻结结果。
func commit(attempt: Dictionary, victory: bool, elapsed: int) -> void:
	if _pending.is_empty() and _receipt.is_empty() and not attempt.is_empty():
		_pending = {"id": str(attempt.id), "victory": victory, "elapsed": elapsed}
	retry()

## 保存失败只重试同一笔，不重新抽奖。
func retry() -> Dictionary:
	if _receipt.is_empty() and not _pending.is_empty():
		_receipt = _repo.settle(_pending.id, _pending.victory, _pending.elapsed)
		if not _receipt.is_empty():
			_pending.clear()
	return _receipt.duplicate(true)

## 战斗已结束或死亡演出已完成后展示结果。
func present() -> void:
	if is_instance_valid(_dialog) or not is_instance_valid(_game):
		return
	# 无凭证启动失败不能要求保存不存在的挑战。
	if _receipt.is_empty() and _pending.is_empty():
		_receipt = {"victory": false, "awarded": false, "elapsed_ms": 0}
	TreePauseManager.start_tree_pause(TreePauseManager.E_PauseFactor.GameOver)
	_dialog = DailyTrialResultDialog.new()
	_game.add_child(_dialog)
	var report := {"title": DailyTrialDisplayText.field(_spec.trial_id, "title", _spec.title), "withdrawn": _withdrawn} # 结报的首领和撤退标记都来自当前真实尝试。
	_dialog.present(_receipt, _offer, retry, return_lobby, report, replay, return_town)

## 仅在无未保存战果时，经统一场景转换器返回大厅。
func return_lobby() -> bool:
	return _travel_to(DailyTrialEntry.LOBBY, Travel.HALL)

## 返回打开本功能的海滨主城。
func return_town() -> bool:
	var path: String = Global.main_scene_registry.MainScenesMap[MainSceneRegistry.MainScenes.StartMenu] # 正式海滨主城。
	return _travel_to(path, Travel.TOWN)

## 同一天的再次挑战使用正式选卡。跨日或更换候选时回悬赏页由仓库接管更新。
func replay() -> bool:
	var transition: Node = _available_transition() # 保存未完成时不能绕开结算。
	if transition == null or _receipt.is_empty() or _spec == null:
		return false
	var saved := _repo.replay_offer(_offer) # 跨日和已经更换的悬赏统一交由大厅处理。
	if saved.is_empty():
		return return_lobby()
	var accepted := DailyTrialEntry.open_trial(transition, _repo, saved, _spec, true) # 再次使用原生入场。
	return _track_return(transition, accepted)

## [param path] 与 [param landing] 表示正式目的地。切场接纳后才解除战斗结报的暂停。
func _travel_to(path: String, landing: StringName) -> bool:
	var transition: Node = _available_transition() # 不能重复发送已经被接受的转场。
	if transition == null:
		return false
	var origin := Travel.REPORT if is_instance_valid(_dialog) else Travel.FIELD # 结报和选卡直接交接自己的画面。
	var lead := Travel.REPORT_FOLD_SECONDS if origin == Travel.REPORT and not Global.config_service.optional_rendering_disabled else 0.0 # 只等结报合拢。
	var accepted: bool = transition.change_scene(path, TreePauseManager.end_tree_pause_clear_all_pause_factors,
		PackedStringArray(), lead, true, Travel.between(origin, landing))
	return _track_return(transition, accepted)

## 尚有未入账请求或宿主已经离树时返回空值。
func _available_transition() -> Node:
	if not _pending.is_empty() or not is_instance_valid(_game):
		return null
	var transition: Node = _game.get_node_or_null("SceneTransition") # 宿主场景唯一切场器。
	if transition == null or transition.busy:
		return null
	return transition

## 只有 [param accepted] 的 [param transition] 才连接这一次失败恢复。
func _track_return(transition: Node, accepted: bool) -> bool:
	if accepted and is_instance_valid(_dialog) and not transition.transition_failed.is_connected(_dialog.return_failed):
		transition.transition_failed.connect(_dialog.return_failed, CONNECT_ONE_SHOT)
	return accepted
