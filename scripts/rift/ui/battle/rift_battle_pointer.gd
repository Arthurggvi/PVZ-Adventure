## 战场统一指针：一次手势只有一次提交，长按检查不会在释放时投放。
extends Control
class_name RiftBattlePointer
## 本场操作接口与拖放域。
var port: RiftBattleUiPort
var scope: int=0
var touch_session: RiftBattleTokenTouch
## 显式手持身份与真实格预览。
var held: String=""
var aim: RiftBattleAim
var _cell: PlantCell
## 当前按下的位置、时间和本体。
var _down_at: Vector2=Vector2.INF
var _down_ms: int=0
var _pressed_uid: String=""
## 已消费的查看/拖放与原生拖放来源。
var _consumed: bool=false
var _owns_drag: bool=false
var _drag_target: String=""
## 唯一触点及合成鼠标去重截止时间。
var _touch_id: int=-1
var _touch_until: int=0
var _touch_at: Vector2=Vector2.ZERO
var _touch_drag: bool=false
## 悬停投影独立于动作提交。
var _inspection: RiftBattleInspection=RiftBattleInspection.new()
## 长浮签的滚动检查仍属于同一查看手势。
var tooltip: RiftBattleTooltip
## 所有动作和浮签由同一HUD接收。
signal focus_requested(uid: String)
signal inspected(data: Dictionary,rect: Rect2)
signal inspection_ended
signal cancel_requested
signal drag_began(data: Dictionary)
signal drag_finished(success: bool)

## [param bridge] 本场接口，[param domain] 同场身份。
func setup(bridge: RiftBattleUiPort,domain: int) -> void:
	port=bridge
	scope=domain
	mouse_filter=Control.MOUSE_FILTER_PASS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	aim=RiftBattleAim.new()
	aim.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(aim)
	aim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	aim.hide()
	set_process_input(false)
## [param at] 本地命中点，原生右上菜单与倍速永远可达。
func _has_point(at: Vector2) -> bool:
	return Rect2(Vector2.ZERO,size).has_point(at) and not (at.x>=size.x-112 and at.y<86)
## [param uid] 显式拿起/放下；不跟随下一张卡。
func hold(uid: String) -> void:
	held=uid
	_cell=null
	_inspection.reset(self)
	if uid.is_empty(): aim.clear()
	else: _aim_at(get_global_mouse_position())
## 清除窗口失焦、模态打开后的在途接触。
func cancel_gesture() -> void:
	if touch_session!=null: touch_session.release_press(self)
	if get_viewport().gui_is_dragging(): get_viewport().gui_cancel_drag()
	if _touch_drag: _touch_drag=false; drag_finished.emit(false)
	_down_at=Vector2.INF
	_touch_id=-1
	set_process_input(false)
	_touch_drag=false
	_consumed=true
	_drag_target=""
	hold("")
func cancel_raw_press() -> void:
	cancel_gesture()

## [param point] 画布坐标，仅换格时请求真实预检。
func _aim_at(point: Vector2) -> void:
	if held.is_empty() or port.finished(): return
	var next: PlantCell=port.cell_at(point) # 真实候选格。
	if next==_cell: return
	_cell=next
	aim.present(port.build,held,next,port.preview_placement(held,next) if next!=null else {})
## [param event] 触点拥有自己的完整生命周期，不受第二指打断。
func _gui_input(event: InputEvent) -> void:
	if port==null or port.finished() or port.modal_open(): return
	if (event is InputEventScreenTouch or event is InputEventScreenDrag) and (get_viewport().gui_is_dragging() or (touch_session!=null and (touch_session.active() or touch_session.blocked_for(self)))):
		return
	if event is InputEventMouseButton and (_touch_id>=0 or Time.get_ticks_msec()<_touch_until): return
	if event is InputEventMouseMotion:
		if _touch_id<0: _aim_at(event.global_position)
	elif event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
			cancel_gesture()
			cancel_requested.emit()
			accept_event()
		elif event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed: _begin(event.global_position)
			else: _release(event.global_position)
			accept_event()
	elif event is InputEventScreenTouch:
		if event.pressed and _touch_id<0:
			if touch_session!=null and not touch_session.claim(self): return
			_touch_id=event.index
			_touch_at=get_global_transform_with_canvas()*event.position
			_begin(_touch_at)
			set_process_input(true)
		_touch_until=Time.get_ticks_msec()+450
		accept_event()

## 已捕获的棋盘触点在全局输入层收到释放，即使手指已越过棋盘或离开 HUD。
func _input(event: InputEvent) -> void:
	if _touch_id<0: return
	if event is InputEventScreenDrag and event.index==_touch_id:
		_guard_hold()
		_touch_at=event.position
		if not _touch_drag and not _consumed and held.is_empty() and not port.fighting() and not _pressed_uid.is_empty() and _touch_at.distance_to(_down_at)>12:
			_touch_drag=true
			_consumed=true
			hold(_pressed_uid)
			drag_began.emit(_payload())
		if _touch_drag and touch_session!=null: touch_session.route_pressed(self,_touch_at,_payload(),false)
		else: _aim_at(_touch_at)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch and not event.pressed and event.index==_touch_id:
		if event.canceled: cancel_gesture(); cancel_requested.emit()
		else: _release(event.position,true)
		_touch_id=-1
		set_process_input(false)
		if touch_session!=null: touch_session.release_press(self)
		_touch_until=Time.get_ticks_msec()+450
		get_viewport().set_input_as_handled()
## [param point] 按下只记录对象，不隐式回收。
func _begin(point: Vector2) -> void:
	_down_at=point
	_down_ms=Time.get_ticks_msec()
	_consumed=false
	_pressed_uid=port.plant_uid_at(point)
	_aim_at(point)
## [param point] 最终落点，[param touch] 标识独立触点；长按门禁不依赖采样帧率。
func _release(point: Vector2,touch: bool=false) -> void:
	if not _down_at.is_finite(): return
	var moved: bool=point.distance_to(_down_at)>12 # 与点按区分。
	var long_press: bool=not moved and Time.get_ticks_msec()-_down_ms>=380 # 即使掉帧也禁止长按误放。
	_down_at=Vector2.INF
	if _touch_drag:
		_touch_drag=false
		var accepted: bool=touch_session.route_pressed(self,point,_payload(),true) if touch_session!=null else (port.recall(_pressed_uid) if point.y<78 else _deploy(_pressed_uid,port.cell_at(point)))
		drag_finished.emit(accepted)
		return
	if long_press and not _consumed:
		_inspection.show_at(self,point,true)
		_consumed=true
	if _consumed or moved: return
	if not held.is_empty(): _deploy(held,port.cell_at(point))
	elif not _pressed_uid.is_empty(): focus_requested.emit(_pressed_uid)
	elif touch: _inspection.show_at(self,point,false)
	else: inspection_ended.emit()
## [param uid] 身份，[param cell] 实际落点；失败留下手持并反馈，不伪造成功。
func _deploy(uid: String,cell: PlantCell) -> bool:
	if cell!=null and port.deploy(uid,cell): return true
	_cell=null
	if cell!=null: _aim_at(port.cell_center(cell.cell_id))
	RiftUiFeedback.cue(self,"error")
	aim.reject()
	return false
## 当前按下本体的稳定拖放载荷。
func _payload() -> Dictionary:
	return {"rift_scope":scope,"kind":"base","uid":_pressed_uid,"owner":"","slot":-1}
## [param _at] 原生鼠标拖放入口，仅备战常驻体可移位。
func _get_drag_data(_at: Vector2) -> Variant:
	_guard_hold()
	if port==null or port.modal_open() or port.fighting() or _consumed or _pressed_uid.is_empty(): return null
	_consumed=true
	_owns_drag=true
	var ghost: TextureRect=TextureRect.new() # 不创建玩法实体。
	ghost.texture=RiftUiArt.texture(RiftUiArt.card_key(port.build,port.build.inventory.card(_pressed_uid)))
	ghost.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	ghost.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ghost.size=Vector2(68,68)
	ghost.modulate.a=0.8
	set_drag_preview(ghost)
	drag_began.emit(_payload())
	return _payload()
## 长按已满而采样帧尚未来到时，起拖也须让位于检查。
func _guard_hold() -> void:
	if _down_at.is_finite() and not _consumed and Time.get_ticks_msec()-_down_ms>=380:
		_consumed=true
		_inspection.show_at(self,_down_at,true)
## [param at] 本地落点，[param value] 同场物件；同株只打开一次，不猜弹槽。
func _can_drop_data(at: Vector2,value: Variant) -> bool:
	return preview_drop(get_global_transform_with_canvas()*at,value) if value is Dictionary else false

## 鼠标和触屏共用同一视口坐标候选。
func preview_drop(point: Vector2,value: Dictionary) -> bool:
	if port==null or port.finished() or port.modal_open() or int(value.get("rift_scope",-1))!=scope: return false
	var kind: String=str(value.get("kind","")) # 当前物件语义。
	if port.fighting() and kind!="ash": return false
	if kind in ["ammo","slot"]:
		var target: String=port.plant_uid_at(point) # 真实目标身份。
		if not target.is_empty() and target!=_drag_target:
			_drag_target=target
			focus_requested.emit(target)
		return false
	if not kind in ["base","ash"]: return false
	if held!=str(value.uid): hold(str(value.uid))
	_aim_at(point)
	return _cell!=null and bool(aim._candidate.get("allowed",false))
## [param at] 最终落点，[param value] 固定身份；二次验真提交。
func _drop_data(at: Vector2,value: Variant) -> void:
	if value is Dictionary: commit_drop(get_global_transform_with_canvas()*at,value)

## 释放时重新检查阶段、身份和地块；不使用可能过时的悬停结果。
func commit_drop(point: Vector2,value: Dictionary) -> bool:
	if port==null or port.finished() or port.modal_open() or int(value.get("rift_scope",-1))!=scope or not str(value.get("kind","")) in ["base","ash"]:
		return false
	if port.fighting() and str(value.kind)!="ash": return false
	return _deploy(str(value.uid),port.cell_at(point))
## [param what] 仅拖放源发结束，避免每个Token和世界重复结束。
func _notification(what: int) -> void:
	if what==NOTIFICATION_DRAG_END and is_inside_tree():
		_down_at=Vector2.INF
		_drag_target=""
		if _owns_drag:
			_owns_drag=false
			drag_finished.emit(get_viewport().gui_is_drag_successful())
## [param delta] 低频读取真实命中和词条，不逐帧创建卡。
func _process(delta: float) -> void:
	if port!=null and not port.finished() and not port.modal_open(): _inspection.step(self,delta)
