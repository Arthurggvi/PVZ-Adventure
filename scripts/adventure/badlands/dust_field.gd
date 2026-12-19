## Fixed-count sand ribbon batch. All positions are battle-world coordinates.
extends MultiMeshInstance2D

const DUST_SHADER := preload("res://shaders/adventure/wonderland/badlands_dust.gdshader")
const LEFT := -440.0
const RIGHT := 1660.0

var _rng := RandomNumberGenerator.new()
var _points := PackedVector2Array()
var _sizes := PackedVector2Array()
var _speed := PackedFloat32Array()
var _phase := PackedFloat32Array()
var _opacity := PackedFloat32Array()
## 各粒子最近一步按移动前位置求得的局部阵风，保留原双精度采样。
var _local_gust := PackedFloat64Array()
var _gust_gain := 0.0
var _y_limits := Vector2.ZERO
var _material: ShaderMaterial

## 创建一次绘制批次；模拟与提交复用固定数组，位置保留原视觉范围。
func configure(seed_value: int, count: int, y_limits: Vector2, width: Vector2,
		height: Vector2, speed: Vector2, opacity: Vector2, gust_gain: float) -> void:
	_rng.seed = seed_value
	_y_limits = y_limits
	_gust_gain = gust_gain
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = count
	multimesh = mm
	_material = ShaderMaterial.new()
	_material.shader = DUST_SHADER
	material = _material
	for i in range(count):
		_points.append(Vector2(_rng.randf_range(LEFT, RIGHT), _rng.randf_range(y_limits.x, y_limits.y)))
		_sizes.append(Vector2(_rng.randf_range(width.x, width.y), _rng.randf_range(height.x, height.y)))
		_speed.append(_rng.randf_range(speed.x, speed.y))
		_phase.append(_rng.randf())
		_opacity.append(_rng.randf_range(opacity.x, opacity.y))
		mm.set_instance_custom_data(i, Color(_phase[i], 0.0, 0.0, 0.0))
	_local_gust.resize(count)
	simulate(0.0, 0.15, 0.0)
	present(0.0)

## [param dt] 为游戏步长；[param wind]、[param gust]、[param front_x] 为本步共享风场。只更新状态，不调用渲染API。
func simulate(dt: float, wind: float, gust: float, front_x: float = 1890.0) -> void:
	for i in range(_points.size()):
		var p := _points[i]
		var local_gust := gust * (1.0 - smoothstep(front_x - 260.0, front_x + 160.0, p.x))
		var local_wind := clampf(wind - gust * 0.82 + local_gust * 0.82, 0.0, 1.0)
		p.x += dt * _speed[i] * (0.88 + local_wind * 3.3)
		if p.x > RIGHT:
			p.x = LEFT + fposmod(p.x - RIGHT, RIGHT - LEFT)
			p.y = _rng.randf_range(_y_limits.x, _y_limits.y)
		_points[i] = p
		_local_gust[i] = local_gust

## [param clock] 为最终模拟游戏秒；原尺寸、颜色、透明度与实例顺序不变。
func present(clock: float) -> void:
	_material.set_shader_parameter("clock", clock)
	for i: int in range(_points.size()): # 本显示帧唯一的实例提交。
		var p: Vector2 = _points[i] # 最新模拟位置。
		var local_gust: float = _local_gust[i] # 最近一步移动前的阵风采样。
		var curl := sin(clock * 0.65 + _phase[i] * TAU + p.x * 0.006)
		var screen_pos := p + Vector2(0.0, curl * (5.0 + 14.0 * local_gust))
		var fade := smoothstep(LEFT, LEFT + 200.0, p.x) * (1.0 - smoothstep(RIGHT - 200.0, RIGHT, p.x))
		var pulse := 0.75 + 0.25 * sin(clock * 0.7 + _phase[i] * TAU)
		var alpha := clampf((_opacity[i] + local_gust * _gust_gain) * fade * pulse, 0.0, 0.78)
		multimesh.set_instance_transform_2d(i, Transform2D(curl * 0.055, _sizes[i] * Vector2(1.0 + 0.32 * local_gust, 1.0 + 0.18 * local_gust), 0.0, screen_pos))
		# Sunlit suspended grains must separate from the warm sandstone, even on a phone.
		multimesh.set_instance_color(i, Color(1.0, 0.89, 0.69, alpha))
