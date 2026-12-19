## 柯洛战场机械与契约回执共用的铜件刻面。只缓存一张很小的柔光纹理。
extends RefCounted

## 铜缘和机械轴承周围的单通道柔光，不持有战场或卡片实例。
static var _light: GradientTexture2D

## 在 [param host] 的 [param center] 绘制尺寸为 [param size] 的椭圆光斑，[param tint] 自带透明度。
static func glow(host: CanvasItem, center: Vector2, size: Vector2, tint: Color) -> void:
	if tint.a <= 0.01:
		return
	if _light == null:
		var falloff := Gradient.new() # 中央缓慢衰减，边缘完全透明。
		falloff.offsets = PackedFloat32Array([0.0, 0.24, 0.61, 1.0])
		falloff.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.70), Color(1, 1, 1, 0.24), Color(1, 1, 1, 0)])
		_light = GradientTexture2D.new()
		_light.width = 64
		_light.height = 64
		_light.gradient = falloff
		_light.fill = GradientTexture2D.FILL_RADIAL
		_light.fill_from = Vector2(0.5, 0.5)
		_light.fill_to = Vector2(1.0, 0.5)
	host.draw_texture_rect(_light, Rect2(center - size * 0.5, size), false, tint)

## 在 [param host] 上从 [param start] 至 [param end] 拼合铜条，两侧由 [param inner]、
## [param outer] 半径和 [param dark]、[param bright] 的透明度控制。角度范围须小于一整圈。
static func brass_band(host: CanvasItem, inner: float, outer: float, start: float, end: float,
		dark: Color, bright: Color) -> void:
	var points := PackedVector2Array() # 先沿外边正走，再沿内边倒回，组成一片环形铜箔。
	var colors := PackedColorArray() # 外缘照亮，截面内侧保留深色。
	var segments: int = clampi(ceili((end - start) * outer * 0.12), 5, 38) # 按弧长限制 CPU 端顶点数。
	for index: int in range(segments + 1): # 沿外缘正向采样。
		var ray: Vector2 = Vector2.from_angle(lerpf(start, end, float(index) / float(segments))) # 本截面的径向坐标。
		points.append(ray * outer)
		colors.append(bright.lerp(dark, absf(ray.x + ray.y * 0.48) * 0.29))
	for index: int in range(segments, -1, -1): # 反向补齐内缘以封闭色带。
		var ray: Vector2 = Vector2.from_angle(lerpf(start, end, float(index) / float(segments))) # 与外缘截面同角度。
		points.append(ray * inner)
		colors.append(dark)
	host.draw_polygon(points, colors)

## [param host] 上 [param rect] 内的八边切角形，由 [param bevel] 像素控制磨角。
## [param top]、[param bottom] 提供上下双色，[param rim] 描刻金边。
static func plaque(host: CanvasItem, rect: Rect2, bevel: float, top: Color, bottom: Color, rim: Color) -> void:
	var left: float = rect.position.x # 纸边或金属边左端。
	var top_edge: float = rect.position.y # 票据的光照上端。
	var right: float = rect.end.x # 纸边或金属边右端。
	var foot: float = rect.end.y # 票据渐深的下端。
	var points := PackedVector2Array([ # 切角八边形的顺时针顶点。
		Vector2(left + bevel, top_edge), Vector2(right - bevel, top_edge), Vector2(right, top_edge + bevel),
		Vector2(right, foot - bevel), Vector2(right - bevel, foot), Vector2(left + bevel, foot),
		Vector2(left, foot - bevel), Vector2(left, top_edge + bevel)
	])
	host.draw_polygon(points, PackedColorArray([top, top, top, bottom, bottom, bottom, bottom, top]))
	if rim.a > 0.01:
		points.append(points[0])
		host.draw_polyline(points, rim, 1.1, true)

## [param host] 上 [param center] 处的小型切面火星。[param angle] 令 [param size] 的长轴沿运动方向，[param tint] 控制颜色。
static func glint(host: CanvasItem, center: Vector2, angle: float, size: Vector2, tint: Color) -> void:
	var normal: Vector2 = Vector2.from_angle(angle) # 片状火星的有向长轴。
	var side: Vector2 = normal.orthogonal() # 向两侧各铺开半个宽度。
	host.draw_colored_polygon(PackedVector2Array([
		center + normal * size.x, center + side * size.y, center - normal * size.x * 0.48, center - side * size.y
	]), tint)
