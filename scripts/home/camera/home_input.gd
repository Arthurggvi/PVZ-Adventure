## 家园唯一指针仲裁器，界面、家具拖放和镜头手势互斥。
extends Node
class_name HomeInput

## 普通观察的选取结果；没有命中物件时为 null。
signal object_selected(object: HomeInteractable)
## 一次完整短按命中可见的园丁，由家园切换跟随镜头。
signal resident_selected
## 抓取进度通过屏幕锚点显示，负进度隐藏，持有后提示跟随指针。
signal grab_hint(screen: Vector2, progress: float, carrying: bool)
## 家园住户的射线选取、提起与落地操作。
const ResidentGesture = preload("res://scripts/home/character/home_resident_gesture.gd")
## 超过此移动距离才启动拖动，单位为视口逻辑像素。
const TAP_SLOP := 8.0
## 按住家具的识别时间（微秒）。先拖动超出容差则立即归属镜头。
const GRAB_HOLD_USEC := 220_000
## 短点不会闪出抓取提示，提示出现前的等待（微秒）。
const HINT_DELAY_USEC := 65_000
## 同一次动作中，镜头、编辑拖放和非编辑甩动各自独占指针。
enum Owner { ORBIT, WAITING, FURNITURE, VALIDATE_GRAB, TOSS, RESIDENT }

## 实际相机、编辑器和共享加载状态。
var rig: HomeCamera
var editor: HomeDecorEditor
var transition: Node
## 只读试铺沿用环绕和捏合识别，忽略物件短点及正式场景切换器。
var camera_only := false
## 非编辑模式中临时管理家具刚体的会话。
var playing: HomeFurniturePlay
## 只在实际布置了园丁的家园安装，试铺镜头继续使用原有输入。
var resident_gesture: ResidentGesture
## 缺水气泡与普通物件共用短点识别，只有同一气泡上的完整短点才能浇水。
var planting: HomePlantingFlow
## 房间被屏幕遮盖期间，界面可继续切房，世界指针暂时暂停。
var room_switching := false
## 当前指针起点、末端与等待选取期间的累计运动。
var _start := Vector2.ZERO
var _last := Vector2.ZERO
var _buffer := Vector2.ZERO
## 记录真实鼠标最近指向，使滚轮与镜头补间中的投影保持一致。
var _hover := Vector2.ZERO
var _tracks_mouse := false
## 手势归属和可能命中的原家具。
var _owner := Owner.ORBIT
var _press_object: HomeInteractable
## 按下时命中的缺水气泡身份，供松手后重新验证。
var _press_water := ""
## 已登记的真实触点。
var _touches: Dictionary[int, Vector2] = {}
## 鼠标、移动阈值与双指缩放状态。
var _mouse_down := false
var _dragged := false
var _pinching := false
## 极快手势在选取完成之前松手时暂存终点。
var _early_release := false
## 切房、失焦和换手时使旧选取失效。
var _pick_revision := 0
## 非编辑长按的起点时间（微秒），-1 表示此次手势不会变为抓取。
var _grab_started_usec := -1
## 是否已经在同步的物理帧对起点做过射线查询。
var _grab_checked := false
## 起点的真实家具，遮挡及房间变化后会重新核对。
var _grab_object: HomeInteractable
## 角色和家具共用长按时钟，一次按下只保留最近的一个目标。
var _grab_resident := false
## 已按足时间，仍需明确移动才能激活物理。
var _grab_ready := false
## 避免普通拖动重复发出隐藏视觉提示的信号。
var _hint_shown := false

## 没有待确认或正在持有的家具时不跑抓取时钟。
func _ready() -> void:
	set_physics_process(false)

## [param event] 是已归属世界的持续手势，跨越界面时仍能接到松手。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.device == InputEvent.DEVICE_ID_EMULATION \
			and not _touches.is_empty():
		# 第二指仍在场景内时，重新按下第一指不能由合成鼠标点到界面。
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_hover = event.position
		_tracks_mouse = not _blocks(_hover)
	if event is InputEventScreenTouch and not _touches.is_empty() and (event.pressed or _touches.has(event.index)):
		_unhandled_input(event)
	elif event is InputEventScreenDrag and _touches.has(event.index):
		_unhandled_input(event)
	elif _mouse_down and (event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed)):
		_unhandled_input(event)

## [param event] 是界面尚未消费的事件。过滤由触摸重复合成的鼠标事件。
func _unhandled_input(event: InputEvent) -> void:
	if room_switching or not is_instance_valid(rig) or (not camera_only and (not is_instance_valid(transition) or transition.busy)):
		cancel()
		return
	if event is InputEventScreenTouch:
		_touch(event)
	elif event is InputEventScreenDrag:
		_touch_drag(event)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		_mouse_button(event)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if _mouse_down:
			_move(event.position, event.relative)
			get_viewport().set_input_as_handled()
		elif editor != null and editor.carrying() and _touches.is_empty():
			editor.point_at(event.position)

## [param event] 接管世界触点，第二指进入时只做缩放。
func _touch(event: InputEventScreenTouch) -> void:
	if _mouse_down:
		return
	if event.pressed:
		if _touches.is_empty() and _blocks(event.position):
			return
		_tracks_mouse = false
		if _touches.is_empty():
			_start_gesture(event.position)
		_touches[event.index] = event.position
		if _touches.size() > 1:
			_pick_revision += 1
			_pinching = true
			if _owner == Owner.TOSS:
				playing.cancel_grab()
			if _owner == Owner.RESIDENT:
				resident_gesture.finish(false)
			if _owner in [Owner.TOSS, Owner.RESIDENT, Owner.VALIDATE_GRAB]:
				_owner = Owner.ORBIT
			_clear_grab()
			if editor != null:
				editor.interrupt(true)
	elif _touches.has(event.index):
		_touches.erase(event.index)
		if _touches.is_empty() and not _pinching:
			_finish(event.position, event.canceled)
	else:
		return
	get_viewport().set_input_as_handled()

## [param event] 为已接管触点的移动。同一捏合中的剩余单指不会放下家具。
func _touch_drag(event: InputEventScreenDrag) -> void:
	if not _touches.has(event.index):
		return
	if _touches.size() == 2:
		var indices := _touches.keys() # 另一指维持最后记录的位置。
		var other: Vector2 = _touches[indices[1] if indices[0] == event.index else indices[0]]
		var before: float = _touches[event.index].distance_to(other) # 前一采样的双指距离。
		var after: float = event.position.distance_to(other) # 当前双指距离。
		if before > 1.0:
			rig.zoom(after / before)
	elif _touches.size() == 1 and not _pinching:
		_move(event.position, event.relative)
	_touches[event.index] = event.position
	get_viewport().set_input_as_handled()

## [param event] 处理左键与滚轮。正在移动家具时，滚轮仍可调整取景。
func _mouse_button(event: InputEventMouseButton) -> void:
	if not _touches.is_empty():
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _blocks(event.position):
				return
			_mouse_down = true
			_start_gesture(event.position)
		elif _mouse_down:
			_mouse_down = false
			_finish(event.position, event.is_canceled())
		else:
			return
	elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not _blocks(event.position):
		if _owner in [Owner.TOSS, Owner.RESIDENT, Owner.VALIDATE_GRAB]:
			cancel()
		else:
			_clear_grab()
		_hover = event.position
		_tracks_mouse = true
		rig.zoom(1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12)
	else:
		return
	get_viewport().set_input_as_handled()

## [param position] 为新世界手势起点，先保持与物件的真实射线选取同步。
func _start_gesture(position: Vector2) -> void:
	_clear_grab()
	_pick_revision += 1
	_start = position
	_last = position
	_dragged = false
	_pinching = false
	_early_release = false
	_buffer = Vector2.ZERO
	_press_object = null
	_press_water = planting.water_target_at(position) if planting != null else ""
	_owner = Owner.ORBIT
	if editor != null and editor.active:
		if editor.carrying():
			_owner = Owner.FURNITURE
			editor.point_at(position)
		else:
			_owner = Owner.WAITING
			_resolve_owner(position, _pick_revision)
	elif not camera_only and editor != null and not PVZCheat.is_open() \
			and (resident_gesture != null or (playing != null and editor.available())):
		_grab_started_usec = Time.get_ticks_usec()
		set_physics_process(true)

## [param _delta] 由引擎提供。长按按单调真实时间计，查询只在物理帧执行。
func _physics_process(_delta: float) -> void:
	if room_switching or transition.busy or PVZCheat.is_open() or editor.active \
			or (_owner == Owner.TOSS and not editor.available()):
		cancel()
		return
	if _owner in [Owner.TOSS, Owner.RESIDENT, Owner.VALIDATE_GRAB] or _grab_started_usec < 0:
		return
	if not _grab_checked:
		_grab_checked = true
		var hit := _ray_hit(_start) # 墙体有实体遮挡时不会误抓到被挡的家具。
		_grab_object = _hit_object(hit)
		_grab_resident = hit.has("resident")
		if not _can_grab(hit):
			_clear_grab()
			return
	var elapsed := Time.get_ticks_usec() - _grab_started_usec # 先有一段稳定按压才能抢占拖动。
	if elapsed >= GRAB_HOLD_USEC:
		if not _can_grab(_ray_hit(_last)):
			_clear_grab()
			return
		_grab_ready = true
	if elapsed >= HINT_DELAY_USEC:
		_paint_grab(_last, clampf(float(elapsed) / GRAB_HOLD_USEC, 0.0, 1.0), false)

## [param hit] 必须仍命中起点的同一角色或家具，装修权限只约束可投掷的家具。
func _can_grab(hit: Dictionary) -> bool:
	if _grab_resident:
		return hit.has("resident")
	return is_instance_valid(_grab_object) and _hit_object(hit) == _grab_object \
			and playing != null and editor.available() and playing.can_grab(_grab_object)

## 清空尚未拖动的长按候选。已接管的家具和园丁保留中断保护。
func _clear_grab() -> void:
	_grab_started_usec = -1
	_grab_checked = false
	_grab_object = null
	_grab_resident = false
	_grab_ready = false
	if _hint_shown:
		_paint_grab(_last, -1.0, false)
	set_physics_process(_owner in [Owner.VALIDATE_GRAB, Owner.TOSS, Owner.RESIDENT])

## 在 [param point] 更新 [param progress]，负值隐藏。[param holding] 区分候选和牵引。
func _paint_grab(point: Vector2, progress: float, holding: bool) -> void:
	_hint_shown = progress >= 0.0
	grab_hint.emit(point, progress, holding)

## 在下一物理更新中确定 [param point] 上的家具。仅接纳当前 [param revision]。
func _resolve_owner(point: Vector2, revision: int) -> void:
	await get_tree().physics_frame
	if not is_inside_tree() or transition.busy or _pick_revision != revision or not editor.active:
		return
	_press_object = _ray_target(point)
	_owner = Owner.FURNITURE if _press_object != null else Owner.ORBIT
	if _dragged:
		_route_motion(_buffer)
	if _early_release:
		_finish(_last, false)

## [param position] 是当前可见指针，[param relative] 是本次位移。
func _move(position: Vector2, relative: Vector2) -> void:
	var previous := _last # 起拖前最后一个还在长按容差内的点。
	_last = position
	if not _dragged and _last.distance_to(_start) >= TAP_SLOP:
		_dragged = true
		if _grab_started_usec >= 0:
			if _grab_ready and not _blocks(position):
				_owner = Owner.VALIDATE_GRAB
				_confirm_grab(previous, _pick_revision)
			else:
				_clear_grab()
	if _dragged:
		_route_motion(relative)

## 由整个手势的归属者处理 [param relative]。等候选取只记录位移。
func _route_motion(relative: Vector2) -> void:
	match _owner:
		Owner.WAITING, Owner.VALIDATE_GRAB:
			_buffer += relative
		Owner.FURNITURE:
			if editor.carrying() or editor.begin_drag(_press_object, _start):
				editor.point_at(_last)
			else:
				_owner = Owner.ORBIT
				rig.orbit(relative)
		Owner.ORBIT:
			rig.orbit(relative)
		Owner.TOSS, Owner.RESIDENT:
			if get_viewport().get_visible_rect().has_point(_last) and not _blocks(_last):
				if _owner == Owner.RESIDENT:
					resident_gesture.move(_last)
					_paint_grab(_last, 1.0 if resident_gesture.can_drop else -1.0, true)
				else:
					playing.move_grab(_last)
					_paint_grab(_last, 1.0, true)
			elif _hint_shown:
				_paint_grab(_last, -1.0, false)

## [param point] 是越过容差前的指针坐标。[param revision] 用于拒绝中途中止的抓取。
## 已经移动的物件可能离开原指针，实际接管前再用当帧表面决定所有权和抓取偏移。
func _confirm_grab(point: Vector2, revision: int) -> void:
	await get_tree().physics_frame
	if not is_inside_tree() or revision != _pick_revision or _owner != Owner.VALIDATE_GRAB:
		return
	if room_switching or transition.busy or PVZCheat.is_open() or editor.active:
		cancel()
		return
	var hit := _ray_hit(point) # 使用起拖时仍在物体上的表面，而非过时的按下点。
	_owner = Owner.ORBIT
	if _can_grab(hit) and not _blocks(_last):
		if _grab_resident and resident_gesture.begin(hit.position):
			_owner = Owner.RESIDENT
		elif not _grab_resident and playing.begin_grab(_grab_object, hit.position):
			_owner = Owner.TOSS
	_clear_grab()
	_route_motion(_buffer)
	if _early_release:
		_finish(_last, false)

## 在 [param point] 结束整次手势，系统投递 [param canceled] 时不提交落点。
func _finish(point: Vector2, canceled: bool) -> void:
	if canceled:
		cancel()
		if editor != null:
			editor.interrupt()
		return
	if _owner in [Owner.WAITING, Owner.VALIDATE_GRAB] and _dragged:
		_early_release = true
		_last = point
		return
	_pick_revision += 1
	var ready_without_drag := _grab_ready # 长按到抓取提示再原地松手，不误开镜头特写。
	if _owner in [Owner.TOSS, Owner.RESIDENT]:
		var inside := not _blocks(point) and get_viewport().get_visible_rect().has_point(point) # 界面和视口外的松手撤回搬动。
		if _owner == Owner.RESIDENT:
			if inside:
				resident_gesture.move(point)
			resident_gesture.finish(inside)
		elif not inside:
			playing.cancel_grab()
		else:
			if not _last.is_equal_approx(point):
				playing.move_grab(point)
			playing.release_grab()
		_owner = Owner.ORBIT
		_clear_grab()
		return
	_clear_grab()
	if _owner == Owner.FURNITURE and editor.carrying():
		editor.drop_at(point)
	elif not camera_only and not ready_without_drag and not _dragged and point.distance_to(_start) < TAP_SLOP and not _blocks(point):
		_pick(point, _pick_revision, _press_water)

## 释放被中断的手势与延迟射线。
func cancel() -> void:
	_pick_revision += 1
	_touches.clear()
	_mouse_down = false
	_dragged = false
	_pinching = false
	_early_release = false
	_tracks_mouse = false
	_press_object = null
	_press_water = ""
	_owner = Owner.ORBIT
	_clear_grab()
	if resident_gesture != null:
		resident_gesture.finish(false)
	if playing != null:
		playing.cancel_grab()

## 相机的 [param eye] 已应用到实际投影。鼠标停住时同样更新手上物件。
func track_camera(eye: Vector3) -> void:
	if eye.is_finite() and _tracks_mouse and _touches.is_empty() and editor != null and editor.carrying():
		editor.point_at(_hover)

## [param point] 为屏幕坐标，两种家具手势都避开实际按钮和遮罩。
func _blocks(point: Vector2) -> bool:
	return editor != null and editor.blocks(point)

## 仅当前 [param revision] 可以用 [param point] 点选物件。[param water_id] 来自按下时的气泡。
func _pick(point: Vector2, revision: int, water_id: String) -> void:
	await get_tree().physics_frame
	if not is_inside_tree() or transition.busy or room_switching or revision != _pick_revision:
		return
	if not water_id.is_empty() and planting != null and not _blocks(point) and planting.try_water_tap(water_id, point):
		return
	var hit := _ray_hit(point) # 同一条视线只选中最靠前的表面。
	if hit.has("resident") and (point.is_equal_approx(_start) or _ray_hit(_start).has("resident")):
		resident_selected.emit()
		return
	var target := _hit_object(hit) # 没有家具身份时沿用原有的空地短点行为。
	if editor != null and editor.active:
		editor.select_object(target)
	else:
		object_selected.emit(target)

## 在同步后的物理帧查询 [param point]，只使用当前楼层的选取层。
func _ray_target(point: Vector2) -> HomeInteractable:
	return _hit_object(_ray_hit(point))

## [param point] 命中的表面包含抓取世界点及遮挡关系。
func _ray_hit(point: Vector2) -> Dictionary:
	var origin := rig.camera.project_ray_origin(point) # 采用当前画面而非目标相机。
	var endpoint := origin + rig.camera.project_ray_normal(point) * rig.camera.far * 1.35 # 覆盖透视远裁面的斜射线。
	var layer := HomeInteractable.ATTIC_LAYER if rig.upstairs else HomeInteractable.GROUND_LAYER
	var query := PhysicsRayQueryParameters3D.create(origin, endpoint, layer) # 排除另一楼层。
	var hit := rig.camera.get_world_3d().direct_space_state.intersect_ray(query) # 家具、墙面和栏杆均可遮挡园丁。
	if resident_gesture != null and not editor.active:
		var surface: Vector3 = resident_gesture.surface(origin, hit.get("position", endpoint)) # 只在最前面的实物之前拾取人物。
		if surface.is_finite():
			return {"resident": true, "position": surface}
	return hit

## [param hit] 命中墙体时没有家具身份，所有手势共用该解析。
static func _hit_object(hit: Dictionary) -> HomeInteractable:
	var collider: Object = hit.get("collider") # 固定墙体没有物件标记。
	if is_instance_valid(collider) and collider.has_meta(&"home_object"):
		return collider.get_meta(&"home_object") as HomeInteractable
	return null
