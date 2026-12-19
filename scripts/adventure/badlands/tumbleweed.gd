## Cached twig geometry; rotation follows traveled distance, not a looping GIF.
extends Node2D

var _rng := RandomNumberGenerator.new()
var _branches: Array[PackedVector2Array] = []
var _colors := PackedColorArray()
var _radius := 20.0
var _phase := 0.0
var _x := -200.0
var _ground_y := 655.0
var _velocity := 0.0
var _roll := 0.0
var _travel := 0.0
var _delay := 0.0
## 模拟可见状态不依赖 CanvasItem 的上次呈现；同帧多步可正确完成出生与离场。
var _active := false
## 尚未提交的最新运动姿态；延时隐藏期间不重复写场景变换。
var _pose_dirty := false
var _bounce := 0.0
var _body: Node2D
var _shadow: Sprite2D

## One procedural twig ball and one contact shadow. No per-frame path construction.
func configure(seed_value: int, radius: float, start_delay: float, ground_y: float) -> void:
	_rng.seed = seed_value
	_radius = radius
	_ground_y = ground_y
	_delay = start_delay
	_phase = _rng.randf_range(0.0, TAU)
	_body = Node2D.new()
	_body.draw.connect(_draw_branches)
	add_child(_body)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.24, 0.11, 0.06, 0.30), Color(0.24, 0.11, 0.06, 0.0)])
	var tex := GradientTexture2D.new()
	tex.width = 32
	tex.height = 32
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = gradient
	_shadow = Sprite2D.new()
	_shadow.texture = tex
	_shadow.scale = Vector2(radius * 0.095, radius * 0.024)
	add_child(_shadow)
	move_child(_shadow, 0)
	for i in range(36):
		var a := _rng.randf_range(0.0, TAU)
		var points := PackedVector2Array()
		var bend := _rng.randf_range(-1.9, 1.9)
		for j in range(7):
			var u := float(j) / 6.0
			var angle := a + bend * u + sin(u * PI) * 0.28
			var r := radius * (0.32 + 0.61 * sin(u * PI * 0.76)) * _rng.randf_range(0.83, 1.07)
			points.append(Vector2.from_angle(angle) * r)
		_branches.append(points)
		_colors.append(Color(_rng.randf_range(0.39, 0.65), _rng.randf_range(0.23, 0.43), _rng.randf_range(0.11, 0.23), 0.90))
	_body.queue_redraw()
	visible = false

func _draw_branches() -> void:
	for i in range(_branches.size()):
		_body.draw_polyline(_branches[i], _colors[i], 1.2 if i % 4 == 0 else 0.85, true)

## [param dt] 为游戏步长；[param wind]、[param gust] 与 [param clock] 保留原风场和惯性模型。
func simulate(dt: float, wind: float, gust: float, clock: float) -> void:
	if _delay > 0.0:
		_delay -= dt
		_active = false
		return
	if not _active:
		_x = -220.0
		_velocity = 18.0
		_travel = 0.0
		_active = true
	var stall := smoothstep(0.10, 0.52, 0.5 + 0.5 * sin(clock * 0.77 + _phase))
	var desired := (19.0 + 118.0 * wind) * lerpf(0.36, 1.0, maxf(stall, gust))
	_velocity = lerpf(_velocity, desired, 1.0 - exp(-dt * 1.8))
	_x += _velocity * dt
	_travel += _velocity * dt
	_roll += _velocity * dt / _radius
	_bounce = pow(maxf(0.0, sin(_travel * 0.054 + _phase)), 2.0) * (2.0 + 13.0 * gust)
	_pose_dirty = true
	if _x > 1510.0:
		_active = false
		_delay = _rng.randf_range(11.0, 27.0)

## 只在显示帧发布最终可见性、位置、阴影及角度；模拟中间步不触碰场景变换。
func present() -> void:
	if visible != _active:
		visible = _active
	if not _pose_dirty:
		return
	_pose_dirty = false
	position = Vector2(_x, _ground_y + sin(_x * 0.008 + _phase) * 4.0)
	_body.position = Vector2(0.0, -_radius - _bounce)
	_body.rotation = _roll
	_shadow.modulate.a = 1.0 - _bounce * 0.032
