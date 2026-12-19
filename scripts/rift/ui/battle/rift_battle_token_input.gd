## 单件物品的输入转换；短按、长按、原生鼠标及原始触点不共享提交路径。
extends RefCounted

## 只由房间的预 GUI 分发器调用；无论系统是否模拟鼠标，都使用同一真实触点事务。
static func press_raw(token: RiftBattleToken,index: int,local: Vector2) -> bool:
	if token._locked or token._touch>=0 or token.touch_session==null or not token.touch_session.claim(token):
		return false
	token._mouse_emulation=false
	token._touch=index
	token._raw_moved=false
	token.button_down.emit()
	token._start=local
	return true

static func gui(token: RiftBattleToken,event: InputEvent) -> void:
	if token._locked:
		return
	if event is InputEventScreenTouch and event.pressed and token._touch < 0:
		if token.touch_session!=null:
			press_raw(token,event.index,event.position)
			token.accept_event()
			return
		token._mouse_emulation = Input.emulate_mouse_from_touch
		token._touch = event.index
		token._raw_moved = false
		if token._mouse_emulation: token._down()
		else: token.button_down.emit(); token.accept_event()
		token._start = event.position
	elif event is InputEventScreenDrag and event.index==token._touch and token._holding:
		if not token._mouse_emulation:
			move_raw(token,token.get_global_transform_with_canvas()*event.position)
			token.accept_event()
		elif token._start.distance_to(event.position)>7.0 and not token._consumed:
			token._guard_hold()
			token._timer.stop()
	elif event is InputEventMouseMotion and token._holding and (token._touch<0 or token._mouse_emulation) and token._start.distance_to(event.position)>7.0:
		token._timer.stop()

## 真实触点即使移出源控件，也由原先的源处理，不再嵌套派发输入事件。
static func input(token: RiftBattleToken,event: InputEvent) -> void:
	if not token._mouse_emulation and event is InputEventScreenDrag and event.index==token._touch:
		move_raw(token,event.position)
		token.get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch and not event.pressed and event.index==token._touch:
		token._guard_hold()
		if not token._mouse_emulation:
			end_raw(token,event.position,event.canceled)
			token.get_viewport().set_input_as_handled()
			return
		if event.canceled:
			token._consumed = true
			token.disabled = true
		token._touch = -1
		token._release.call_deferred()
	elif event.is_action_released("ui_accept"):
		token._release.call_deferred()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and (token._touch<0 or token._mouse_emulation):
		token._guard_hold()
		token._release.call_deferred()

static func move_raw(token: RiftBattleToken,point: Vector2) -> void:
	if token._raw_drag:
		token.touch_session.motion(token,point)
		return
	if not token._holding or token._consumed or token._start.distance_to(token.get_global_transform_with_canvas().affine_inverse()*point)<=7.0:
		return
	token._guard_hold()
	token._timer.stop()
	token._raw_moved = true
	if token.touch_session==null or not token._can_drag():
		return
	if token.touch_session.begin(token,token._payload(),token.data.get("icon"),token._drag_edge()):
		token._raw_drag = true
		token._begin_drag()
		token.touch_session.motion(token,point)

## 释放先交给本场会话，未拖动的短按才发一次 pressed。
static func end_raw(token: RiftBattleToken,point: Vector2,canceled: bool) -> void:
	if token._raw_drag:
		token.touch_session.finish(token,point,canceled)
		return
	var local: Vector2 = token.get_global_transform_with_canvas().affine_inverse()*point
	var tap: bool = not canceled and not token._consumed and not token._raw_moved and not token.disabled and not token._locked and Rect2(Vector2.ZERO,token.size).has_point(local)
	token._touch = -1
	token.button_up.emit()
	if tap:
		token.pressed.emit()
	token._release.call_deferred()
