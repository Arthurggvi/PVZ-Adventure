## 暂时接管一件已摆家具的刚体。原模型、交互代理和最终归位姿态随实例保留。
extends RigidBody3D
class_name HomeTossBody

## 屏幕牵引换算为速度的响应系数。
const PULL_RESPONSE := 24.0
## 牵引速度上限（米每秒），由碰撞求解器限制实际移动。
const PULL_SPEED := 8.0
## 接触产生的速度和自转上限，防止极小碰撞体在狭窄位置被弹飞。
const TOP_SPEED := 9.0
const SPIN_LIMIT := 8.0
## 房间物理位向高位错开八位，作为同一间房的园丁碰撞层；两层之间能相互推动。
const RESIDENT_SHIFT := 8

## 复用的家具实例及原持有节点。
var piece: HomeInteractable
var _holder: Node3D
## 本次进入物理之前保存的房间局部布置。
var _arranged := Transform3D.IDENTITY
## 物理逐步追赶的世界目标。
var _pull_goal := Vector3.ZERO
## 牵引时锁住三个旋转轴，松手才让物件受力滚动。
var _pulling := false
## 拾取层以外的求解用安全空间，采用房间局部米制坐标。
var _room_inverse := Transform3D.IDENTITY
var _permitted := AABB()
## 穿透保险回退到最后一个有效世界姿态。
var _last_inside := Transform3D.IDENTITY
## 由模型体量换算的抛出速度倍率。轻件更容易甩动。
var _throw_response := 1.0

## 由 [param layer] 派生园丁在同一房间的实体碰撞位，保留各个房间之间的隔离。
static func resident_layer(layer: int) -> int:
	return layer << RESIDENT_SHIFT

## [param object] 是正式家具，[param room] 的 [param floor] 为室内净空，[param height] 为顶界标高。
## [param layer] 是当前房间独用的物理碰撞位，不和镜头射线位混用。
func mount(object: HomeInteractable, room: Node3D, floor: Rect2, height: float, layer: int) -> void:
	piece = object
	_holder = object.get_parent() as Node3D
	_arranged = object.transform
	_room_inverse = room.global_transform.affine_inverse()
	_permitted = AABB(Vector3(floor.position.x - .36, -.42, floor.position.y - .36),
			Vector3(floor.size.x + .72, height + .85, floor.size.y + .72))
	name = "Toss_%s" % object.object_id
	collision_layer = layer
	collision_mask = layer | resident_layer(layer)
	continuous_cd = true
	var extent := object.definition.hit_size # 以既有选取包络估算体量，不读网格顶点。
	var volume := extent.x * extent.y * extent.z # 只用于游戏内手感，单位为立方米。
	mass = clampf(.65 + 3.6 * volume, .75, 12.0)
	_throw_response = clampf(1.12 - .07 * mass, .62, 1.06)
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = .52
	angular_damp = 1.10
	var contact := PhysicsMaterial.new() # 隔离不同家具的反弹，材质不改变渲染侧资源。
	contact.friction = .53
	contact.bounce = .44 if volume >= .06 else .32
	physics_material_override = contact
	transform = _arranged
	object.copy_play_shapes(self)
	_holder.add_child(self)
	_last_inside = global_transform
	object.set_play_state(true, 0)
	object.reparent(self, false)
	object.transform = Transform3D.IDENTITY

## 把 [param goal] 设为待追赶的世界坐标；刚体由现有碰撞求解器移动。
func pull_to(goal: Vector3) -> void:
	_pull_goal = goal
	if not _pulling:
		_pulling = true
		gravity_scale = 0.0
		can_sleep = false
		axis_lock_angular_x = true
		axis_lock_angular_y = true
		axis_lock_angular_z = true
		sleeping = false

## [param movement] 是近期手势的水平世界速度。小动作自然落地，确认甩出并叠加翻滚时返回真。
func launch(movement: Vector3) -> bool:
	_end_pull()
	var along := (movement * _throw_response).limit_length(TOP_SPEED * .86) # 限制瞬时冲量和穿透风险。
	var pace := along.length() # 米每秒，用于控制轻微上扬和旋转量。
	linear_velocity = along
	var thrown := pace >= .72 # 以实际到达家具的速度区分松放和甩出。
	if thrown:
		linear_velocity.y = minf(1.42, pace * .21)
		angular_velocity = Vector3.UP.cross(along) * .66 + Vector3.UP * minf(.60, pace * .09)
	sleeping = false
	return thrown

## 中止重新抓取时恢复 [param pose]、[param velocity] 与 [param spin]，保留之前那次真实物理运动。
func resume_from(pose: Transform3D, velocity: Vector3, spin: Vector3) -> void:
	_end_pull()
	global_transform = pose
	_last_inside = pose
	linear_velocity = velocity
	angular_velocity = spin
	sleeping = false

## 恢复引擎的重力及翻转约束。
func _end_pull() -> void:
	_pulling = false
	can_sleep = true
	gravity_scale = 1.0
	axis_lock_angular_x = false
	axis_lock_angular_y = false
	axis_lock_angular_z = false
	angular_velocity = Vector3.ZERO

## 在原本的布置姿态归还家具。[param layer] 是归位后作为静止障碍的碰撞位。
func restore(layer: int) -> Vector3:
	freeze = true
	collision_layer = 0
	collision_mask = 0
	if not is_instance_valid(piece) or not is_instance_valid(_holder):
		queue_free()
		return Vector3.INF
	piece.reparent(_holder, false)
	piece.transform = _arranged
	piece.set_play_state(false, layer)
	var point := piece.focus_position() # 提供归位提示锚点，不参与存档。
	queue_free()
	return point

## [param state] 为引擎的单步物理状态；牵引、限速与越界回退都在求解的同一步完成。
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not _permitted.has_point(_room_inverse * state.transform.origin):
		state.transform = _last_inside
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		return
	_last_inside = state.transform
	if _pulling:
		state.linear_velocity = ((_pull_goal - state.transform.origin) * PULL_RESPONSE).limit_length(PULL_SPEED)
		state.angular_velocity = Vector3.ZERO
	else:
		state.linear_velocity = state.linear_velocity.limit_length(TOP_SPEED)
		state.angular_velocity = state.angular_velocity.limit_length(SPIN_LIMIT)
