## 原生鼠标/触屏/键盘统一为一次确认意图。拖动过程绝不写档。
extends Control
class_name RiftLaunchGesture

signal hover_changed(value: bool)
signal pulled(value: float)
signal released(commit: bool,gesture: bool)
signal contacted
var config: RiftLaunchConfig
var enabled: bool=true
var sealed: bool=true
var _pointer: int=-2
var _start: Vector2
var _progress: float=0
var _moved: bool=false

func setup(profile: RiftLaunchConfig,available: bool,is_sealed: bool) -> void:
	config=profile
	enabled=available
	sealed=is_sealed
	mouse_filter=Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	focus_mode=Control.FOCUS_NONE
	mouse_entered.connect(func(): if enabled: hover_changed.emit(true))
	mouse_exited.connect(func(): if _pointer==-2: hover_changed.emit(false))

## 是否正在实际按住封套；提示动效应让位给真实操作。
func is_holding() -> bool:
	return _pointer != -2

func _gui_input(event: InputEvent) -> void:
	if not enabled: return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed and _pointer==-2: _begin(-1,event.position)
		elif not event.pressed and _pointer==-1: _end()
		accept_event()
	elif event is InputEventMouseMotion and _pointer==-1:
		_move(event.position)
		accept_event()
	elif event is InputEventScreenTouch:
		if event.pressed and _pointer==-2: _begin(event.index,event.position)
		elif not event.pressed and _pointer==event.index:
			if event.canceled: cancel()
			else: _end()
		accept_event()
	elif event is InputEventScreenDrag and _pointer==event.index:
		_move(event.position)
		accept_event()

func _begin(pointer: int,at: Vector2) -> void:
	_pointer=pointer
	_start=at
	_progress=0
	_moved=false
	contacted.emit()
	hover_changed.emit(true)

func _move(at: Vector2) -> void:
	var delta: Vector2=at-_start
	_moved=_moved or delta.length()>config.tap_slop
	_progress=clampf(delta.x/config.drag_distance,0,1) if sealed else 0
	if sealed: pulled.emit(_progress)

func _end() -> void:
	var commit: bool=not _moved or (sealed and _progress>=config.commit_threshold)
	var gesture: bool=sealed and _moved and commit
	_pointer=-2
	released.emit(commit,gesture)

func cancel() -> void:
	if _pointer!=-2:
		_pointer=-2
		released.emit(false,false)
	hover_changed.emit(false)

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT: cancel()
