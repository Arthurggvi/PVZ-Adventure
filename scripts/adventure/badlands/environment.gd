## All Badlands ambience belongs to this battle instance. No combat RNG or global state.
extends Node2D

const ART_SHADER := preload("res://shaders/adventure/wonderland/badlands_art.gdshader")
const DustField := preload("res://scripts/adventure/badlands/dust_field.gd")
const Tumbleweed := preload("res://scripts/adventure/badlands/tumbleweed.gd")
const DryGrass := preload("res://scripts/adventure/badlands/dry_grass.gd")
const Ambience := preload("res://scripts/adventure/badlands/ambience.gd")
const STEP := 1.0 / 30.0

@export var skybox: Sprite2D
@export var board_art: Sprite2D
@export var foreground_rim: Sprite2D

var clock: float = 0.0
var gust: float = 0.0
var wind: float = 0.15
var _next_gust: float = 6.0
var _duration: float = 10.0
var _accumulator := 0.0
var _rng := RandomNumberGenerator.new()
var _materials: Array[ShaderMaterial] = []
var _art_sprites: Array[Sprite2D] = []
var _original_materials: Array[Material] = []
var _dust: Array[DustField] = []
var _weeds: Array[Tumbleweed] = []
var _grass: Array[DryGrass] = []
var _audio: Ambience
var _ready_ok := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	# A missing-art battle refuses entry; don't construct its environment anyway.
	if skybox == null or board_art == null or foreground_rim == null:
		set_process(false)
		return
	if skybox.texture == null or board_art.texture == null or foreground_rim.texture == null:
		set_process(false)
		return
	_rng.seed = 614729
	_bind_art(skybox, 1.0)
	_bind_art(board_art, 0.0)
	_bind_art(foreground_rim, 0.0)
	# Rear haze is above the sky but below the independent planting board.
	_make_dust(skybox.get_parent(), 7391, 12, Vector2(165, 295), Vector2(270, 470),
		Vector2(30, 72), Vector2(19, 37), Vector2(0.16, 0.25), 0.37, 1)
	# Broad ragged plumes beneath actors; no gameplay visibility penalty.
	_make_dust(board_art.get_parent(), 9812, 23, Vector2(222, 645), Vector2(240, 485),
		Vector2(31, 73), Vector2(37, 76), Vector2(0.25, 0.36), 0.47, 1)
	# Near-lens plumes remain outside the planting area.
	_make_dust(foreground_rim.get_parent(), 2317, 8, Vector2(694, 745), Vector2(270, 440),
		Vector2(19, 40), Vector2(56, 96), Vector2(0.24, 0.34), 0.44, 2)
	_make_grass(board_art.get_parent(), PackedVector2Array([Vector2(2, 202), Vector2(198, 190),
		Vector2(589, 191), Vector2(1092, 186), Vector2(1193, 302), Vector2(-9, 538)]), 8307, 0.78, 2)
	_make_grass(foreground_rim.get_parent(), PackedVector2Array([Vector2(51, 713), Vector2(206, 713),
		Vector2(813, 726), Vector2(1118, 712)]), 1783, 0.95, 1)
	# Weeds live in ordinary world space, between row depth bands (10 + row*50).
	_make_weed(91, 20.0, 0.4, 389.0, 85)
	_make_weed(137, 27.0, 3.0, 652.0, 230)
	_audio = Ambience.new()
	add_child(_audio)
	_ready_ok = true
	advance(0.0)

func _bind_art(sprite: Sprite2D, heat: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = ART_SHADER
	mat.set_shader_parameter("heat", heat)
	mat.set_shader_parameter("world_origin", sprite.position)
	mat.set_shader_parameter("world_extent", sprite.texture.get_size() * sprite.scale)
	_art_sprites.append(sprite)
	_original_materials.append(sprite.material)
	sprite.material = mat
	_materials.append(mat)

func _make_dust(parent: Node, seed_value: int, count: int, bounds: Vector2, widths: Vector2,
		heights: Vector2, speeds: Vector2, opacity: Vector2, gain: float, depth: int) -> void:
	var field := DustField.new()
	field.z_index = depth
	parent.add_child(field)
	field.configure(seed_value, count, bounds, widths, heights, speeds, opacity, gain)
	_dust.append(field)

func _make_grass(parent: Node, roots: PackedVector2Array, seed_value: int, factor: float, depth: int) -> void:
	var grass := DryGrass.new()
	grass.z_index = depth
	parent.add_child(grass)
	grass.configure(roots, seed_value, factor)
	_grass.append(grass)

func _make_weed(seed_value: int, radius: float, delay: float, ground_y: float, depth: int) -> void:
	var weed := Tumbleweed.new()
	weed.z_index = depth
	add_child(weed)
	weed.configure(seed_value, radius, delay, ground_y)
	_weeds.append(weed)

func _process(delta: float) -> void:
	if not _ready_ok:
		return
	_accumulator += minf(delta, 0.15)
	# 保留每次固定步的随机序列和音频事件；本显示帧只呈现最终状态。
	var advanced: bool = false # 无完整模拟步时不重复提交。
	while _accumulator >= STEP:
		_simulate(STEP)
		_accumulator -= STEP
		advanced = true
	if advanced:
		_present()

## [param dt] 为隔离验证与首帧使用的完整游戏秒；单步接口仍立即提交呈现。
func advance(dt: float) -> void:
	if not _ready_ok:
		return
	_simulate(dt)
	_present()

## [param dt] 为固定游戏步长；保留随机、风场、位置与原有音频时序。
func _simulate(dt: float) -> void:
	clock += maxf(0.0, dt)
	if clock >= _next_gust + _duration:
		# Quiet period measured between successive onset times.
		_next_gust += _rng.randf_range(25.0, 45.0)
		_duration = _rng.randf_range(8.0, 12.0)
	var local := (clock - _next_gust) / _duration
	gust = smoothstep(0.0, 0.27, local) * (1.0 - smoothstep(0.58, 1.0, local))
	gust *= 0.88 + 0.12 * sin(clock * 2.1)
	wind = clampf(0.15 + 0.035 * sin(clock * 0.47) + 0.82 * gust, 0.0, 1.0)
	# 同一阵风驱动所有子系统，尘场仍按每步旧位置计算局部风。
	var front_x := lerpf(-450.0, 1890.0, smoothstep(0.0, 0.52, local)) # 本步阵风前沿世界横坐标。
	for field: DustField in _dust: # 仅推进各批粒子的真实数据。
		field.simulate(dt, wind, gust, front_x)
	for weed: Tumbleweed in _weeds: # 位置、惯性、延时和随机保持完整步进。
		weed.simulate(dt, wind, gust, clock)
	_audio.advance(dt, wind, gust) # 声音事件仍逐步执行，不折叠或延迟播放判断。

## 发布最新完整模拟快照；不影响任何战斗、随机或音频事件。
func _present() -> void:
	for mat: ShaderMaterial in _materials: # 三张原图材质维持原始时相和阵风。
		mat.set_shader_parameter("clock", clock)
		mat.set_shader_parameter("gust", gust)
	for field: DustField in _dust: # 同一显示帧只写一遍全部实例。
		field.present(clock)
	for grass: DryGrass in _grass: # 草根不变，仅提交最后的风场与时间。
		grass.advance(clock, wind)
	for weed: Tumbleweed in _weeds: # 保留原位置、转角、阴影和可见性。
		weed.present()

## Explicit cleanup for independently owned render siblings (also safe on scene exit).
func _exit_tree() -> void:
	for field in _dust:
		if is_instance_valid(field) and not field.is_queued_for_deletion():
			field.queue_free()
	for grass in _grass:
		if is_instance_valid(grass) and not grass.is_queued_for_deletion():
			grass.queue_free()
	_dust.clear()
	_grass.clear()
	# In a standalone preview the host sprites can outlive this controller.
	for i in range(_art_sprites.size()):
		var sprite: Sprite2D = _art_sprites[i]
		if is_instance_valid(sprite) and sprite.material == _materials[i]:
			sprite.material = _original_materials[i]
	_art_sprites.clear()
	_original_materials.clear()
	_materials.clear()
