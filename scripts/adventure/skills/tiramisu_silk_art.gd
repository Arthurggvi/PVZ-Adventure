## 提拉米苏的丝缎、植物刻花和露珠刻面。多株共用一张柔光纹理，无逐株材质。
extends RefCounted

## 花瓣由不对称的折面组成，Y 负轴为花瓣展开方向。
const PETAL_EDGE := [
	Vector2(-0.08, 0.08), Vector2(-0.31, -0.08), Vector2(-0.52, -0.36),
	Vector2(-0.49, -0.65), Vector2(-0.34, -0.88), Vector2(-0.12, -0.99),
	Vector2(0.09, -0.94), Vector2(0.30, -1.04), Vector2(0.49, -0.81),
	Vector2(0.52, -0.53), Vector2(0.38, -0.28), Vector2(0.14, -0.07)
]
## 沿折痕绘制的花瓣中脉。
const PETAL_FOLD := [Vector2(0, -0.01), Vector2(0.08, -0.27), Vector2(0.18, -0.63), Vector2(0.24, -0.91)]
## 单角色共用的局部柔光缓存，不保留任何战斗对象。
static var _soft_light: GradientTexture2D

## 在 [param host] 的 [param center] 铺设 [param size] 的薄雾，[param color] 已包含透明度。
static func mist(host: CanvasItem, center: Vector2, size: Vector2, color: Color) -> void:
	if color.a <= 0.01:
		return
	if _soft_light == null:
		var gradient := Gradient.new() # 离花蕊稍远处很快过渡到透明。
		gradient.offsets = PackedFloat32Array([0.0, 0.18, 0.47, 0.77, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.76), Color(1, 1, 1, 0.32), Color(1, 1, 1, 0.09), Color(1, 1, 1, 0)])
		_soft_light = GradientTexture2D.new()
		_soft_light.width = 64
		_soft_light.height = 64
		_soft_light.gradient = gradient
		_soft_light.fill = GradientTexture2D.FILL_RADIAL
		_soft_light.fill_from = Vector2(0.5, 0.5)
		_soft_light.fill_to = Vector2(1.0, 0.5)
	host.draw_texture_rect(_soft_light, Rect2(center - size * 0.5, size), false, color)

## [param host] 在 [param root] 处绘制一片宽长为 [param size] 的花瓣，绕根部旋转 [param turn]。
## [param tint] 是瓣面底色，[param shadow] 随折面变化，[param alpha] 控制全片可见度。
static func petal(host: CanvasItem, root: Vector2, turn: float, size: Vector2, tint: Color, shadow: Color, alpha: float) -> void:
	if alpha <= 0.01 or size.x < 1.0 or size.y < 1.0:
		return
	var outline := PackedVector2Array() # 花瓣的折面顶点直接变换到世界坐标。
	var colors := PackedColorArray() # 近根处压暗，浅色沿瓣尖向外透射。
	var transform := Transform2D(turn, root) # 同一花瓣只计算一次旋转基向量。
	for edge: Vector2 in PETAL_EDGE: # 采样预制轮廓，无逐帧随机形变。
		outline.append(transform * (edge * size))
		var lighting: float = clampf(0.21 - edge.y * 0.78 + edge.x * 0.18, 0.0, 1.0) # 折痕两侧的亮度略有差别。
		colors.append(Color(shadow.lerp(tint.lightened(0.41), lighting), alpha * (0.78 + lighting * 0.22)))
	host.draw_polygon(outline, colors)
	outline.append(outline[0])
	host.draw_polyline(outline, Color(shadow, alpha * 0.69), clampf(size.x * 0.057, 0.85, 2.4), true)
	if size.y < 12.0:
		return
	var vein := PackedVector2Array() # 透光色勾勒由根部通往瓣尖的中脉。
	for fold: Vector2 in PETAL_FOLD: # 将花瓣原始中脉投影到同一刻面。
		vein.append(transform * (fold * size))
	host.draw_polyline(vein, Color(tint.lightened(0.80), alpha * 0.71), clampf(size.x * 0.044, 0.78, 1.34), true)

## [param host] 在 [param center] 展开一朵象牙花。[param radius] 控制瓣长，
## [param turn] 为绕花芯的旋角，[param tint]、[param shadow] 与 [param alpha] 决定瓣面色光。
static func blossom(host: CanvasItem, center: Vector2, radius: float, turn: float, tint: Color, shadow: Color, alpha: float) -> void:
	for layer: int in 2: # 长瓣呈五角开放，内圈第二层短瓣错开其间。
		var scale: float = 1.0 - float(layer) * 0.46 # 内圈短瓣托起花蕊的白光。
		for index: int in (5 if layer == 0 else 3): # 层数固定，避免保护期间随目标再分配粒子。
			var angle: float = turn + float(index) * (TAU / (5.0 if layer == 0 else 3.0)) + float(layer) * 0.46 # 内外瓣互相错开。
			petal(host, center, angle, Vector2(radius * 0.73, radius) * scale,
				tint.lightened(float(layer) * 0.22), shadow, alpha * (0.82 + float(layer) * 0.17))
	host.draw_circle(center, radius * 0.175, Color(shadow, alpha * 0.90), true, -1.0, true)
	host.draw_circle(center, radius * 0.115, Color(tint.lightened(0.63), alpha), true, -1.0, true)

## 在 [param host] 的 [param first] 与 [param last] 之间悬挂薄纱。
## [param rise] 为中段弓高，[param width] 为夹层厚度，[param motion] 推进风向。
## [param tint] 和 [param shade] 分别给亮脊与卷边着色。
static func veil(host: CanvasItem, first: Vector2, last: Vector2, rise: float, width: float, motion: float,
		tint: Color, shade: Color) -> void:
	if tint.a <= 0.01:
		return
	var high := PackedVector2Array() # 远侧的丝缎边缘。
	var spine := PackedVector2Array() # 连接两个渐变夹层的半透明亮脊。
	var low := PackedVector2Array() # 近侧薄边随风褶宽度变化。
	var direction: Vector2 = last - first # 只有全场帷幕使用最高的丝带采样数。
	var normal: Vector2 = direction.normalized().orthogonal() # 固定法线避免褶皱交叉。
	var segments: int = clampi(ceili(direction.length() / 12.0), 8, 26) # 局部目标的短缎用更轻量的三角化。
	for step: int in range(segments + 1): # 有限采样，柔化丝带的轮廓。
		var ratio: float = float(step) / float(segments) # 在两端挂点之间的比例。
		var bow: float = sin(ratio * PI) # 弧形中段向上拱，两端保持在原位置。
		var wave: float = sin(ratio * TAU * 1.46 + motion) # 相位沿幅宽旅行。
		var point: Vector2 = first.lerp(last, ratio) + normal * (rise * bow + wave * width * bow * 0.41) # 夹层共用的中脊。
		var half: float = maxf(0.9, width * (0.19 + 0.81 * bow) * (0.71 + 0.29 * wave)) # 两端仍保有最小宽度以维持多边形有效。
		high.append(point - normal * half * 0.59)
		spine.append(point)
		low.append(point + normal * half)
	_veil_half(host, spine, high, Color(tint, tint.a * 0.79), Color(shade, shade.a * 0.06))
	_veil_half(host, spine, low, Color(tint, tint.a * 0.59), Color(shade, shade.a * 0.42))
	host.draw_polyline(low, Color(shade, shade.a * 0.44), 1.55, true)
	host.draw_polyline(spine, Color(tint.lightened(0.57), tint.a * 0.76), 1.43, true)

## [param host] 两道曲线 [param ridge] 与 [param edge] 之间插值 [param light]、[param dark]，形成一层薄纱。
static func _veil_half(host: CanvasItem, ridge: PackedVector2Array, edge: PackedVector2Array, light: Color, dark: Color) -> void:
	var face: PackedVector2Array = ridge.duplicate() # 一侧正向、一侧回环组成无自交的薄纱平面。
	var shades := PackedColorArray() # 两端自然消隐，边线不修成硬孔。
	for index: int in ridge.size(): # 中脊颜色向中心聚集。
		var ratio: float = float(index) / float(ridge.size() - 1) # 两端透明度随宽度降低。
		shades.append(Color(light, light.a * (0.23 + sin(ratio * PI) * 0.77)))
	for index: int in range(edge.size() - 1, -1, -1): # 外缘反向封口。
		var ratio: float = float(index) / float(edge.size() - 1) # 纱边也在两端淡出。
		face.append(edge[index])
		shades.append(Color(dark, dark.a * (0.18 + sin(ratio * PI) * 0.82)))
	host.draw_polygon(face, shades)
