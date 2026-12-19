## 家园游玩物理的临时所有者。只在首个家具被拖动时建立该房间的碰撞空间。
extends Node
class_name HomeFurniturePlay

## 当前所见房间是否存在可复位物件发生变化。
signal changed
## 真正搬起 [param piece] 前通知住户退出占用；物理预览不会把坐着的人一并带走。
signal furniture_grabbed(piece: HomeInteractable)

## 牵引时家具底座略离地，让手势与常规环绕更容易区分。
const LIFT := .14
## 停住超过该微秒数再松手时，不借用已过时的甩动速度。
const FLICK_AGE_USEC := 120_000
## 房间墙、楼板碰撞厚度，单位米。
const WALL_DEPTH := .46
## 沿游玩刚体的实际形状检测园丁是否受到玩家的撞击。
const ResidentImpact = preload("res://scripts/home/character/home_resident_impact.gd")
## 现有取景和房间装配的权威来源。
var _world: HomeStarterWorld
## 射线使用当前镜头，用指针抓取那一面的高度构造投影平面。
var _camera: Camera3D
## 只包含发生过游玩移动的家具。尚未活动的其他物件继续使用原模型与静态碰撞。
var _bodies: Dictionary[HomeInteractable, HomeTossBody] = {}
## 用于物理而不参与射线或显示的房间地面和边界。
var _cages: Dictionary[StringName, StaticBody3D] = {}
## 当前手势尚未松手的刚体。
var _held: HomeTossBody
## 只有正式家园装配了园丁，才登记手势的撞击资格。
var _impact: ResidentImpact
## 本次抓取之前已经偏离布置的件，取消时只撤回这次抓取。
var _held_was_loose := false
## 持有前的世界姿态和速度，用于手势被系统中断时恢复。
var _before := Transform3D.IDENTITY
var _before_velocity := Vector3.ZERO
var _before_spin := Vector3.ZERO
## 这次随承载件进入物理、之前尚在正式台面上的物品。
var _new_dependents: Array[HomeInteractable] = []
## 固定在实际点击高度的水平投影面。
var _plane := Plane(Vector3.UP)
## 指针落点到家具底座的世界偏移。
var _grab_offset := Vector3.ZERO
## 用于采样速度的原始投影。即使室内牵引目标已贴墙，也能识别继续往外的甩动。
var _pointer_world := Vector3.ZERO
## 最近输入的水平世界速度和时间，用作松手冲量。
var _pointer_velocity := Vector3.ZERO
var _last_move_usec := 0

## [param world] 管理已显示家具，[param camera] 是现有的透视相机。
func configure(world: HomeStarterWorld, camera: Camera3D) -> void:
	_world = world
	_camera = camera
	_world.furnishings.layout_applying.connect(_before_layout_apply)

## 正式家园首次装配 [param resident] 后，把其受击交给现有抓取手势。
func watch_resident(resident: ResidentImpact.Resident) -> void:
	_impact = ResidentImpact.new(_world, resident)
	add_child(_impact)
	furniture_grabbed.connect(resident.furniture_will_move)

## [param object] 必须是当前显示房间中实际摆放的物件。
func can_grab(object: HomeInteractable) -> bool:
	return _world.furnishings.contains(object) and object.visible and _world.room_in_view(object.room_id) \
			and HomeDecorLayout.Mount.kind(object.definition.asset_id).is_empty()

## [param object] 从真实 [param hit] 点抓取。只有手势已确认发生拖动才会调用。
func begin_grab(object: HomeInteractable, hit: Vector3) -> bool:
	if is_instance_valid(_held) or not can_grab(object):
		return false
	furniture_grabbed.emit(object)
	var id := object.room_id # 使用初始所在房间的完整物理边界。
	_ensure_room(id)
	_held_was_loose = _bodies.has(object)
	_held = _activate(object)
	_before = _held.global_transform
	_before_velocity = _held.linear_velocity
	_before_spin = _held.angular_velocity
	_new_dependents.clear()
	for dependent: HomeInteractable in _world.furnishings.room_pieces(id): # 台面离开时物件可随重力落下。
		if dependent.support_id == String(object.object_id) and not _bodies.has(dependent):
			_activate(dependent)
			_new_dependents.append(dependent)
	_world.furnishings.refresh_render_batches()
	_plane = Plane(Vector3.UP, hit.y)
	_grab_offset = _before.origin - hit + Vector3.UP * LIFT
	_pointer_world = _before.origin + Vector3.UP * LIFT
	_pointer_velocity = Vector3.ZERO
	_last_move_usec = Time.get_ticks_usec() - 17_000
	_held.pull_to(_pointer_world)
	if _impact != null:
		_impact.begin(_held)
	changed.emit()
	return true

## [param screen] 为已归属家具的指针坐标，以实际透视和点击高度计算目标。
func move_grab(screen: Vector2) -> void:
	if not is_instance_valid(_held):
		return
	var hit: Variant = _plane.intersects_ray(_camera.project_ray_origin(screen), _camera.project_ray_normal(screen)) # 平行时保留上一次目标。
	if not hit is Vector3:
		return
	var next: Vector3 = hit + _grab_offset # 固定抓在同一个物件部位。
	var now := Time.get_ticks_usec() # 使用实际指针时间，避免低帧率时甩动忽快忽慢。
	var step := maxf(.012, float(now - _last_move_usec) * .000001) # 极近的输入事件不制造过大的瞬时速度。
	var velocity := (next - _pointer_world) / step # 先采样原投影速度，碰到墙后仍能识别外甩。
	velocity.y = 0.0
	_pointer_velocity = _pointer_velocity.lerp(velocity.limit_length(13.0), 1.0 - exp(-34.0 * step))
	_last_move_usec = now
	_pointer_world = next
	var room := _world.room(_held.piece.room_id) # 视角变化不改变物理所属房间。
	var extent := HomeStarterLayout.interior_floor(_held.piece.room_id) # 只限制牵引目标，真正停靠由碰撞处理。
	var local := room.to_local(next) # 房间局部米制坐标。
	local.x = clampf(local.x, extent.position.x, extent.end.x)
	local.z = clampf(local.z, extent.position.y, extent.end.y)
	_held.pull_to(room.to_global(local))

## 松手后从最近一次实际移动推导甩动速度，停住再放时让家具自然下落。
func release_grab() -> void:
	if not is_instance_valid(_held):
		return
	var velocity := Vector3.ZERO # 默认没有抛出冲量。
	if Time.get_ticks_usec() - _last_move_usec <= FLICK_AGE_USEC:
		var live := _held.linear_velocity # 合入刚体实际取得的少量运动方向。
		live.y = 0.0
		velocity = _pointer_velocity * .75 + live * .23
	var thrown := _held.launch(velocity) # 仅真实甩出的家具在短暂飞行中继续参与撞击。
	if _impact != null:
		_impact.release(thrown)
	_held = null
	_new_dependents.clear()

## 双指缩放、切房、界面阻挡或失焦会撤回尚未松手的这次操作。
func cancel_grab() -> void:
	if _impact != null:
		_impact.clear()
	if not is_instance_valid(_held):
		return
	var object := _held.piece # 先取身份，再同步其批次及原房间。
	var id := object.room_id # 确认没有其他活动件再释放碰撞空间。
	if _held_was_loose:
		_held.resume_from(_before, _before_velocity, _before_spin)
	else:
		_restore(object)
	_held = null
	for dependent: HomeInteractable in _new_dependents: # 取消牵引也恢复尚未甩出的台面物件。
		_restore(dependent)
	_new_dependents.clear()
	_release_unused_rooms(id)
	_world.furnishings.refresh_render_batches()
	changed.emit()

## 返回当前房间（总览时为可见的一楼）是否包含临时移动过的家具。
func needs_reset() -> bool:
	for object: HomeInteractable in _bodies: # 同一视图集合由房间宿主提供。
		if _world.room_in_view(object.room_id):
			return true
	return false

## [param rooms] 是运镜交接中新装配的区域。阁楼开通也会增加客厅内的实体楼梯。
func rooms_mounted(rooms: Array[StringName]) -> void:
	if &"attic" in rooms and _cages.has(HomeStarterLayout.LIVING_ID):
		_world.copy_play_obstacles(HomeStarterLayout.LIVING_ID, _cages[HomeStarterLayout.LIVING_ID])

## [param visible_only] 决定只整理当前所见范围还是进入编辑前恢复全部房间。
## 返回已经归位的世界锚点，让界面提示不必读物理内部状态。
func reset(visible_only: bool = true) -> Array[Vector3]:
	cancel_grab()
	var positions: Array[Vector3] = [] # 只报告实际归位的家具。
	if _bodies.is_empty():
		return positions
	var rooms: Dictionary[StringName, bool] = {} # 批量还原后，每房只清理一次碰撞空间。
	for object: HomeInteractable in _bodies.keys(): # 遍历键副本，允许移除动态记录。
		if visible_only and not _world.room_in_view(object.room_id):
			continue
		rooms[object.room_id] = true
		var point := _restore(object) # 世界坐标供操作提示定位。
		if point.is_finite():
			positions.append(point)
	for id: StringName in rooms: # 这里只回收本帧恢复的房间。
		_release_unused_rooms(id)
	if not rooms.is_empty():
		_world.furnishings.refresh_render_batches()
		changed.emit()
	return positions

## 正式布置被重新同步前移交家具节点，避免把临时姿态应用到编辑会话。
func _before_layout_apply() -> void:
	reset(false)

## 启用 [param object] 的临时刚体。之前启动的同一实例可被再次甩动。
func _activate(object: HomeInteractable) -> HomeTossBody:
	if _bodies.has(object):
		return _bodies[object]
	var id := object.room_id # 对齐已缓存的房间地板、门槛及墙面。
	var body := HomeTossBody.new() # 一件家具仅建立一个刚体。
	body.mount(object, _world.room(id), HomeStarterLayout.interior_floor(id), _height(id), _layer(id))
	_bodies[object] = body
	return body

## 将 [param object] 从临时物理移回摆放锚点。其原房间仍有其他物件时临时作为静态障碍。
func _restore(object: HomeInteractable) -> Vector3:
	var body: HomeTossBody = _bodies.get(object) # 待清理项由游玩会话统一持有。
	if body == null:
		return Vector3.INF
	_bodies.erase(object)
	return body.restore(_obstacle_layer(object))

## [param id] 首次发生游玩时制作一套地坪和四壁，保留镜头切墙时的反弹。
func _ensure_room(id: StringName) -> void:
	if _cages.has(id):
		return
	var room := _world.room(id) # 地面、阁楼及各个扩建房间的实际坐标。
	var floor := HomeStarterLayout.interior_floor(id) # 用摆放系统已确认的室内净空。
	var ceiling := _height(id) # 碰撞壳覆盖家具可达到的任意高度。
	var cage := StaticBody3D.new() # 楼板和四壁只占一个静态代理。
	cage.name = &"PlayRoomBoundary"
	cage.collision_layer = _layer(id)
	cage.collision_mask = 0
	room.add_child(cage)
	_cages[id] = cage
	var center := floor.get_center() # XZ 平面内的净空中心。
	var width := floor.size.x + 2.0 * WALL_DEPTH # 壳体角部相互搭接，阻止高速斜线穿角。
	_add_box(cage, Vector3(center.x, -WALL_DEPTH * .5, center.y), Vector3(width, WALL_DEPTH, floor.size.y + 2.0 * WALL_DEPTH))
	_add_box(cage, Vector3(center.x, ceiling + WALL_DEPTH * .5, center.y), Vector3(width, WALL_DEPTH, floor.size.y + 2.0 * WALL_DEPTH))
	for direction: float in [-1.0, 1.0]: # 两对墙体的内侧恰好接到地坪边沿。
		_add_box(cage, Vector3(center.x + direction * (floor.size.x + WALL_DEPTH) * .5, ceiling * .5, center.y),
				Vector3(WALL_DEPTH, ceiling, floor.size.y))
		_add_box(cage, Vector3(center.x, ceiling * .5, center.y + direction * (floor.size.y + WALL_DEPTH) * .5),
				Vector3(width, ceiling, WALL_DEPTH))
	_world.copy_play_obstacles(id, cage)
	for object: HomeInteractable in _world.furnishings.room_pieces(id): # 静止家具沿用原有碰撞盒。
		object.set_play_state(false, _obstacle_layer(object))

## [param cage] 接收一个以 [param center] 和 [param size] 描述的局部碰撞盒。
static func _add_box(cage: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var bounds := BoxShape3D.new() # 一间墙面只用简单的凸体。
	bounds.size = size
	var shape := CollisionShape3D.new() # 与静态壳体共享局部坐标。
	shape.shape = bounds
	shape.position = center
	cage.add_child(shape)

## [param id] 已无临时物件时解除其次级碰撞层。
func _release_unused_rooms(id: StringName) -> void:
	for object: HomeInteractable in _bodies: # 仍有其他临时物件的房间继续保持反弹。
		if object.room_id == id:
			return
	if _cages.has(id):
		if _impact != null:
			_impact.release_room(id)
		var cage := _cages[id] # 先退出求解，后由节点树回收。
		cage.collision_layer = 0
		cage.queue_free()
		_cages.erase(id)
	for object: HomeInteractable in _world.furnishings.room_pieces(id): # 普通观察只保留射线层。
		object.set_play_state(false, 0)

## 返回 [param id] 的独有物理位。前两位保留给现有楼层射线。
static func _layer(id: StringName) -> int:
	return 1 << (2 + HomeStarterLayout.ROOM_NAMES.keys().find(id))

## [param object] 的静态碰撞位。平铺织毯允许家具贴地滑过。
static func _obstacle_layer(object: HomeInteractable) -> int:
	return 0 if object.structure_proxy or HomeDecorCatalog.ASSETS[object.definition.asset_id].get("rug", false) else _layer(object.room_id)

## [param id] 是室内房间，返回防越界碰撞壳的高度，单位米。
static func _height(id: StringName) -> float:
	return 2.86 if id == &"attic" else 3.18
