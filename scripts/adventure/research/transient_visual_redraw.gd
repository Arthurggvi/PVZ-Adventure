## 合并共享视觉层在物理补步中的重绘请求；节点由对应画布独占。
## 普通帧内的请求仍立即提交，寿命和事件状态继续由原画布维护。
extends Node

## 晚于普通效果更新，在本轮绘制前统一提交重绘请求。
const SUBMIT_PRIORITY: int = 2147482000
## 唯一拥有者；不跨场景持有其他画布。
var _canvas: CanvasItem
## 物理阶段已经改变视觉状态，等待本轮普通更新提交。
var _pending: bool = false

## 父画布入树时创建；暂停期间也要提交已经发生的视觉事件。
func _ready() -> void:
	_canvas = get_parent() as CanvasItem
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = SUBMIT_PRIORITY
	set_process(false)

## 为父画布请求重绘；物理阶段只记录脏状态，普通阶段保持原提交时机。
func request_redraw() -> void:
	if not Engine.is_in_physics_frame():
		_canvas.queue_redraw()
		return
	_pending = true
	set_process(true)

## [param _delta] 不推进动画；这里只提交物理阶段留下的绘制请求。
func _process(_delta: float) -> void:
	if _pending:
		_pending = false
		_canvas.queue_redraw()
	# 活跃效果期间保持注册，避免每帧重新加入处理列表触发全组排序。
	if not _canvas.is_processing():
		set_process(false)

## 随拥有者离树取消待提交状态；重新入树由原画布自行重绘。
func _exit_tree() -> void:
	_pending = false
	set_process(false)
