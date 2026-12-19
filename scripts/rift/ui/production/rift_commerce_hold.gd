## 实物长按进入详情；松手不再触发原按钮，保留桌面和触屏同一套交互。
extends Node
class_name RiftCommerceHold

## 只在识别出持续按住时发出。
signal held
## 本手势独占的按钮。
var _button: Button
## 一次性长按计时器。
var _timer: Timer
## 详情是否已经消费这次按压。
var _consumed: bool=false
## 按下时的位置，用于允许玩家拖离取消。
var _origin: Vector2
## 每次按压递增，旧释放任务不得影响新手势。
var _serial: int=0
## 触摸来源；鼠标和键盘使用负数。
var _touch: int=-1

## [param button] 被绑定按钮。长按最多绑定一次。
func setup(button: Button) -> void:
	_button=button
	_timer=Timer.new()
	_timer.one_shot=true
	_timer.wait_time=.42
	add_child(_timer)
	_timer.timeout.connect(_open)
	button.gui_input.connect(_capture_pointer)
	button.get_window().focus_exited.connect(_cancel)
	button.button_down.connect(_down)
	button.button_up.connect(_up)
	button.mouse_exited.connect(_timer.stop)
	set_process_input(false)

## 记录这次手势；普通短按不额外延迟。
func _down() -> void:
	_serial+=1
	_consumed=false
	_origin=_button.get_global_mouse_position()
	_timer.start()
	set_process_input(true)

## 普通松手停止计时，按钮继续正常派发 pressed。
func _up() -> void:
	_timer.stop()
	if not _consumed: set_process_input(false)

## 同一手势既能查看属性，也不会在关闭详情时误执行物品操作。
func _open() -> void:
	if not is_instance_valid(_button) or not _button.is_pressed(): return
	var service: RiftAssemblyHover=RiftAssemblyHover.find_for(_button) # 本房间详情服务。
	if service==null: return
	_consumed=true
	held.emit()
	_button.set_block_signals(true)
	service.pin(_button)

## [param event] 记录唯一触点，其他手指释放不会结束当前长按。
func _capture_pointer(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and _touch<0: _touch=event.index

## [param event] 释放或拖动；键盘确认和窗口失焦也会恢复信号。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.position.distance_to(_origin)>16.0: _timer.stop()
	if event is InputEventScreenDrag and event.index==_touch and event.position.distance_to(_origin)>16.0: _timer.stop()
	var released: bool=event.is_action_released("ui_accept") # 键盘和手柄同样不能锁死。
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and _touch<0: released=true
	if event is InputEventScreenTouch and event.index==_touch and not event.pressed: released=true
	if released:
		_timer.stop()
		call_deferred("_release",_serial)

## [param serial] 本次手势；默认按钮处理之后才恢复 pressed。
func _release(serial: int) -> void:
	if serial!=_serial: return
	if is_instance_valid(_button): _button.set_block_signals(false)
	_consumed=false
	_touch=-1
	set_process_input(false)

## 窗口失焦时立即取消尚未完成的手势。
func _cancel() -> void:
	_timer.stop()
	_release(_serial)
