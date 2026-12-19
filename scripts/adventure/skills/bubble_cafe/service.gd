## 玻璃海茶具图集与局部绘制。切入和战场共用轮廓，不分配逐粒节点，不消耗战斗随机数。
extends RefCounted

## 两行手绘器物，所有裁切按原始 836 像素图集取样。
const ITEMS := preload("res://assets/adventure/environment_fx/bubble_cafe/service.webp")
## 茶浪和冲击前景的奶沫茶冠。
const LIQUID := preload("res://assets/adventure/environment_fx/bubble_cafe/tea.webp")
## 白瓷壶，底部中心是受力点。
const POT := Rect2(12, 20, 405, 331)
## 茶杯连托碟，杯面位于局部高度约 22% 处。
const CUP := Rect2(448, 76, 352, 262)
## 匙柄在左、匙头在右，便于按飞行轴旋转。
const SPOON := Rect2(10, 574, 401, 96)
## 金鱼朝右，尾部保留透明余量。
const FISH := Rect2(426, 448, 394, 359)
## 受力后先向两侧翻开、再塌落的奶沫。
const CROWN := Rect2(0, 374, 836, 436)
## 釉边的暖白色。
const CREAM := Color("fff2cb")
## 浓茶高光。
const HONEY := Color("ffb348")
## 金蓝互补色，用于保留泡泡的玻璃海识别。
const GLASS := Color("79f5eb")
## 茶具落地后向实际范围展开的奶沫拉花。
const ROSETTE := preload("res://shaders/adventure/bubble_cafe/rosette.gdshader")

## 在 [param host] 背后创建受 [param extent] 限定的冲击面，返回由原生时钟更新的材质。
static func rosette(host: Node2D, extent: Vector2) -> ShaderMaterial:
	var surface := ColorRect.new() # 面片严格局限于着地点周围，不读整屏。
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.position = -extent * 1.19
	surface.size = extent * 2.38
	surface.z_index = -1
	var shader := ShaderMaterial.new() # 每个爆点只有一份时间参数。
	shader.shader = ROSETTE
	shader.set_shader_parameter(&"phase",host.global_position.dot(Vector2(0.07,0.13)))
	shader.set_shader_parameter(&"extent",extent)
	shader.set_shader_parameter(&"age",-1.0)
	surface.material = shader
	host.add_child(surface)
	return shader

## 在 [param canvas] 的 [param center] 绘制图集 [param source]，按 [param width] 等比缩放并使用 [param alpha] 混合。
static func item(canvas: Node2D, source: Rect2, center: Vector2, width: float, alpha: float = 1.0) -> void:
	var size := source.size * (width / source.size.x) # 宽度统一用本地像素。
	canvas.draw_texture_rect_region(ITEMS, Rect2(center - size * 0.5, size), source, Color(Color.WHITE, alpha))

## 在 [param canvas] 的 [param center] 绘制釉面四芒。由 [param radius]、[param hue] 和 [param alpha] 控制尖端与柔光。
static func glint(canvas: Node2D, center: Vector2, radius: float, hue: Color, alpha: float) -> void:
	if radius < 0.25 or alpha < 0.01:
		return
	MingLanternArt.glow(canvas, center, Vector2.ONE * radius * 3.3, Color(hue, alpha * 0.61))
	var ray := Vector2(radius * 0.72, 0.0) # 水平反光略短。
	var peak := Vector2(0.0, radius) # 竖向尖芒。
	var joint := Vector2.ONE * radius * 0.17 # 四芒中央最窄处。
	canvas.draw_colored_polygon(PackedVector2Array([
		center - peak, center + Vector2(joint.x, -joint.y), center + ray, center + joint,
		center + peak, center + Vector2(-joint.x, joint.y), center - ray, center - joint,
	]), Color(hue.lerp(Color.WHITE, 0.72), alpha))

## 从 [param canvas] 的 [param origin] 向上飘出两股热气。以 [param age] 秒错开，受 [param height] 与 [param alpha] 控制。
static func steam(canvas: Node2D, origin: Vector2, age: float, height: float, alpha: float) -> void:
	for strand: int in 2: # 细蒸汽绕粗蒸汽错位上升。
		var points := PackedVector2Array() # 连续曲线避免接缝。
		var colors := PackedColorArray() # 越靠近顶端越稀薄。
		var phase := float(strand) * 3.1 - age * 5.0 # 波峰从杯口向上移动。
		for i: int in 17: # 每股最多十六段。
			var t := float(i) / 16.0 # 自下而上归一化。
			var drift := sin(phase + t * 8.2) * (0.05 + t * 0.11) + (strand - 0.5) * 0.18 # 两股分别向两侧偏。
			points.append(origin + Vector2(drift, -t) * height)
			colors.append(Color(CREAM if strand == 0 else GLASS, alpha * (1.0 - t) * (0.47 + 0.27 * sin(t * 9.0 + phase))))
		canvas.draw_polyline_colors(points, colors, 2.8 - strand, true)

## 将 [param canvas] 的茶冠按 [param age] 秒展至 [param width]，以 [param height] 为顶点高度，原点即水线。
static func crown(canvas: Node2D, age: float, width: float, height: float) -> void:
	if age < 0.0 or age >= 0.76:
		return
	var t := age / 0.76 # 展开与下坠使用不同速度。
	var spread := 1.0 - exp(-t * 6.7) # 先向外冲开，后减速铺平。
	var lift := 0.12 + 0.88 * (1.0 - exp(-t * 13.0)) * (1.0 - smoothstep(0.19, 0.94, t)) # 下落后只留细边。
	var size := Vector2(width * (0.31 + 0.69 * spread), height * lift) # 与实际覆盖范围同步。
	canvas.draw_texture_rect_region(LIQUID, Rect2(size * Vector2(-0.5, -0.82), size), CROWN,
		Color(Color.WHITE, 1.0 - smoothstep(0.27, 1.0, t)))

## [param canvas] 以 [param origin] 为圆心，按 [param span] 半径、[param age] 秒与 [param count] 颗数喷出抛物线茶珠。
static func drops(canvas: Node2D, origin: Vector2, span: Vector2, age: float, count: int) -> void:
	for index: int in count: # 固定黄金角分布，无需存储粒子列表。
		var seed := index * 2.399963 # 将飞行方向与飞行时长分离。
		var t := (age - 0.037 * (index % 4)) / (0.47 + 0.42 * fposmod(seed, 1.0)) # 出射时间错开。
		if t <= 0.0 or t >= 1.0:
			continue
		var arc := t * (1.0 - t) * 4.0 # 重力使茶珠下落。
		var at := origin + Vector2(cos(seed), sin(seed) * 0.27) * span * (1.0 - pow(1.0 - t, 2)) # 水平受阻减速。
		at.y -= span.y * (0.34 + 0.58 * fposmod(seed * 3.1, 1.0)) * arc
		var r := (1.7 + 3.3 * fposmod(seed * 7.3, 1.0)) * minf(span.x / 85.0, 1.0) # 场内小颗粒受像素预算限制。
		var opacity := 1.0 - smoothstep(0.57, 1.0, t) # 落回水面前消散。
		if index % 4 == 0:
			glint(canvas, at, r * 2.4, CREAM, opacity * arc)
		else:
			var tone := HONEY if index % 3 else GLASS # 下缘透光，顶端只留一粒白色反射。
			canvas.draw_circle(at, r, Color(tone.darkened(0.44), opacity * 0.71), true, -1.0, true)
			canvas.draw_circle(at + Vector2(0.12, 0.24) * r, r * 0.73, Color(tone, opacity), true, -1.0, true)
			canvas.draw_circle(at - Vector2(0.21, 0.32) * r, r * 0.32, Color(CREAM, opacity), true, -1.0, true)
