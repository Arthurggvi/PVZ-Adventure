## 时间契约：最多三个独立出战卡身份，实际种植时借用并一次性归还剩余冷却。
extends Node

## 卡栏外缘的折角与偿还反馈。
const Art = preload("res://scripts/adventure/skills/clockmaker_contract_art.gd")
## 当前正式战场。
var _game: MainGameManager
## 每次施放绑定原轮次和阶段。
var _source: RepeaterShotContext
## 未使用的透支名额及已用卡实例。
var _left: int = 0
var _used: Dictionary[int,bool] = {}
## 按等级冻结的偿还比例。
var _repayment: float = 1.0
## 复用一层绘制真实资格和已用名额。
var _art: Art

## 契约三次用量和偿还进度由原组件维护。装扮仅更换画笔。
var _art_script: Script = Art

## [param game] 提供唯一真实卡槽，[param outfit] 为按施放权限解析的外观，借用保持原样。
func _init(game: MainGameManager, outfit: StringName = &"") -> void:
	_game = game
	if outfit == EquipmentCatalog.KORO_PROGRAMMER:
		_art_script = load("res://scripts/adventure/skills/city_life/koro_contract.gd")
	process_mode = PROCESS_MODE_PAUSABLE

## [param source] 有效时重设三次名额，不累积旧契约。[param repayment] 是剩余CD偿还比例。
func grant(source: RepeaterShotContext, repayment: float) -> bool:
	if source == null or not source.is_active() or not is_instance_valid(_game.card_manager.card_slot_battle):
		return false
	_source = source
	_repayment = repayment
	_left = 3
	_used.clear()
	if not is_instance_valid(_art) and is_instance_valid(_game.canvas_layer_ui):
		_art = _art_script.new(_game, self)
		_game.canvas_layer_ui.add_child(_art)
	_refresh(null, true)
	set_process(true)
	return true

## [param card] 为真实正在冷却的独立出战植物卡，非临时卡。
func can_borrow(card: Card) -> bool:
	if _left <= 0 or _source == null or not _source.is_active() or not is_instance_valid(card) or not card._is_cooling or card._cool_timer <= 0.0:
		return false
	if card.card_context != Card.CardContext.Battle or card.is_free_temporary or card.card_reference == null or card.card_reference.card_type != ResourceCardReference.CardType.Plant:
		return false
	return not _used.has(card.get_instance_id()) and _game.card_manager.card_slot_battle.curr_cards.has(card)

## [param card] 已成功种植；[param remaining] 是此刻仍未恢复的实际游戏秒。
func consume(card: Card, remaining: float) -> float:
	if not can_borrow(card) or remaining <= 0.0:
		return 0.0
	_used[card.get_instance_id()] = true
	_left -= 1
	if is_instance_valid(_art):
		_art.stamped(card)
	_refresh(card)
	if _left == 0:
		set_process(false)
	return remaining * _repayment

## [param card] 是否曾成功使用本次契约的名额。
func was_borrowed(card: Card) -> bool:
	return _used.has(card.get_instance_id()) if is_instance_valid(card) else false

## 更新实际名额和可点击状态。[param skip] 由原生 card_use_end 刷新，[param fresh] 清除上一契约的印痕。
func _refresh(skip: Card = null, fresh: bool = false) -> void:
	if is_instance_valid(_art):
		_art.update_contract(_source, _left, fresh)
	if not is_instance_valid(_game.card_manager.card_slot_battle):
		return
	for card: Card in _game.card_manager.card_slot_battle.curr_cards:
		if is_instance_valid(card) and card != skip and card.card_context == Card.CardContext.Battle and card._is_cooling:
			card.judge_card_ready()

## [param _delta] 不产生逐卡更新；只检测阶段是否仍有效。
func _process(_delta: float) -> void:
	if _source != null and _source.is_active():
		return
	_left = 0
	_used.clear()
	_refresh()
	set_process(false)

## 控件随场景退出，禁止跨关卡残留名额。
func _exit_tree() -> void:
	if is_instance_valid(_art):
		_art.queue_free()
