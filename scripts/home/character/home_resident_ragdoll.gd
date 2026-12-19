## 只在家具手势期间挂到封板园丁的骨架。十一块带关节的刚体先随动作，再接管同一副蒙皮。
extends PhysicalBoneSimulator3D

## 物理落地、收腿和起身都已结束，交回原角色的表情和行动。
signal stood_up
## 落地后准备收腿，[param pelvis] 是实际骨盆关节在世界中的位置，宿主在附近选择站立净空。
signal getting_up(pelvis: Vector3)

## 起身时先屈膝撑住，再从该姿势伸腿站直。
const RisePose = preload("res://scripts/home/character/home_resident_rise.gd")
## 腰部所在骨骼，连接大腿与上身。
const HIPS := &"J_Bip_C_Hips"
## 胸部所在骨骼，狭窄梯段仅放开它和它的子骨。
const CHEST := &"J_Bip_C_Chest"
## 进入物理后的最短失衡时间，单位秒。
const FALL_TIME := .65
## 被牵引中的家具持续推动也会开始自救，单位秒。
const MAX_FALL_TIME := 1.06
## 从倒地到站直的时间，单位秒。
const RISE_TIME := .93

## 从失去平衡开始到双脚重新站稳均为真。仅供家具检测的直立碰撞不占用生活动作。
var reacting := false
## 当前房间的地坪、结构与家具共同使用的物理层。
var _room_layer := 0
## 胸部是观察落地速度和沿来力失去平衡的支点。
var _chest: PhysicalBone3D
## 物理骨盆用于取得落地后的实际关节位置。
var _hips: PhysicalBone3D
## 摄影机和触摸始终使用封板角色的同一个上胸关节。
var _upper_chest := -1
## 实际画面胸口（世界坐标），包含骨骼修改器的最终混合。
var chest_world := Vector3.ZERO
## 从刚体接管开始计时，单位秒。
var _fall_age := 0.0
## 负数表示尚未开始起身，之后记录起身经过的秒数。
var _rise_age := -1.0
## 起身阶段短暂挂在物理混合前方的屈膝动作。
var _rise: RisePose


## [param layer] 是这件家具的房间物理层。初始碰撞体随当前动画，普通观察时整个节点会释放。
func prepare(layer: int) -> void:
	_room_layer = layer
	set_physics_process(false)
	var rig := get_skeleton() # 已进入树的正式骨架，使用命中前的实际姿势安放关节。
	_upper_chest = rig.find_bone(&"J_Bip_C_UpperChest")
	_hips = _add_segment(HIPS, Vector3.DOWN * .14, .105, 2.0, 0.0)
	_chest = _add_segment(CHEST, _span(CHEST, &"J_Bip_C_Neck"), .092, 1.8, 26.0)
	_add_segment(&"J_Bip_C_Head", Vector3.UP * .34, .132, 1.0, 25.0)
	for side: String in ["L", "R"]: # 两边的肩、肘、髋和膝分别接受碰撞。
		var prefix := "J_Bip_%s_" % side # 左右骨骼共用原模型命名。
		var arm := StringName(prefix + "UpperArm") # 肩到肘。
		var forearm := StringName(prefix + "LowerArm") # 肘到手。
		var thigh := StringName(prefix + "UpperLeg") # 髋到膝。
		var shin := StringName(prefix + "LowerLeg") # 膝到鞋底。
		_add_segment(arm, _span(arm, forearm), .05, .36, 55.0)
		_add_segment(forearm, _span(forearm, StringName(prefix + "Hand")) * 1.13, .044, .26, 48.0)
		_add_segment(thigh, _span(thigh, shin), .068, .77, 43.0)
		_add_segment(shin, _span(shin, StringName(prefix + "Foot")), .055, .52, 38.0)
	rig.skeleton_updated.connect(_sample_chest)
	_sample_chest()


## 返回当前骨架坐标中从 [param start] 到 [param finish] 的骨段向量。
func _span(start: StringName, finish: StringName) -> Vector3:
	var rig := get_skeleton() # 两个关节属于同一副实例骨架。
	return rig.get_bone_global_pose(rig.find_bone(finish)).origin - rig.get_bone_global_pose(rig.find_bone(start)).origin


## 给 [param id] 安装沿骨架向量 [param span] 的胶囊。[param radius] 为米，[param weight] 为质量，
## [param swing] 为圆锥关节摆角（度），零表示无父关节的骨盆。返回能直接接收冲量的刚体。
func _add_segment(id: StringName, span: Vector3, radius: float, weight: float, swing: float) -> PhysicalBone3D:
	var rig := get_skeleton() # 把模型坐标换到关节自己的局部方向。
	var joint_pose := rig.get_bone_global_pose(rig.find_bone(id)) # 带有源骨轴朝向。
	var shaft := joint_pose.basis.inverse() * span # 关节到胶囊末端的局部米制向量。
	var part := PhysicalBone3D.new() # 同一刚体从动画跟随切换到动力学，命中时无需换代理。
	part.name = id
	part.set(&"bone_name", id)
	part.body_offset = Transform3D(Basis(Quaternion(Vector3.UP, shaft.normalized())), shaft * .5)
	part.mass = weight
	part.friction = .76
	part.bounce = .035
	part.linear_damp = 1.35
	part.angular_damp = 2.35
	part.collision_layer = HomeTossBody.resident_layer(_room_layer)
	part.collision_mask = 0
	if swing > 0.0:
		part.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		part.joint_rotation = Vector3(0.0, 0.0, PI * .5)
		part.set(&"joint_constraints/swing_span", swing)
		part.set(&"joint_constraints/twist_span", swing * .46)
	var shape := CapsuleShape3D.new() # 头腰保留厚度，腿段的底端落在真实鞋底。
	shape.radius = radius
	shape.height = maxf(2.0 * radius, shaft.length())
	var collider := CollisionShape3D.new() # 胶囊自身沿刚体的 Y 轴。
	collider.shape = shape
	part.add_child(collider)
	add_child(part)
	return part


## [param part] 是实际撞上的骨骼，[param point]、[param velocity] 是家具接触点的世界位置与速度，
## [param impulse] 是引擎解出的接触冲量大小。[param on_passage] 让双脚在门槛或梯段保持支撑。
func fall(part: PhysicalBone3D, point: Vector3, velocity: Vector3, impulse: float, on_passage: bool) -> void:
	reacting = true
	var free_bones: Array[StringName] = [] # 空表释放全身，梯段仅松开胸部及其子骨。
	if on_passage:
		free_bones.append(CHEST)
	physical_bones_start_simulation(free_bones)
	for child: Node in get_children(): # 下落阶段才与同房的墙、摆件和地板求解。
		var bone := child as PhysicalBone3D # 修改器的直接子节点均为已绑定骨段。
		if bone.is_simulating_physics():
			bone.collision_mask = _room_layer
	var shove := velocity.slide(Vector3.UP).normalized() # 用实际来向控制躯干的倾倒方向。
	var strength := clampf(impulse, .42, 2.25) # 大柜子也只推倒园丁，限制单次冲量。
	var receiver := part if part.is_simulating_physics() else _chest # 梯段腿部受击由上身失衡表现。
	receiver.apply_impulse(velocity.normalized() * strength, (point - receiver.global_position).limit_length(.095))
	_chest.apply_impulse(shove * (.8 + strength * .50), Vector3.UP * .085)
	set_physics_process(true)


## [param delta] 为物理步秒数。落地缓下来后先收膝，再将重量交回站姿；持续推动时也能自行起身。
func _physics_process(delta: float) -> void:
	if _rise_age < 0.0:
		_fall_age += delta
		if _fall_age < FALL_TIME or (_fall_age < MAX_FALL_TIME and _chest.linear_velocity.length() > .58):
			return
		getting_up.emit(_hips.global_transform * _hips.body_offset.affine_inverse().origin)
		_rise = RisePose.new()
		var rig := get_skeleton() # 先形成收腿撑地的目标，再让物理姿势逐渐过渡到它。
		rig.add_child(_rise)
		rig.move_child(_rise, get_index())
		_rise_age = 0.0
	_rise_age += delta
	influence = 1.0 - smoothstep(0.0, .52, _rise_age)
	_rise.influence = 1.0 - smoothstep(.37, RISE_TIME, _rise_age)
	if influence <= 0.0 and is_simulating_physics():
		_stop_bodies()
	if _rise_age >= RISE_TIME:
		set_physics_process(false)
		stood_up.emit()


## 在骨架完成所有动画和物理混合后记录胸口，跟拍与触摸能找到倒地或正在起身的本人。
func _sample_chest() -> void:
	var rig := get_skeleton() # 信号在骨骼恢复原始动画姿势前发出。
	chest_world = rig.to_global(rig.get_bone_global_pose(_upper_chest).origin)


## 立即移除碰撞，让正在回收的刚体不会挡住接下来的家具或抓取。
func _stop_bodies() -> void:
	for child: Node in get_children(): # 先退出物理层，再把骨骼交还给动画。
		var bone := child as PhysicalBone3D # 模拟器没有其他直接子节点。
		bone.collision_layer = 0
		bone.collision_mask = 0
	active = false
	physical_bones_stop_simulation()


## 手势撤回、房间碰撞回收或起身完成时清理这一次的物理与起身修改器。
func retire() -> void:
	set_physics_process(false)
	_stop_bodies()
	if _rise != null:
		_rise.active = false
		_rise.queue_free()
	queue_free()
