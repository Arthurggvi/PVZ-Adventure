## 提交天梯战果并返回天梯页。冻结同一份战果，存档失败后重试不重新计算收益。
extends RefCounted
class_name LadderBattleSettlement

## 真实战场，离树后不再提交。
var _game: MainGameManager
## 绑定当前档案的仓库。
var _repository: LadderRepository
## 本次冻结的结算参数；尚未开始结算时为空。
var _pending: Dictionary = {}
## 已入账的真实回执。
var receipt: Dictionary = {}
## 当前模态结算层。
var dialog: LadderResultDialog

## [param game] 是所属战场，[param repository] 向入场档案提交结算。
func _init(game: MainGameManager, repository: LadderRepository) -> void:
	_game = game
	_repository = repository

## [param attempt]、[param result]、[param elapsed_ms]、[param completion] 均来自同一战果锁。
## 首次冻结后包括结束日期在内的所有参数都不随重试改变。
func commit(attempt: Dictionary, result: String, elapsed_ms: int, completion: int) -> Dictionary:
	if _pending.is_empty() and receipt.is_empty() and not attempt.is_empty():
		_pending = {"id": str(attempt.id), "result": result, "elapsed": elapsed_ms,
			"completion": completion, "ended_at": _repository.observe_time()}
	return retry()

## 重试此前冻结的事务；不重抽积分、不重复扣次。
func retry() -> Dictionary:
	if receipt.is_empty() and not _pending.is_empty():
		# 初次观测失败时保留战果；时钟恢复后只冻结一次有效结束时刻。
		if int(_pending.ended_at) <= 0:
			_pending.ended_at = _repository.observe_time()
		if int(_pending.ended_at) <= 0:
			return {}
		var loadout: CharacterSkillLoadout = AdventureSession.character_skill_loadout_for(_game.game_para) if is_instance_valid(_game) else null
		receipt = _repository.settle(_pending.id, _pending.result, _pending.elapsed,
			_pending.completion, _pending.ended_at,loadout)
		if not receipt.is_empty():
			_pending.clear()
	return receipt

## [param result] 与 [param elapsed_ms] 为已锁定成绩。完整死亡演出结束才进入最终暂停。
func present(result: String, elapsed_ms: int) -> void:
	if is_instance_valid(dialog) or not is_instance_valid(_game):
		return
	TreePauseManager.start_tree_pause(TreePauseManager.E_PauseFactor.GameOver)
	dialog = LadderResultDialog.new() # 结算层始终可操作，不依赖战斗处理。
	_game.add_child(dialog)
	var retry_save: Callable = Callable() if _pending.is_empty() else retry # 只有待保存的真实战果才提供重试。
	dialog.present(receipt, result, elapsed_ms, retry_save, return_to_ladder)

## 只在未开战或已保存战果时返回天梯独立页，成功交接后解除战场暂停。
func return_to_ladder() -> bool:
	if not _pending.is_empty() or not is_instance_valid(_game):
		return false
	var transition: Node = _game.get_node_or_null("SceneTransition") # 统一场景转换。
	if transition == null or transition.busy:
		return false
	if is_instance_valid(dialog) and not transition.transition_failed.is_connected(dialog.return_failed):
		transition.transition_failed.connect(dialog.return_failed, CONNECT_ONE_SHOT)
	return LadderEntry.return_to_page(transition)
