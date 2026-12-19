## 当前战局的唯一待发身份。两类队列共享代数；学校黑白/胶片切换不使已承诺攻击失效。
extends RefCounted
class_name PhaseBattleLease

## 只有棋盘、冒险阶段或轮次改变才发布新的身份。
signal invalidated
var generation: int = 0
var _game: MainGameManager
var _board: BoardRuntime
var _round: int = -1
var _stage: StagePhaseDefinition

func configure(game: MainGameManager) -> void:
	_game = game
	synchronize()

## 同场准备与续战均经过这里，不由单个载荷类型另行决定。
func synchronize() -> void:
	if not is_instance_valid(_game):
		return
	var stage: StagePhaseDefinition = AdventureSession.get_active_phase(_game.game_para)
	if _board == _game.board and _round == _game.curr_game_round and _stage == stage:
		return
	_board = _game.board
	_round = _game.curr_game_round
	_stage = stage
	generation += 1
	invalidated.emit()

## [param ticket] 为承诺/出膛时的代数。即时核对真实身份，防止同步伤害中的阶段更换。
func is_active(ticket: int) -> bool:
	return ticket == generation and is_instance_valid(_game) and _game.is_inside_tree() \
		and not _game.is_queued_for_deletion() and Global.main_game == _game \
		and _game.get_tree().current_scene == _game and _board != null \
		and _game.board == _board and _game.curr_game_round == _round \
		and AdventureSession.get_active_phase(_game.game_para) == _stage \
		and not _game._round_end_claimed \
		and _game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME
