## 接管后沿真实继电器与乔胸核输电；后景呈现电离空气，前景保留短促的电流。
extends Node2D

## 复用横扫演出的带UV几何批次，每个景深层只提交一次。
const Geometry = preload("res://scripts/character/zombie_boss/joe/phase_two/storm_geometry.gd")
## 从银白电芯过渡到电离扩散，后层沿用原有栈桥遮挡。
const FIELD = preload("res://scripts/character/zombie_boss/joe/phase_two/route_mask.gdshader")
## 沿途顶点以30Hz更新，着色器随场景时钟持续流动。
const DRAW_INTERVAL: float = 1.0 / 30.0 - 0.001
## 当前层所有电芯、电离光雾和次级跳弧的几何。
var _mesh: Geometry = Geometry.new()
## 四条桥两端实际继电器的世界坐标。
var _fixtures: PackedVector2Array
## 随躯干承重更新的实际胸核、头部、脚点和发令手位置。
var _anchors: Dictionary = {}
## 四路应急灯的实时供电强度，影响各路输电亮度。
var _rows: Vector4 = Vector4.ZERO
## 接管开始至恢复战斗的连续秒制时钟。
var _clock: float = 0.0
## 临时回流强度，胸核接管供电后归零。
var _current: float = 0.0
## 发令流向继电器的信号强度，仅用于黑障之前。
var _command: float = 0.0
## 应急供电接入的过渡包络。
var _overload: float = 0.0
## 同一拍的胸核功率，也用于熔炉的真实光照。
var _power: float = 0.0
## 后层绘制被真实栈桥遮挡的空气与回流。
var _rear: bool = false
## 这一景深层的独立材质，混合电芯发光和光雾遮色。
var _field: ShaderMaterial
## 上次更新几何的时刻，初次显示或时钟倒退时立即刷新。
var _last_draw: float = -INF

## [param board] 提供后景遮挡纹理，[param points] 提供真实继电器坐标，[param far] 指定景深层。
func bind(board: Sprite2D, points: PackedVector2Array, far: bool = false) -> void:
	_fixtures = points
	_rear = far
	_field = ShaderMaterial.new()
	_field.shader = FIELD
	_field.set_shader_parameter("rear", _rear)
	if _rear:
		_field.set_shader_parameter("platform_tex", board.get("platform_texture"))
	material = _field

## [param t] 采用接管时钟，[param anchors] 跟随本体，[param rows] 和 [param power] 使用同帧场景供电。
func sample(t: float, anchors: Dictionary, rows: Vector4, power: float) -> void:
	_clock = t
	_anchors = anchors
	_rows = rows
	_power = power
	_command = smoothstep(5.1, 6.1, t) * (1.0 - smoothstep(8.15, 8.5, t))
	_current = smoothstep(15.2, 17.0, t) * (1.0 - smoothstep(19.8, 20.8, t))
	_overload = smoothstep(18.2, 20.2, t)
	if maxf(_command, maxf(_current, _overload)) <= 0.01:
		hide()
		_last_draw = -INF
		return
	show()
	_field.set_shader_parameter("clock", t)
	if t >= _last_draw and t < _last_draw + DRAW_INTERVAL:
		return
	_last_draw = t
	queue_redraw()

## 在 [param start] 到 [param target] 的弧形路径上推进一团电流。
## [param relay] 决定高度和纹理，[param head] 是归一化波前，[param span] 为长度比例，[param gain] 为亮度。
func _route(start: Vector2, target: Vector2, relay: int, head: float, span: float, gain: float) -> void:
	var delta: Vector2 = target - start # 电流起点到接收点的世界位移。
	if gain < 0.014 or head < 0.01 or delta.length_squared() < 16.0:
		return
	var cross: Vector2 = delta.normalized().orthogonal() # 平行截面沿路径推进，细电芯与柔光共用同一条带。
	if cross.y > 0.0:
		cross = -cross
	var bow: float = minf(delta.length() * 0.38, 74.0 + relay * 11.0) * (1.0 if _rear else 0.78) # 远处电流拱过钢梁，短程也保留弧度。
	var tail: float = maxf(0.0, head - span) # 完整线路上只绘制当前经过的一小团电流。
	var length: int = clampi(ceili((head - tail) * delta.length() / 12.0), 8, 28) # 按可见路段长度取样。
	var first: int = _mesh.vertices.size() # 当前光带在合批中的第一对顶点。
	var heat: float = (0.22 if _rear else 0.58) + float(relay % 3) * 0.14 # 前景电芯偏白，远处保留蓝紫色。
	for index: int in range(length + 1): # 每个横截面只使用两个共享顶点。
		var along: float = float(index) / float(length) # 电流内部从拖尾到波前的位置。
		var u: float = lerpf(tail, head, along) # 在实际线路上的位置。
		var flicker: float = sin(u * 53.0 + relay * 1.7 - _clock * 8.0) * 5.0 + sin(u * 127.0 + relay - _clock * 12.0) * 1.8 # 稳定线形上的湍动。
		var center: Vector2 = start.lerp(target, u) + cross * (bow + flicker) * sin(PI * u) # 两端严格接到实物锚点。
		var radius: float = (18.0 + 17.0 * sin(PI * along)) * (1.23 if _rear else 1.0) # 光晕在尾部和波前自然收窄。
		var color: Color = Color(1.0, heat, 0.0, gain * lerpf(0.54, 1.0, along)) # 每端共同携带色温与亮度。
		_mesh.vertices.append(center + cross * radius)
		_mesh.vertices.append(center - cross * radius)
		_mesh.uv.append(Vector2(along, 0.0))
		_mesh.uv.append(Vector2(along, 1.0))
		_mesh.colors.append(color)
		_mesh.colors.append(color)
		if index > 0:
			var edge: int = first + (index - 1) * 2 # 上一对顶点连接成两个三角形。
			_mesh.indices.append_array(PackedInt32Array([edge, edge + 1, edge + 3, edge, edge + 3, edge + 2]))

## 在 [param center] 绘制 [param radius] 大小的局部电离光雾，[param gain] 和 [param heat] 控制亮度与色温。
func _mist(center: Vector2, radius: Vector2, gain: float, heat: float) -> void:
	if gain < 0.004:
		return
	var first: int = _mesh.vertices.size() # 光雾矩形的批内顶点偏移。
	var tint: Color = Color(1.0, heat, 1.0, gain) # 蓝通道标记体积光雾，和带状电芯共用着色器。
	for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]: # 顺时针的标准矩形UV。
		_mesh.vertices.append(center + (uv * 2.0 - Vector2.ONE) * radius)
		_mesh.uv.append(uv)
		_mesh.colors.append(tint)
	_mesh.indices.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))

## 气体辉光与接管胸核同拍，波峰时在肩颈击穿并向下沿钢桥分流。
func _corona(chest: Vector2) -> void:
	var glow: float = _overload * _power # 与栈桥反光共用的胸核功率。
	if _rear:
		_mist(chest + Vector2(-43.0, -30.0), Vector2(270.0, 206.0), _overload * 0.28 + glow * 0.71, 0.17)
		_mist(chest + Vector2(14.0, -65.0), Vector2(131.0, 183.0), glow * 0.55, 0.66)
		return
	var halo: Vector2 = chest + Vector2(-24.0 + 10.0 * sin(_clock * 1.61), -25.0) # 近层薄雾侧掠身体，真实锚点随战斗姿势移动。
	_mist(halo, Vector2(169.0, 173.0), _overload * 0.18 + glow * 0.48, 0.73)
	var foot: Vector2 = _anchors.feet # 接地电弧从鞋底所在的真实平台出发。
	var ground_gain: float = smoothstep(38.90, 40.0, _clock) * smoothstep(0.56, 0.97, _power) # 收势后钢桥才接入胸核，和环境反照同时升亮。
	_mist(foot + Vector2(-42.0, -10.0), Vector2(191.0, 45.0), ground_gain * 0.78, 0.56)
	var peak: float = _overload * smoothstep(0.76, 0.995, _power) # 肩颈的跳火窄于整体供电脉冲。
	if peak < 0.05:
		return
	var head: Vector2 = _anchors.head # 头部轮廓附近的短弧落点跟随实际姿势。
	var pulse: float = floorf(_clock * 4.5 / TAU + 0.25) # 每拍换一次走向，放电过程中保持电弧身份。
	var side: float = -1.0 if int(pulse) % 2 == 0 else 1.0 # 相邻两拍交替掠过轮廓两侧。
	var upper: Vector2 = head - chest + Vector2(side * 38.0, 6.0) # 胸核到肩颈外缘的相对偏移。
	_mesh.channel(chest, Vector3(side * 14.0, 11.0, 0.0), Vector3(upper.x, -upper.y, 0.0), 14.0, peak * 0.70, pulse, _clock, 0.77)
	_mesh.channel(foot, Vector3(6.0, 9.0, 0.0), Vector3(-119.0 + side * 28.0, 18.0, 0.0), 15.0, ground_gain * peak * 0.77, pulse + 11.0, _clock, 0.51)

## 发令和回流共用同一组继电器锚点；各路在不同相位亮起和消散。
func _draw() -> void:
	_mesh.clear()
	if _anchors.is_empty():
		return
	var chest: Vector2 = _anchors.chest # 所有回流以真实胸核为终点。
	for relay: int in range(_fixtures.size()): # 每条桥的两端分别进入前后景批次。
		if (relay % 2 == 0) != _rear:
			continue
		var fixture: Vector2 = _fixtures[relay] # 本路继电器世界位置。
		if _command > 0.01:
			var head: float = smoothstep(5.18 + relay * 0.24, 5.85 + relay * 0.24, _clock) # 发令沿原有逐路节奏抵达。
			_route(_anchors.right_hand, fixture, relay, head, 0.31, _command * (0.55 + 0.45 * sin(head * PI)))
		if _current > 0.01 or _overload > 0.01:
			var head: float = fposmod(_clock * (0.61 + 0.024 * relay) + relay * 0.237, 1.0) # 各路使用错开的回流速度和起始相位。
			var gate: float = smoothstep(0.04, 0.18, head) * (1.0 - smoothstep(0.88, 1.0, head)) # 进出端均消散为柔光。
			var supply: float = lerpf(0.46, 1.0, _rows[relay >> 1]) # 应急灯扫过时才完全点亮该路。
			var gain: float = maxf(_current * 0.87, _overload * supply * (0.42 + _power * 0.41)) # 瞬时回流可以比持续供电更强。
			_route(fixture, chest, relay, head, lerpf(0.22, 0.36, _current), gain * gate)
	if _overload > 0.01:
		_corona(chest)
	_mesh.flush(self)
