## 原生无底按钮：鼠标、键盘与触摸共用选择入口，长按只预览。
extends Button
class_name RiftRouteHit

## 触摸长按或鼠标停留时请求显示当前牌的短标题。
signal inspected
## 正常松开且未消费为长按时请求选择。
signal chosen
## 长按后松开不触发选关；下一次按下重新开始。
var _preview_only: bool = false
## 仅按住期间运行的单次计时器。
var _hold: Timer

## 建立可访问的原生输入区域，不绘制胶囊或边框。
func _ready() -> void:
	add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	add_theme_stylebox_override("hover",StyleBoxEmpty.new())
	add_theme_stylebox_override("pressed",StyleBoxEmpty.new())
	add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	add_theme_stylebox_override("disabled",StyleBoxEmpty.new())
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_hold = Timer.new()
	_hold.one_shot = true
	_hold.wait_time = 0.35
	add_child(_hold)
	_hold.timeout.connect(_preview)
	button_down.connect(_down)
	button_up.connect(_hold.stop)
	pressed.connect(_choose)
	mouse_exited.connect(_hold.stop)
	focus_exited.connect(_hold.stop)

## 按下时启动短预览计时；不提前提交选关。
func _down() -> void:
	_preview_only = false
	_hold.start()
	inspected.emit()

## 长按成功只保留标题，不消费当前路线。
func _preview() -> void:
	_preview_only = true
	inspected.emit()

## 松开后只有普通点击进入选择事务。
func _choose() -> void:
	if not _preview_only and not disabled: chosen.emit()
