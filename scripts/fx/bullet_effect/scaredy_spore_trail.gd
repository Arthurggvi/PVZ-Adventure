## 胆小菇的直射孢子。原材质的尾粒出生后静止，只需记住出生姿态和缩放曲线。
## 兼容渲染器上每发用一份八格实例缓冲绘制，仍由原 GPUParticles2D 提供种子、可见范围和绘制层。
## 只接管飞行拖尾，命中爆散、弹体、阴影和碰撞不经过本脚本。
extends GPUParticles2D

## 原生一秒八粒、每秒模拟三十次。取最小公倍数作时间单位，避免相位跨周期漂移。
const COUNT := 8
## 一秒的相位单位数，同时是缩放曲线表的最后一个下标。
const PERIOD := 120
## 每次模拟前进的相位单位数。
const STEP := 4
## 两次发射的间隔，单位为相位。
const INTERVAL := 15
## Godot 4.7 粒子材质随机序列的模数。
const MODULUS := 2147483647
## 二维实例变换按两行 vec4 写入。
const STRIDE := 8

## 同时在场的孢子共享不变的网格和曲线采样。最后一条拖尾离场即释放。
class Shape:
	## 仅作资源身份比较，防止另一份素材复用旧曲线。
	var source: ParticleProcessMaterial
	## 纹理原尺寸，以中心为原点。
	var quad := QuadMesh.new()
	## 每个可达相位的缩放值。
	var sizes := PackedFloat32Array()

	## 按 [param motion] 的曲线纹理宽度还原线性采样，四边形沿用 [param size] 的原始像素尺寸。
	func _init(motion: ParticleProcessMaterial, size: Vector2) -> void:
		source = motion
		quad.size = size
		var sampler := motion.scale_curve as CurveTexture # 沿用原素材的烘焙曲线，避免读取显存。
		var width := sampler.get_width() # 曲线纹理的水平采样数。
		for age: int in PERIOD + 1: # 纹理坐标零在第一个像素中心左半格。
			var x := clampf(float(age) * width / PERIOD - 0.5, 0.0, width - 1) # 两端钳制。
			var left := sampler.curve.sample_baked(floorf(x) / width) # 左采样点。
			var right := sampler.curve.sample_baked(ceilf(x) / width) # 右采样点。
			sizes.append(maxf(0.001, lerpf(left, right, x - floorf(x))))

## 仅供下一发借用，不常驻网格和粒子材质。
static var _shared: WeakRef
## 本发持有的纹理尺寸和缩放表。
var _shape: Shape
## 本发唯一的渲染缓冲，空值保留原生粒子绘制。
var _batch: MultiMesh
## 环形保存八个世界空间出生姿态。
var _births: Array[Transform2D] = []
## 复用上传空间，避免逐粒提交渲染命令。
var _buffer := PackedFloat32Array()
## 已模拟的完整相位数，不用战斗帧号驱动粒子。
var _phase := 0
## 未够下一次原生粒子模拟的余秒。
var _remainder := 0.0
## 已发射的最后一粒序号，-1 表示尚未发射。
var _last := -1
## 兼容渲染器按上一帧的可见请求推进，首次入树有一次初始请求。
var _requested := true


## 仅为本场景的固定材质和兼容渲染器启用，其他配置、编辑器及无图形环境走原节点。
func _ready() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
	var motion := process_material as ParticleProcessMaterial # 运动参数变更时留给原生模拟。
	if motion == null or texture == null or not motion.scale_curve is CurveTexture \
			or (motion.scale_curve as CurveTexture).curve == null or amount != COUNT or lifetime != 1.0 \
			or fixed_fps != 30 or local_coords or one_shot or not emitting or speed_scale != 1.0 \
			or not motion.particle_flag_disable_z or motion.gravity != Vector3.ZERO \
			or motion.initial_velocity_min != 0.0 or motion.initial_velocity_max != 0.0 \
			or motion.emission_shape != ParticleProcessMaterial.EMISSION_SHAPE_SPHERE \
			or motion.angle_min != -180.0 or motion.angle_max != 180.0:
		return
	if _shared != null:
		_shape = _shared.get_ref() as Shape
	if _shape == null or _shape.source != motion or _shape.quad.size != texture.get_size():
		_shape = Shape.new(motion, texture.get_size())
		_shared = weakref(_shape)
	_batch = MultiMesh.new()
	_batch.transform_format = MultiMesh.TRANSFORM_2D
	_batch.mesh = _shape.quad
	_batch.instance_count = COUNT
	_batch.visible_instance_count = 0
	_births.resize(COUNT)
	_buffer.resize(COUNT * STRIDE)
	RenderingServer.frame_pre_draw.connect(_submit)


## 重挂同一弹体时恢复提交，不重置粒子、种子或余秒。
func _enter_tree() -> void:
	if _batch != null and not RenderingServer.frame_pre_draw.is_connected(_submit):
		RenderingServer.frame_pre_draw.connect(_submit)


## 替换原节点提交的绘制命令，仍在原节点的局部可见矩形、颜色及层级内绘制。
func _draw() -> void:
	if _batch == null:
		return
	RenderingServer.canvas_item_clear(get_canvas_item())
	RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, visibility_rect)
	_requested = true


## 只在实际绘制帧推进。世界坐标反解仅用于绘制，不向节点回写变换。
func _submit() -> void:
	var pose := global_transform # 发射点的本帧姿态，含折返、换行和父项运动。
	var simulate := _requested # 刚回到视口时先呈现上次提交的姿态。
	_requested = is_visible_in_tree() and get_viewport_rect().intersects(get_canvas_transform() * pose * visibility_rect, true)
	if not simulate or is_zero_approx(pose.determinant()):
		return
	var item := get_canvas_item() # 留在原弹体的实际绘制顺序，不合并不同弹的透明层。
	RenderingServer.canvas_item_clear(item)
	RenderingServer.canvas_item_add_set_transform(item, pose.affine_inverse())
	RenderingServer.canvas_item_add_multimesh(item, _batch.get_rid(), texture.get_rid())
	if not can_process():
		return
	# 与 GLES3 单精度帧差和单帧补算上限一致，暂停时不累计补帧。
	_remainder += minf(0.1, Vector2(get_process_delta_time(), 0.0).x)
	if _remainder < 1.0 / 30.0:
		return
	while _remainder >= 1.0 / 30.0:
		_remainder -= 1.0 / 30.0
		_phase += STEP
	# 发射区间左闭右开。第一粒在首个模拟步出生，轮回时保留原编号。
	while (_last + 1) * INTERVAL < _phase:
		_last += 1
		_births[_last % COUNT] = _spawn_pose(_last, pose)
	var active := mini(COUNT, _last + 1) # 未填满时只提交真实出生的粒子。
	for slot: int in active: # 旧粒在下，新粒在上。
		var serial := _last + 1 - active + slot # 本格对应的实际发射序号。
		var birth := _births[serial % COUNT] # 含球内随机偏移与随机旋转。
		var size := _shape.sizes[_phase - serial * INTERVAL] # 当前粒龄下的缩放。
		var offset := slot * STRIDE # QuadMesh 的纵向 UV 与原生粒子四边形相反。
		_buffer[offset] = birth.x.x * size
		_buffer[offset + 1] = -birth.y.x * size
		_buffer[offset + 3] = birth.origin.x
		_buffer[offset + 4] = birth.x.y * size
		_buffer[offset + 5] = -birth.y.y * size
		_buffer[offset + 7] = birth.origin.y
	_batch.buffer = _buffer
	if active != _batch.visible_instance_count:
		_batch.visible_instance_count = active


## 由原生节点种子和 [param serial] 还原 Godot 4.7 无速度球形发射。返回 [param pose] 下的世界姿态。
## 显示参数取前五个随机值，初始角取第六个，球内坐标取第十七至十九个。跳步不触碰战斗随机流。
func _spawn_pose(serial: int, pose: Transform2D) -> Transform2D:
	var bits := (seed + serial + 1) & 0xffffffff # 粒子材质以无符号 32 位混洗编号。
	bits = (((bits >> 16) ^ bits) * 73244475) & 0xffffffff
	bits = (((bits >> 16) ^ bits) * 73244475) & 0xffffffff
	bits = (bits >> 16) ^ bits
	if bits >= 0x80000000:
		bits -= 0x100000000
	if bits == 0:
		bits = 305420679
	# 乘数依次为 16807 的 6、11、12、13 次方对 MODULUS 取模，后三项从第六个值起跳。
	var angle_key := posmod(bits * 470211272, MODULUS) # 着色器每次只用低十六位。
	var angle := PI - (angle_key & 65535) * (TAU / 65535.0) # 与原粒子旋转方向一致。
	var z := ((angle_key * 823564440 % MODULUS) & 65535) * (2.0 / 65535.0) - 1.0 # 单位球的高度。
	var azimuth := ((angle_key * 1115438165 % MODULUS) & 65535) * (TAU / 65535.0) # 水平角。
	var radius := ((angle_key * 1784484492 % MODULUS) & 65535) / 65535.0 # 从球心至球面的比例。
	var distance := _shape.source.emission_sphere_radius * radius * sqrt(1.0 - z * z) # 投影到画布平面。
	return Transform2D(angle, pose * (Vector2.from_angle(azimuth) * distance))


## 无论命中、射程结束还是整场退出，都不再接收新的绘制请求。
func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_submit):
		RenderingServer.frame_pre_draw.disconnect(_submit)
