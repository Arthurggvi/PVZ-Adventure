## 雪地密集撞地表现：每次真实接触保留一张溅射和十枚独立碎片。
## 每层一个共享实例画布，逻辑寿命由战场时钟拥有；不持有弹体或受击实体。
extends Node2D

const SHADER = preload("res://shaders/adventure/pea_terrain_impact_batch.gdshader")
const MeshBuilder = preload("res://scripts/fx/bullet_effect/pea_terrain_impact_mesh.gd")
const STRIDE: int = 12
const SPLAT_SECONDS: float = 0.2

class Impact:
	## 真实接触坐标及独立随机种子；年龄单位为游戏秒。
	var pose: Transform2D
	var seed_value: float
	var age: float = 0.0
	var particle_age: float = 0.0
	var tail: bool = false

class Layer:
	## 按原相对深度保留提交顺序和独立活动序列。
	var view: MultiMeshInstance2D
	var records: Array[Impact] = []
	var buffer := PackedFloat32Array()

var _mesh: ArrayMesh
var _ink: ShaderMaterial
var _texture: Texture2D
var _layers: Dictionary[int, Layer] = {}
var _life: float = 1.0
var _amount: int = 10
var _supported: bool = false
var _rng := RandomNumberGenerator.new()
## 累计真实接纳次数；不属于玩法计数。
var accepted: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 101
	_rng.randomize() # 独立纯视觉随机源，不消费游戏随机序列。
	set_process(false)

## [param scene] 是唯一原生视觉源；不猜测其它粒子材质。
func configure(scene: PackedScene) -> void:
	var sample: Node2D = scene.instantiate()
	var splats: Sprite2D = sample.get_node("Splats")
	var particles: GPUParticles2D = sample.get_node("AllParticles2D/GPUParticles2D")
	var material_value := particles.process_material as ParticleProcessMaterial
	# 固定源的当前合同；改造型/粒子运动时应显式扩展，而非静默改变未知材质。
	_supported = material_value != null and particles.amount == 10 and particles.one_shot \
		and is_equal_approx(particles.explosiveness, 1.0) and not particles.local_coords \
		and material_value.scale_curve != null and splats.hframes == 4 and splats.vframes == 1 \
		and particles.texture != null and splats.texture != null \
		and not material_value.particle_flag_disable_z and is_zero_approx(material_value.flatness) \
		and material_value.direction.is_equal_approx(Vector3(0,1,0)) \
		and is_equal_approx(material_value.spread,180.0) \
		and is_equal_approx(material_value.initial_velocity_min,50.0) \
		and is_equal_approx(material_value.initial_velocity_max,80.0) \
		and material_value.gravity.is_equal_approx(Vector3(0,100,0)) \
		and is_equal_approx(material_value.anim_offset_min,0.0) and is_equal_approx(material_value.anim_offset_max,1.0)
	if _supported:
		_amount = particles.amount
		_life = particles.lifetime
		_texture = particles.texture
		_mesh = MeshBuilder.build(splats.get_rect(), Vector2(particles.texture.get_size()) / Vector2(3,1), _amount, _life)
		_ink = ShaderMaterial.new()
		_ink.shader = SHADER
		_ink.set_shader_parameter(&"splat_atlas",splats.texture)
		_ink.set_shader_parameter(&"size_curve",material_value.scale_curve)
		_ink.set_shader_parameter(&"lifetime",_life)
		_ink.set_shader_parameter(&"velocity_range",Vector2(material_value.initial_velocity_min,material_value.initial_velocity_max))
		_ink.set_shader_parameter(&"gravity",Vector2(material_value.gravity.x,material_value.gravity.y))
	sample.free()

## [param pose] 原效果世界变换；仅平移是经过验证的当前雪地原生撞击合同。
## 特殊比例/旋转、继承变换变化均保守回到原粒子。
func present(pose: Transform2D, depth: int) -> bool:
	if not _supported or not pose.x.is_equal_approx(Vector2.RIGHT) or not pose.y.is_equal_approx(Vector2.DOWN) \
			or not global_transform.x.is_equal_approx(Vector2.RIGHT) or not global_transform.y.is_equal_approx(Vector2.DOWN):
		return false
	var layer: Layer = _layer(depth)
	var record := Impact.new()
	record.pose = pose # 世界坐标，原粒子不继承后续父节点位移。
	record.seed_value = _rng.randf()
	layer.records.append(record)
	accepted += 1
	set_process(true)
	return true

## 仅显示帧统一推进和上传，不在每次碰撞时提交GPU缓冲。
func _process(delta: float) -> void:
	var count: int = 0
	var particles_running: bool = not get_tree().paused
	for layer: Layer in _layers.values():
		var write: int = 0
		for record: Impact in layer.records:
			record.age += delta
			if particles_running:
				record.particle_age += delta
			if not record.tail and record.age >= SPLAT_SECONDS:
				record.tail = true
				record.age = 0.0 # 保留原两段计时合同。
			if record.tail and record.age >= _life:
				continue
			layer.records[write] = record
			write += 1
		layer.records.resize(write)
		count += write
		_publish(layer)
	if count == 0:
		set_process(false)

func _layer(depth: int) -> Layer:
	if _layers.has(depth):
		return _layers[depth]
	var result := Layer.new()
	var view := MultiMeshInstance2D.new()
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_2D
	instances.use_custom_data = true
	instances.mesh = _mesh
	view.multimesh = instances
	view.texture = _texture
	view.material = _ink
	view.z_index = depth
	add_child(view)
	result.view = view
	_layers[depth] = result
	return result

## 每条记录一份实例变换和寿命数据；按需扩容，不限制在途接触数。
func _publish(layer: Layer) -> void:
	var amount: int = layer.records.size()
	var instances: MultiMesh = layer.view.multimesh
	if amount > instances.instance_count:
		instances.instance_count = maxi(16,nearest_po2(amount))
		layer.buffer.resize(instances.instance_count * STRIDE)
	var inverse: Transform2D = layer.view.global_transform.affine_inverse()
	for i: int in range(amount):
		var record: Impact = layer.records[i]
		var point: Vector2 = inverse * record.pose.origin
		var offset: int = i * STRIDE
		layer.buffer[offset] = 1.0
		layer.buffer[offset+1] = 0.0
		layer.buffer[offset+2] = 0.0
		layer.buffer[offset+3] = point.x
		layer.buffer[offset+4] = 0.0
		layer.buffer[offset+5] = 1.0
		layer.buffer[offset+6] = 0.0
		layer.buffer[offset+7] = point.y
		layer.buffer[offset+8] = record.particle_age
		layer.buffer[offset+9] = record.seed_value
		layer.buffer[offset+10] = 0.0 if record.tail else 1.0
		layer.buffer[offset+11] = 1.0
	if amount > 0:
		instances.buffer = layer.buffer
	elif instances.instance_count > 64:
		instances.instance_count = 0 # 密集峰值退潮后释放过大的闲置缓冲。
		layer.buffer.clear()
	instances.visible_instance_count = amount
	layer.view.visible = amount > 0

## 场景装配阶段提交一次真正的透明实例；首个渲染帧后释放预热占位。
func warm() -> void:
	if not _supported or DisplayServer.get_name() == "headless":
		return
	var layer: Layer = _layer(45)
	var instances: MultiMesh = layer.view.multimesh
	instances.instance_count = 16
	layer.buffer.resize(16 * STRIDE)
	var center: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect().get_center()
	var point: Vector2 = layer.view.to_local(center)
	layer.buffer[0] = 1.0
	layer.buffer[3] = point.x
	layer.buffer[5] = 1.0
	layer.buffer[7] = point.y
	instances.buffer = layer.buffer
	instances.visible_instance_count = 1
	layer.view.show()
	await RenderingServer.frame_post_draw
	if is_instance_valid(layer.view) and layer.records.is_empty():
		layer.view.hide()
		instances.visible_instance_count = 0

func active_count() -> int:
	var count: int = 0
	for layer: Layer in _layers.values():
		count += layer.records.size()
	return count

## 在有效原生碎片寿命内，每次接触恰好十个片元面片。
func piece_count() -> int:
	var count: int = 0
	for layer: Layer in _layers.values():
		for record: Impact in layer.records:
			if record.particle_age < _life:
				count += _amount
	return count
