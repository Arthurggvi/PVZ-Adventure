## 房间 HUD 的输入分发器：在 GUI 原生按钮之前取得原始触点所有权。
## 鼠标原生拖放不变；触屏不注入鼠标，也不允许被拒绝的触点进入 BaseButton。
extends Node

var _hud: RiftBattleHud
var _index: int = -1
var _owner: WeakRef
var _blocked: Dictionary[int,bool] = {}
var _emulated_sequence: bool = false

func setup(hud: RiftBattleHud) -> void:
	_hud=hud
	process_mode=Node.PROCESS_MODE_ALWAYS
	set_process_input(true)

## 失焦、模态和阶段切换丢弃捕获；已经按下的指针仍须吞掉迟到的释放。
func cancel() -> void:
	if _index>=0:
		_blocked[_index]=true
	_index=-1
	_owner=null

func _available() -> bool:
	if not is_instance_valid(_hud) or _hud._port==null or not is_instance_valid(_hud._surface) or not _hud._surface.is_visible_in_tree() or _hud._port.modal_open():
		return false
	var transition: Node=_hud._port.game.get_node_or_null("SceneTransition") if is_instance_valid(_hud._port.game) else null
	return transition==null or not transition.busy

## 依据真实控件树的绘制/裁剪顺序查找顶层热区；装配托盘、浮签和原生右上角不得穿透。
static func _hit(node: Node,point: Vector2) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree():
		return null
	if node is Control:
		var control: Control=node
		if control.mouse_behavior_recursive==Control.MOUSE_BEHAVIOR_DISABLED:
			return null
		var local: Vector2=control.get_global_transform_with_canvas().affine_inverse()*point
		if control.clip_contents and not Rect2(Vector2.ZERO,control.size).has_point(local):
			return null
	var children: Array[Node]=node.get_children()
	for i: int in range(children.size()-1,-1,-1):
		var result: Control=_hit(children[i],point)
		if result!=null: return result
	if node is Control:
		var control: Control=node
		if control.mouse_filter!=Control.MOUSE_FILTER_IGNORE:
			var local: Vector2=control.get_global_transform_with_canvas().affine_inverse()*point
			var inside: bool=bool(control.call("_has_point",local)) if control.has_method("_has_point") else Rect2(Vector2.ZERO,control.size).has_point(local)
			if inside: return control
	return null

func _target(point: Vector2) -> Control:
	var candidate: Control=_hit(_hud._surface,point)
	return candidate if candidate is BaseButton or candidate is RiftBattlePointer else null

## 输入坐标在 _input 中已经是视口逻辑坐标，不再依赖当前模拟鼠标位置。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		_mouse(event)
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	if event is InputEventScreenTouch and event.pressed:
		_blocked.erase(event.index) # 操作系统允许在下一次全新按下时复用编号。
	if _blocked.has(event.index):
		if event is InputEventScreenTouch and not event.pressed: _blocked.erase(event.index)
		_consume()
		return
	if _index>=0:
		if event.index!=_index:
			if event is InputEventScreenTouch and event.pressed: _blocked[event.index]=true
			_consume()
			return
		_continue(event)
		_consume()
		return
	if not _available() or not event is InputEventScreenTouch or not event.pressed:
		return
	var source: Control=_target(event.position)
	if source==null:
		return
	_consume() # 必须先截获，避免 BaseButton 的原生 ScreenTouch 再激活。
	_emulated_sequence=true
	if get_viewport().gui_is_dragging() or (source is BaseButton and source.disabled):
		_blocked[event.index]=true
		return
	_index=event.index
	_owner=weakref(source)
	var local: Vector2=source.get_global_transform_with_canvas().affine_inverse()*event.position
	if source is RiftBattleToken:
		source.touch_session=_hud._touch_session
		preload("res://scripts/rift/ui/battle/rift_battle_token_input.gd").press_raw(source,event.index,local)
	elif source is RiftBattlePointer:
		var localized: InputEventScreenTouch=event.duplicate()
		localized.position=local
		source._gui_input(localized)
	elif _hud._touch_session.claim(source):
		source.button_down.emit()
	# 分发器是唯一接收后续触点的节点；旧接口仍可用于独立探针。
	if is_instance_valid(source) and (source is RiftBattleToken or source is RiftBattlePointer):
		source.set_process_input(false)

func _continue(event: InputEvent) -> void:
	var source: Control=_owner.get_ref() as Control if _owner!=null else null
	var released: bool=event is InputEventScreenTouch and not event.pressed
	if not _available() or not is_instance_valid(source) or not _hud._touch_session.owns_press(source):
		_hud._touch_session.cancel()
		cancel()
		if released: _blocked.erase(event.index)
		return
	if released:
		_index=-1
		_owner=null # 先撤回捕获，提交可能切场或删除源。
	if source is RiftBattleToken or source is RiftBattlePointer:
		source._input(event)
	elif released:
		_hud._touch_session.release_press(source)
		var tap: bool=not event.canceled and not source.disabled and source==_target(event.position)
		source.button_up.emit()
		if tap and is_instance_valid(source): source.pressed.emit()

## 引擎可能在原始事件前后派发模拟鼠标；只吞本 HUD 捕获的模拟序列。
func _mouse(event: InputEvent) -> void:
	if event.device!=InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			_emulated_sequence=_index>=0 or (_available() and _target(event.position)!=null)
		if _emulated_sequence or _index>=0: _consume()
		if not event.pressed: _emulated_sequence=false
	elif _emulated_sequence or _index>=0:
		_consume()

func _consume() -> void:
	get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		cancel()
