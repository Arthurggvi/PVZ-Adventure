## 每个操作窗口只有一条当前提示；切页替换表现，不强制玩家逐项确认。
extends Node

## 短提示本身负责当前档案与关闭开关校验。
const Tip = preload("res://scripts/adventure/tutorial/journey_tip.gd")
## 当前显示的步骤与节点，避免窗口刷新产生重复提示。
var _step: String = ""
## 当前提示节点随宿主退出释放。
var _tip: Control
## 模态确认和规则页出现时暂时收起，不改阅读状态。
var _paused: bool = false
## 由宿主按当前视口提供的底部引导位置，负坐标表示仍由提示自行选位。
var _footer := Vector2(-1, -1)

## [param position] 是视口中的提示底部中点，旋转和切页后保留更新后的预留区域。
func set_footer(position: Vector2) -> void:
	_footer = position
	if is_instance_valid(_tip):
		_tip.bottom_anchor = position

## [param host] 为当前窗口。[param step] 和 [param message] 描述当前页，[param target] 可指定真实定位控件。
## [param action] 和 [param caption] 在首次创建该步骤提示时设置可选按钮。
func present(host: Control, step: String, message: String, target: Control = null,
		action: Callable = Callable(), caption: String = "") -> void:
	if _step != step:
		clear()
		_step = step
	if not is_instance_valid(_tip):
		_tip = Tip.show_once(host, Global.global_game_state.adventure_state, step, message, target, action, caption)
	else:
		_tip.revise(message, target)
	if is_instance_valid(_tip):
		_tip.bottom_anchor = _footer
		_tip.visible = not _paused

## [param value] 只影响本窗口提示，确认框仍走原有输入与交易路径。
func pause(value: bool) -> void:
	_paused = value
	if is_instance_valid(_tip):
		_tip.visible = not value

## 当前窗口或步骤结束时释放自己的节点，不替玩家点击完成。
func clear() -> void:
	if is_instance_valid(_tip):
		_tip.queue_free()
	_tip = null
	_step = ""

## 宿主退出时不遗留提示节点。
func _exit_tree() -> void:
	clear()
