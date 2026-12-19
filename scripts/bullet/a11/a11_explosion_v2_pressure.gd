## A11 的局部爆压与棋盘前扫。爆压沿美术轴，前扫沿真实伤害线。
extends RefCounted

## 最迟的横向激波消隐时间，单位为战斗秒。
const LIFETIME := 0.36
## 棋盘扫压比外环更早结束，单位为战斗秒。
const SWEEP_LIFETIME := 0.28


## 在 [param canvas] 的局部爆心 [param center] 绘制电光及外环。
## [param age] 为战斗秒，[param phase] 控制破口。
static func draw_local(canvas: CanvasItem, center: Vector2, age: float, phase: float) -> void:
	var pulse: float = (0.84 + 0.16 * smoothstep(0.0, 0.016, age)) * (1.0 - smoothstep(0.026, 0.093, age)) # 单次硬峰后迅速冷却。
	if pulse > 0.007:
		var span: float = lerpf(315.0, 740.0, 1.0 - exp(-52.0 * age)) # 白芯沿弹身横向抢先扩张。
		_draw_slit(canvas, center, Vector2.RIGHT, span, 29.0 + pulse * 15.0,
			Color(1.0, 0.46, 0.08, 0.0), Color(1.0, 0.68, 0.20, pulse * 0.71))
		_draw_slit(canvas, center, Vector2.RIGHT, span * 0.91, 20.0 + pulse * 7.0,
			Color(0.16, 0.57, 1.0, 0.0), Color(0.36, 0.79, 1.0, pulse * 0.85))
		_draw_slit(canvas, center, Vector2.RIGHT, span * 0.81, 8.0,
			Color(0.53, 0.84, 1.0, 0.0), Color(1.0, 0.985, 0.93, pulse))
	if age >= 0.012 and age < LIFETIME:
		_draw_ring(canvas, center, age, phase, -1.0)
		_draw_ring(canvas, center, age, phase, 1.0)


## 沿 [param origin] 到 [param destination] 的真实世界线段绘制低面积前扫。
## [param canvas] 调用前须设置世界到局部的绘制变换。[param age] 为起爆战斗秒。
static func draw_sweep(canvas: CanvasItem, age: float, origin: Vector2, destination: Vector2) -> void:
	if age <= 0.006 or age >= SWEEP_LIFETIME:
		return
	var sweep: Vector2 = destination - origin # 朝向由真实命中点与最远伤害边界共同确定。
	var distance: float = sweep.length() # 世界像素，整道扫压不得越过此投影长度。
	if distance <= 1.0:
		return
	var direction: Vector2 = sweep / distance # 支持同一行的两个行进方向。
	var side: Vector2 = direction.orthogonal() # 纵向开口只在命中行的狭小范围。
	var progress: float = 1.0 - pow(1.0 - clampf((age - 0.006) / 0.171, 0.0, 1.0), 1.31) # 快速递出、接近边缘时收尾。
	var advance: float = distance * progress # 当前前沿沿真实伤害段的推进距离。
	var opacity: float = smoothstep(0.006, 0.034, age) * (1.0 - smoothstep(0.145, SWEEP_LIFETIME, age)) # 扫过后很快消失。
	var wake_length: float = minf(advance, clampf(distance * (0.29 + 0.20 * progress), 34.0, 124.0)) # 仅保留前沿后方的一小截。
	var wake_center: Vector2 = origin + direction * (advance - wake_length * 0.5) # 尾端仍在真实命中点之后。
	_draw_slit(canvas, wake_center - side * 2.0, direction, wake_length * 0.5, 2.5,
		Color(0.10, 0.53, 0.93, 0.0), Color(0.65, 0.93, 1.0, opacity * 0.55))
	_draw_slit(canvas, wake_center + side * 5.5, direction, wake_length * 0.34, 1.2,
		Color(1.0, 0.44, 0.07, 0.0), Color(1.0, 0.77, 0.32, opacity * 0.39))
	var points := PackedVector2Array() # 九个世界坐标绘出窄而前倾的压力弧。
	var colors := PackedColorArray() # 线芯渐隐到两端，留下棋盘可读性。
	for index: int in range(9): # 沿纵向展开两侧开口。
		var ratio: float = -1.0 + float(index) * 0.25 # 居中时处于推进线最前方。
		var drag: float = 14.0 * pow(absf(ratio), 1.56) # 两端拖在前沿之后。
		points.append(origin + direction * maxf(0.0, advance - drag) + side * ratio * lerpf(8.5, 15.5, progress))
		var fade: float = 1.0 - absf(ratio) * absf(ratio) # 纵向两端的柔和压强羽边。
		colors.append(Color(0.76 + 0.24 * fade, 0.91 + 0.065 * fade, 1.0, opacity * fade * 0.82))
	canvas.draw_polyline_colors(points, colors, 1.9, true)


## 在 [param canvas] 的 [param center] 画出 [param direction] 侧的外掠薄环。
## [param age] 为爆炸年龄，[param phase] 控制稳定破口和卷动形状。
static func _draw_ring(canvas: CanvasItem, center: Vector2, age: float, phase: float, direction: float) -> void:
	var travel: float = 1.0 - exp(-25.0 * (age - 0.012)) # 比火流更早抵达外缘。
	var radii := Vector2(lerpf(235.0, 981.0, travel), lerpf(52.0, 199.0, travel)) # 独立推进的横纵方向，单位为素材像素。
	var strength: float = smoothstep(0.012, 0.044, age) * (1.0 - smoothstep(0.075, LIFETIME, age)) # 亮环走完后只剩一层短淡尾缘。
	var warm: float = smoothstep(0.057, 0.20, age) # 蓝白压强初缘逐步转成暖色反光。
	var bright: Color = Color(0.68, 0.92, 1.0).lerp(Color(1.0, 0.76, 0.40), warm) # 内缘冷暖分明。
	var halo: Color = Color(0.10, 0.47, 0.77).lerp(Color(0.87, 0.34, 0.11), warm) # 在白云与亮甲板上给亮线描出轮廓。
	var points := PackedVector2Array() # 局部半环不会跨到画布外缘。
	var rims := PackedColorArray() # 外压纹的透明色。
	var cores := PackedColorArray() # 较细、更亮的环芯。
	for index: int in range(19): # 每半覆盖略小于 180 度，上下留开口。
		var ratio: float = float(index) / 18.0 # 控制半弧首尾渐隐。
		var angle: float = lerpf(-1.45, 1.37, ratio) + direction * (0.05 + phase * 0.13) # 两侧错位，避免整齐重复。
		var ripple: float = sin(angle * 12.0 + phase * 13.0 + direction) * (2.7 + 3.3 * travel) # 压力边缘仅窄幅波动。
		points.append(center + Vector2(direction * (radii.x * cos(angle) + ripple), radii.y * sin(angle) + ripple * 0.51))
		var break_at: float = 0.28 + phase * 0.08 if direction > 0.0 else 0.69 - phase * 0.10 # 局部裂口在视觉上破开外环。
		var gap: float = smoothstep(0.023, 0.17, absf(ratio - break_at)) # 断口没有突然割断的硬边。
		var fade: float = strength * sqrt(maxf(0.0, sin(PI * ratio))) * (0.10 + 0.90 * gap) # 端点和破口共同衰减。
		rims.append(Color(halo, fade * 0.54))
		cores.append(Color(bright, fade * 0.96))
	canvas.draw_polyline_colors(points, rims, lerpf(22.0, 11.0, travel), true)
	canvas.draw_polyline_colors(points, cores, lerpf(10.0, 5.4, travel), true)


## 用 [param canvas] 绘制狭长亮带。[param point] 为中心，[param axis] 为单位轴。
## [param span]、[param width] 是横纵半距，[param tip] 和 [param inner] 为两端和中心的色彩。
static func _draw_slit(canvas: CanvasItem, point: Vector2, axis: Vector2, span: float,
		width: float, tip: Color, inner: Color) -> void:
	if span < 0.05:
		return
	var side: Vector2 = axis.orthogonal() * width # 在狭窄截面内建立压缩高光。
	canvas.draw_polygon(PackedVector2Array([point - axis * span, point - side,
		point + axis * span, point + side]), PackedColorArray([tip, inner, tip, inner]))
