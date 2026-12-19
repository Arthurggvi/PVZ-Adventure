## 乔的死亡能量入口。唯一时钟由导演传入；本节点不改身体、不申请灯光租约。
extends Node2D
## 分层绘图器：后方压力片与前方细芯共享一份事件数据。
const VOLUME = preload("energy_volume.gd")
var _front: VOLUME # 前景电弧、舱内细芯和近侧压力片。
var _back: VOLUME # 后景压力片；由真实身体遮挡。
var _world: Dictionary = {} # 当前身体的世界锚点。
var _clock: float = -1.0 # 最近收到的导演时间，用于识别回放倒退。
var _age: float = -1.0 # 相对唯一主爆的时间。
var _charge: float = 0.0 # 身体发布的能量强度。
var _damage: float = 0.0 # 身体发布的不可逆毁伤程度。
var _amount: float = 0.0 # 整套局部效果的强度。
var _scale: float = 1.0 # 270世界像素角色的效果尺寸，不随胸骨盆姿态缩短。
var _burst_scale: float = 1.0 # 脱离瞬间冻结的世界尺寸。
var _burst: Vector2 = Vector2.ZERO # 主爆发生时的世界破口位置。
var _velocity: Vector2 = Vector2.ZERO # 脱离时继承的世界运动速度。
var _captured: bool = false # 本次主爆是否已捕获快照。

## 在正常场景生命周期中创建两个能量层。
func _ready() -> void:
	_ensure_layers()

## 层级相对本节点：后方 -12、前方 +12；导演可在创建后调整对应子节点。
func _ensure_layers() -> void:
	if is_instance_valid(_front):
		return
	_back = VOLUME.new()
	_back.name = "EnergyBack"
	_back.z_index = -12
	add_child(_back)
	_front = VOLUME.new()
	_front.name = "EnergyFront"
	_front.z_index = 12
	add_child(_front)

## t/main_at 为秒；pose.world 是世界锚点，energy/damage 为 0..1，amount 为总增益。
## 可选 pose.burst_origin 提供精确主爆采样点，root_velocity 提供脱离惯性。
func present(t: float, main_at: float, pose: Dictionary, amount: float = 1.0) -> void:
	_ensure_layers()
	if t < _clock - 0.0001:
		_captured = false
	_clock = t
	_age = t - main_at
	_world = pose.get("world", pose)
	_charge = clampf(float(pose.get("energy", 0.0)), 0.0, 1.0)
	_damage = clampf(float(pose.get("damage", 0.0)), 0.0, 1.0)
	_amount = clampf(amount, 0.0, 1.5)
	var chest: Vector2 = _anchor("chest") # 当前真实胸舱中心。
	_scale = clampf(float(pose.get("effect_height", 270.0)) / 270.0, 0.5, 1.8)
	if _age >= 0.0 and not _captured:
		_burst = pose.get("burst_origin", chest)
		_velocity = Vector2(pose.get("root_velocity", Vector2.ZERO)).limit_length(180.0)
		_burst_scale = _scale
		_captured = true
	var inverse: Transform2D = global_transform.affine_inverse() # 世界到效果本地的变换。
	var unit: float = sqrt(absf(inverse.determinant())) # 本地线宽相对世界尺寸的换算。
	var points: Dictionary = {} # 本帧直接绑定身体的本地坐标。
	for key: String in ["chest", "neck", "pelvis", "left_hand", "right_hand", "feet", "left_shoulder", "right_shoulder", "left_elbow", "right_elbow"]: # 所需锚点键。
		points[key] = inverse * _anchor(key)
	var seams: Array[PackedVector2Array] = [] # 可选的作者指定结构裂缝，转换后只画原路径。
	for source: PackedVector2Array in pose.get("seams", []): # 一条世界坐标结构裂缝。
		seams.append(inverse * source)
	var frame: Dictionary = {"t": t, "age": _age, "phase": t / maxf(main_at, 0.01), "charge": _charge, "damage": _damage, "amount": _amount, "points": points, "seams": seams, "scale": _scale * unit, "burst_scale": _burst_scale, "unit": unit, "inverse": inverse, "chest_world": chest, "burst": _burst + _velocity * maxf(_age, 0.0) * 0.24} # 两层共用数据；实时胸口仅约束短时近根，远端仍保留爆点惯性。
	_back.present(frame, false)
	_front.present(frame, true)
	queue_redraw()

## key 为身体锚点名称；非必需点缺失时降级为胸舱，不虚构外部起点。
func _anchor(key: String) -> Vector2:
	return _world.get(key, _world.get("chest", Vector2.ZERO))

## 最多三源，首槽胸舱、次槽上背断口、第三槽机械臂；统一色调由导演发布。
func lights() -> Array[Vector4]:
	var result: Array[Vector4] = [] # 提交给现有光场的世界像素灯。
	if _world.is_empty() or _amount <= 0.0 or _age >= 1.85:
		return result
	var power: float = _charge * 0.60 # 预备阶段只照胸舱附近。
	var radius: float = 140.0 # 预备灯的世界半径。
	if _age >= 0.0:
		power = 2.7 * (0.30 + 0.70 * (1.0 - exp(-_age * 55.0))) * exp(-maxf(_age - 0.10, 0.0) * 4.0) * (1.0 - smoothstep(1.10, 1.85, _age))
		radius = lerpf(360.0, 220.0, smoothstep(0.15, 0.60, _age))
		radius = lerpf(radius, 110.0, smoothstep(0.60, 1.70, _age))
	power = minf(3.0, power * _amount)
	if power < 0.004:
		return result
	var chest: Vector2 = _anchor("chest") # 主灯跟随实际残体破口。
	var spine: Vector2 = _anchor("neck").lerp(_anchor("right_shoulder"), 0.30) # 上背连接处只作细补。
	var arm: Vector2 = _anchor("left_elbow") # 实际机械臂断路所在肢体。
	result.append(Vector4(chest.x, chest.y, radius * _scale, power))
	result.append(Vector4(spine.x, spine.y, 110.0 * _scale, power * 0.18))
	if _damage > 0.15 and power > 0.02:
		result.append(Vector4(arm.x, arm.y, 90.0 * _scale, power * 0.10))
	return result

## 灰烟单独用普通透明混合，迟到且偏向喷流外侧；2 秒后完全退出。
func _draw() -> void:
	if not _captured or _age < 0.68 or _age >= 2.0 or _amount <= 0.0:
		return
	var fade: float = smoothstep(0.68, 0.98, _age) * (1.0 - smoothstep(1.24, 2.0, _age)) * _amount # 灰烟显现与退场包络。
	for index: int in range(5): # 五团低密度、不同寿命的灰烟。
		var seed: float = float(index) * 7.73 # 固定形状种子，不使用逐帧随机。
		var age: float = maxf(0.0, _age - 0.60 - float(index) * 0.055) # 每团的局部存活时间。
		var drift: Vector2 = Vector2(-65.0 - float(index) * 27.0, -18.0 + sin(seed) * 24.0) # 与主喷流同向的晚到漂移。
		var center: Vector2 = to_local(_burst + (drift * age + Vector2(0.0, -14.0 * age * age)) * _burst_scale) # 灰烟的当前本地中心。
		var radius: float = (5.0 + age * 11.0) * _burst_scale * sqrt(absf(global_transform.affine_inverse().determinant())) # 小而渐松的烟团半径。
		var tint: Color = Color(0.23, 0.27, 0.30, fade * 0.065) # 灰烟中心透明度上限。
		for wedge: int in range(12): # 三角扇使边缘透明，避免硬圆轮廓。
			var first: float = TAU * float(wedge) / 12.0 # 当前边缘方位。
			var second: float = TAU * float(wedge + 1) / 12.0 # 下一边缘方位。
			var a: Vector2 = center + Vector2.from_angle(first) * radius * (1.0 + 0.18 * sin(first * 3.0 + seed)) # 第一边缘顶点。
			var b: Vector2 = center + Vector2.from_angle(second) * radius * (1.0 + 0.18 * sin(second * 3.0 + seed)) # 第二边缘顶点。
			draw_polygon(PackedVector2Array([center, a, b]), PackedColorArray([tint, Color(tint, 0.0), Color(tint, 0.0)]))
