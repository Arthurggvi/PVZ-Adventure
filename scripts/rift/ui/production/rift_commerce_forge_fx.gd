## 工件接触点上的一次性机械细节。加工过程中绘制，结束立即释放。
extends Node2D

## 锻造台上的旧铜、钢、热光分别代表结构、受力及熔融处。
const BRASS := Color("#c19a57")
## 钢钳和碎壳的冷色内面。
const STEEL := Color("#678d99")
## 接触点与冲击路径上的高温边缘。
const GLOW := Color("#ffe79a")
## 工具外圈压暗以保留工件轮廓。
const EDGE := Color("#382e35")
## 当前机械动作身份。
var _action: String
## 接触前后共享的归一化时间。
var _t: float = 0.0
## 副卡或产出物的真实缩略图，可为空。
var _art: Texture2D
## 星标行相对于材料中心的位置。
var _stars: Vector2
## 抽屉相对于材料中心的位置。
var _drawer: Vector2

## 工件可读轮廓的半轴，避免机械细节只落在大图中心。
var _half: Vector2
## 展品立绘中心相对于工具实际击点的位置，二者不必重合。
var _body: Vector2

## [param action] 决定机构，[param duration] 为秒，[param art] 可提供真实材料缩图。
## [param stars] 和 [param drawer] 是相对于接触点的落点；[param extent] 为立绘尺寸，[param body] 为工件中心相对击点的偏移。
func play(action: String, duration: float, art: Texture2D, stars: Vector2, drawer: Vector2, extent: Vector2, body: Vector2) -> void:
	_action = action
	_art = art
	_stars = stars
	_drawer = drawer
	_body = body
	_half = Vector2(clampf(extent.x * 0.28, 55, 145), clampf(extent.y * 0.43, 63, 152))
	var movement := create_tween().set_ignore_time_scale(true) # 与房间时间缩放解耦。
	movement.tween_method(_advance, 0.0, 1.0, duration)
	movement.tween_callback(queue_free)

## [param value] 推进本次加工并局部重绘。
func _advance(value: float) -> void:
	_t = value
	modulate.a = 1.0 - smoothstep(0.94, 1.0, value)
	queue_redraw()

## 每帧只绘制活跃机构的局部轮廓。
func _draw() -> void:
	match _action:
		"upgrade": _hammer()
		"fusion": _fusion()
		"enchant": _clamps()
		"extract": _extract()
		"upgrade_book", "upgrade_affix": _shell()
		"reroll": _rings()

## [param start]、[param end] 指定归一化时段；返回该段内钳制后的进度。
func _segment(start: float, end: float) -> float:
	return clampf((_t - start) / (end - start), 0.0, 1.0)

## [param point] 为星心，[param radius] 为外半径；实心星首先从受击面形成。
func _star(point: Vector2, radius: float) -> void:
	var vertices := PackedVector2Array() # 交替内外点形成五角星。
	for index in range(10): # 五个尖角及五个内角。
		vertices.append(point + Vector2.from_angle(index * PI / 5.0 - PI / 2.0) * radius * (1.0 if index % 2 == 0 else 0.46))
	draw_colored_polygon(vertices, GLOW)

## 锤面接触后才喷出新星，新星沿拱线落入实际星标行。
func _hammer() -> void:
	if _t < 0.32:
		return
	var flight := _segment(0.35, 0.92) # 从冲击点飞往星标的时间。
	var point := Vector2.ZERO.lerp(_stars, flight) - Vector2.DOWN * sin(flight * PI) * 63.0 # 上拱弧线。
	_star(point, 3.0 + 10.0 * _segment(0.32, 0.42) * (1.0 - 0.46 * flight))
	if flight > 0.0 and flight < 1.0:
		draw_line(point + Vector2(-7, 8), point + Vector2(-15, 15), BRASS, 2.0, true)

## 副卡沿半圈以上的螺线收紧至同一光点，随后光圈向外扩展。
func _fusion() -> void:
	var inward := _segment(0.0, 0.54) # 到达主材料中心时归零半径。
	var angle := -2.8 + inward * TAU * 0.87 # 旋入路径累计弧度。
	var radius := (1.0 - inward) * (_half.x + 63.0) # 半径由材料槽向中心递减。
	var center := Vector2(cos(angle), sin(angle) * 0.78) * radius # 俯视工台的椭圆螺线。
	if inward < 1.0:
		var trail := PackedVector2Array() # 螺线尾迹沿同一椭圆，始终衔接副材料。
		for step in range(9): # 小段曲线避免长残影掩盖主材。
			var previous := maxf(0.0, inward - float(8 - step) * 0.012) # 取先前轨迹点。
			var bearing := -2.8 + previous * TAU * 0.87 # 对应之前的局部角度。
			trail.append(Vector2(cos(bearing), sin(bearing) * 0.78) * (1.0 - previous) * (_half.x + 63.0))
		if inward > 0.01:
			draw_polyline(trail, Color(BRASS, 0.72), 3.0, true)
		_token(center, 53.0 * (1.0 - 0.78 * inward), STEEL)
	else:
		var pulse := _segment(0.54, 0.87) # 熔合后重新展开的光圈。
		draw_circle(Vector2.ZERO, 4.0 + 7.0 * (1.0 - pulse), Color(GLOW, 1.0 - pulse))
		draw_arc(Vector2.ZERO, 3.0 + pulse * _half.x, 0.0, TAU, 32, Color(GLOW, 1.0 - pulse), 2.0, true)

## 左右夹爪固定工件，再使宝石停顿对位、压入插座并点亮连接线。
func _clamps() -> void:
	var close := _segment(0.0, 0.24) - _segment(0.82, 1.0) # 两侧夹爪的闭合距离。
	for side in [-1, 1]: # 一对夹爪镜像闭合。
		var jaw := _body + Vector2(side * (_half.x + 42.0 - 46.0 * close), _half.y * 0.18) # 内侧钳口。
		draw_line(jaw, jaw + Vector2(side * 33.0, 0), EDGE, 13.0, true)
		draw_line(jaw - Vector2(0, 21), jaw + Vector2(0, 21), STEEL, 8.0, true)
	var align := _segment(0.18, 0.42) # 初段靠近后保留约一成时长的悬停。
	var snap := _segment(0.55, 0.65) # 宝石最后一段快速入槽。
	var gem := Vector2(23.0 * (1.0 - align), -116.0 + 77.0 * align + 39.0 * snap) # 垂向送入。
	draw_colored_polygon(PackedVector2Array([gem + Vector2.UP * 17, gem + Vector2.RIGHT * 12, gem + Vector2.DOWN * 17, gem + Vector2.LEFT * 12]), Color("#a9f3d8"))
	for side in [-1, 1]: # 双侧线路由插座向外点亮。
		var reach := _segment(0.65, 0.85) * _half.x * 0.73 # 当前亮线长度。
		draw_line(Vector2.ZERO, Vector2(side * reach, reach * 0.22), Color("#bdf7dc"), 2.0, true)

## 拉丝逐次断裂，释放的材料沿上拱轨迹落入右侧抽屉。
func _extract() -> void:
	var pull := _segment(0.08, 0.56) # 拉伸后的钳尖位置。
	var tip := Vector2(8 + 37 * pull, -6 - 72 * pull) # 钳尖局部坐标。
	if _t < 0.62:
		for index in range(3): # 三根丝错时断裂。
			if _t < 0.52 + index * 0.035:
				draw_line(Vector2(index * 9 - 9, 7), tip, Color("#cfede6"), 2.5, true)
		draw_line(tip, tip + Vector2(7, -12), STEEL, 4.0, true)
		draw_line(tip + Vector2(4, 2), tip + Vector2(19, -3), BRASS, 4.0, true)
	else:
		var eject := _segment(0.62, 1.0) # 抛出后飞往抽屉。
		_token(tip.lerp(_drawer, eject) - Vector2.DOWN * sin(eject * PI) * 54, 32.0 - 18.0 * eject, Color("#c4e6db"))

## [param center] 为材料中心，[param radius] 为图像尺寸系数，[param tint] 为缺少缩图时的轮廓色。
func _token(center: Vector2, radius: float, tint: Color) -> void:
	var rect := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0) # 缩图占用的局部区域。
	if _art != null:
		var size_fit := _art.get_size() # 保留真实副卡与书本缩图的原长宽比。
		size_fit *= (2.0 * radius) / maxf(1.0, maxf(size_fit.x, size_fit.y))
		draw_texture_rect(_art, Rect2(center - size_fit * 0.5, size_fit), false)
	else:
		draw_rect(rect, EDGE)
		draw_rect(rect.grow(-2), tint, false, 2.0)
		draw_line(center + Vector2(-radius * 0.5, 2), center + Vector2(radius * 0.5, -2), tint, 2.0)

## 熔壳沿工件外围上升；相邻壳片的亮缝张开后沿法线向外抛落。
func _shell() -> void:
	var rise := _segment(0.0, 0.38) # 熔壳从工作台边缘上升。
	var split := _segment(0.48, 0.90) # 碎片脱离材料的距离比例。
	for index in range(10): # 十块不规则侧壳环绕工件，中心始终保留立绘。
		var angle := index * TAU / 10.0 # 各碎片的初始朝向。
		var ray := Vector2.from_angle(angle) # 材料表面的局部法线。
		var center := _body + ray * _half * 0.81 + Vector2.DOWN * (1.0 - rise) * 55 + ray * split * 69 + Vector2.DOWN * split * split * 29 # 裂开后向外散开的碎片。
		var tangent := ray.orthogonal() * (_half.x * 0.19 + index % 3 * 2.0) # 不同宽度的壳缘。
		var tip := center + ray * (15.0 + float(index % 4) * 2.0) # 迎光的破裂外缘。
		var face := PackedVector2Array([center - tangent, tip, center + tangent, center - ray * 8]) # 不规则薄壳。
		var alpha := rise * (1.0 - split) # 壳片脱离工件后消隐。
		draw_colored_polygon(face, Color(BRASS.lerp(GLOW, rise * 0.49), alpha * 0.90))
		draw_line(center - tangent, tip, Color(GLOW, alpha), 3.0, true)
		draw_line(tip, center + tangent * 0.75, Color(GLOW, alpha * 0.74), 2.0, true)

## 不同圈径的转环错时制动，定位标记抵达竖轴后各自退入底座。
func _rings() -> void:
	draw_set_transform(_body, 0.0, Vector2(1.0, _half.y / _half.x))
	for index in range(3): # 外、中、内三只黄铜环逐次锁止。
		var stop := 0.47 + 0.14 * index # 单环制动时刻。
		var spin := 1.0 - pow(1.0 - _segment(0.0, stop), 2) # 减速进入共同定位线。
		var retract := _segment(stop + 0.04, stop + 0.20) # 停稳后退回工台。
		var radius := (_half.x * 0.72 + 17.0 * index) * (1.0 - retract * 0.8) # 各圈独立半径。
		var angle := (spin - 1.0) * TAU * (1.0 + index * 0.38) - PI / 2 # 指示槽方向。
		var ink := Color(BRASS.lerp(GLOW, spin * 0.4), 1.0 - retract) # 退入底座后淡出。
		draw_arc(Vector2.ZERO, radius, angle + 0.12, angle + TAU - 0.12, 60, ink, 3.5, true)
		draw_line(Vector2.from_angle(angle) * (radius - 8), Vector2.from_angle(angle) * (radius + 8), ink, 2.0, true)
