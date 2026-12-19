## 场景引导的局部墨迹。按真实控件画接触、拖动和落点，不需要全屏遮罩。
extends RefCounted

## 一次动作演示的总秒数，之后保留静态定位。
const DURATION := 3.6
## 可操作物件的淡金线与落点的淡绿线。
const SOURCE := Color("f4db9d")
## 可放置区域的对比色。
const TARGET := Color("d4edb7")
## 让细墨迹在明暗场景下都能辨认的底描。
const SHADOW := Color("24271e")
## 纸签和 HUD 共用的墨色。
const PAPER := Color("252e25")
## 纸签内主要提示文字。
const LETTERS := Color("f4e9cb")

## 返回纸签状态的同尺寸底版。[param active] 用于可关闭按钮的交互反馈。
static func tag_skin(active: bool = false) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new() # 金色细边沿用旅程 HUD，不依赖一张通用提示图。
	skin.bg_color = Color("48543d") if active else Color(PAPER, 0.97)
	skin.border_color = Color("bcac7c") if active else Color("978b66")
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(8)
	if not active:
		skin.shadow_color = Color(0.06, 0.08, 0.06, 0.42)
		skin.shadow_size = 6
		skin.shadow_offset = Vector2(0, 3)
	return skin

## [param tag] 纸签控件，[param drag] 是否为拖放或撕封。记号位于文字边缘。
static func mark_tag(tag: Control, drag: bool) -> void:
	var unit: float = tag.size.y * 0.45 # 平等缩放两种动作记号。
	var center: Vector2 = Vector2(unit * 1.05, tag.size.y * 0.5) # 以纸签左侧留白为基准。
	if drag:
		tag.draw_line(center + Vector2(-0.40, 0.26) * unit, center + Vector2(0.35, -0.25) * unit, SOURCE, 1.6, true)
		tag.draw_polyline(PackedVector2Array([center + Vector2(0.04, -0.28) * unit, center + Vector2(0.35, -0.25) * unit, center + Vector2(0.27, 0.04) * unit]), SOURCE, 1.6, true)
		tag.draw_circle(center + Vector2(-0.40, 0.26) * unit, unit * 0.12, SOURCE, true, -1, true)
	else:
		tag.draw_circle(center, unit * 0.28, SOURCE, false, 1.45, true)
		tag.draw_circle(center, unit * 0.10, SOURCE, true, -1, true)

## [param cue] 引导画层，[param rects] 当前锚区，[param age] 展示秒数，[param drag] 是否拖放。
## [param trace_points] 是可选的直接手势路径。常规指引保持物件中央可见。
static func draw(cue: Control, rects: Array[Rect2], age: float, drag: bool, trace_points: PackedVector2Array) -> void:
	var unit: float = clampf(cue.size.y / 600.0, 0.75, 1.6) # 以项目视口的逻辑像素为基础。
	if trace_points.size() == 2 and not rects.is_empty():
		var from_viewport: Transform2D = cue.get_global_transform_with_canvas().affine_inverse() # 实物端点已由持有它的界面投影。
		_trace(cue, from_viewport * trace_points[0], from_viewport * trace_points[1], age, unit, false)
		return
	var transfer: bool = drag and rects.size() == 2 # 必须同时看到源与目标才演示动作。
	for index: int in rects.size(): # 每个候选只有轻量的角标，避免遮住整组卡面。
		var landing: bool = transfer and index == 1 # 落点除了颜色，还有贴近物件的定位节奏。
		var ink: Color = TARGET if landing else SOURCE # 暖色物件、冷绿落点。
		var reveal: float = smoothstep(0.03 + index * 0.045, 0.37 + index * 0.045, age) # 候选依次落墨。
		_corners(cue, rects[index], ink, reveal, unit)
	if transfer:
		var target: Vector2 = rects[1].get_center() # 真实格位或弹槽的中心。
		var pickup: Vector2 = _edge_toward(rects[0], target) # 从牌缘拿起，避免挡住卡面和数据。
		_trace(cue, pickup, target, age, unit, true)

## [param area] 锚点局部区域，[param ink] 区分类别的颜色，[param reveal] 显影比例，[param unit] 逻辑缩放。
static func _corners(cue: Control, area: Rect2, ink: Color, reveal: float, unit: float) -> void:
	if reveal <= 0.0:
		return
	var margin: float = lerpf(12.0, 4.0, reveal) * unit # 显影时向真实边缘收拢。
	var bounds: Rect2 = area.grow(margin) # 不覆盖物件中央。
	var arm: float = clampf(minf(bounds.size.x, bounds.size.y) * 0.19, 6.0 * unit, 20.0 * unit) * reveal # 随控件缩放的角标。
	var curve: float = minf(4.5 * unit, arm * 0.4) # 小圆角看起来像两笔相接。
	for side: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]: # 四角共用形状。
		var point: Vector2 = bounds.get_center() + bounds.size * 0.5 * side # 当前外角。
		var inward_x := Vector2(-side.x, 0) # 沿上或下边向内。
		var inward_y := Vector2(0, -side.y) # 沿左或右边向内。
		var line := PackedVector2Array([point + inward_x * arm, point + inward_x * curve, point + (inward_x + inward_y) * curve * 0.28, point + inward_y * curve, point + inward_y * arm]) # 折线近似墨迹圆角。
		cue.draw_polyline(line, Color(SHADOW, reveal * 0.64), 4.8 * unit, true)
		cue.draw_polyline(line, Color(ink, reveal * 0.91), 1.8 * unit, true)

## 返回 [param area] 朝向 [param toward] 的牌缘抓取点。
static func _edge_toward(area: Rect2, toward: Vector2) -> Vector2:
	var delta: Vector2 = toward - area.get_center() # 连到落点的方向。
	var half: Vector2 = area.size * 0.5 # 用完整长宽分别做交点。
	var edge: float = 1.0 / maxf(0.001, maxf(absf(delta.x) / half.x, absf(delta.y) / half.y)) # 方框边缘参数。
	return area.get_center() + delta * minf(0.78 * edge, 0.65)

## [param start] 抓取点，[param end] 松手点，[param age] 秒，[param unit] 逻辑缩放，[param bent] 是否走弧线。
static func _trace(cue: Control, start: Vector2, end: Vector2, age: float, unit: float, bent: bool) -> void:
	var offset: Vector2 = end - start # 源至目的地的主方向。
	if offset.length() < 5.0:
		return
	var bow: Vector2 = offset.orthogonal().normalized() * clampf(offset.length() * 0.13, 8.0 * unit, 44.0 * unit) if bent else Vector2.ZERO # 长路径用低弧度留出物件前景。
	if absf(offset.y) > absf(offset.x) and bow.x < 0.0:
		bow = -bow
	var written: float = smoothstep(0.30, 1.40, age) # 同一条路径先显影，再由指针经过。
	var tail: float = lerpf(0.9, 0.56, smoothstep(2.45, DURATION, age)) # 安静后仍能辨认方向。
	var count: int = clampi(ceili(offset.length() / (14.0 * unit)), 5, 42) # 短墨段按视口长度裁放。
	for index: int in count: # 笔迹露到当前进度，不会突然画整条线。
		var segment: float = float(index) / count # 这一笔的起始参数。
		if segment >= written:
			break
		var a: Vector2 = _point(start, end, bow, segment) # 本笔起点。
		var b: Vector2 = _point(start, end, bow, minf(written, (index + 0.48) / count)) # 本笔末端。
		cue.draw_line(a, b, Color(SHADOW, 0.68 * tail), 4.2 * unit, true)
		cue.draw_line(a, b, Color(SOURCE, tail), 1.8 * unit, true)
	var tip: float = smoothstep(1.11, 1.43, age) # 轨迹到达后，箭头才出现在终点。
	if tip > 0.0:
		var tangent: Vector2 = (end - _point(start, end, bow, 0.94)).normalized() # 终点切线与弧线对齐。
		var neck: Vector2 = end - tangent * 14.0 * unit * tip # 箭头宽度根据显影比例增加。
		var arm: Vector2 = tangent.orthogonal() * 6.0 * unit * tip # 对称的两个箭翼。
		var head := PackedVector2Array([neck + arm, end, neck - arm]) # 方向指向真实位置。
		cue.draw_polyline(head, Color(SHADOW, tail), 5.0 * unit, true)
		cue.draw_polyline(head, Color(TARGET if bent else SOURCE, tail), 2.2 * unit, true)
	_play_gesture(cue, start, end, bow, age, unit)

## 鼠标与触屏共用一次按住、移动、松手的短示范。[param age] 单位为秒。
static func _play_gesture(cue: Control, start: Vector2, end: Vector2, bow: Vector2, age: float, unit: float) -> void:
	var held: float = smoothstep(0.56, 0.83, age) * (1.0 - smoothstep(1.79, 2.14, age)) # 指针握住物件的可见浓度。
	if held > 0.0:
		var progress: float = smoothstep(0.85, 1.78, age) # 在抓取点先停留，再平滑移动。
		var at: Vector2 = _point(start, end, bow, progress) # 指针尖端沿真实轨迹移动。
		var size: float = unit * lerpf(1.12, 0.95, sin(progress * PI)) # 轻微收紧表现按住。
		var cursor := PackedVector2Array([at, at + Vector2(5, 19) * size, at + Vector2(9, 13) * size, at + Vector2(15, 16) * size, at + Vector2(18, 13) * size, at + Vector2(12, 9) * size, at + Vector2(18, 6) * size]) # 原生指针的热点在首个顶点。
		cue.draw_colored_polygon(cursor, Color(LETTERS, held))
		cursor.append(at)
		cue.draw_polyline(cursor, Color(SHADOW, held), 1.8 * size, true)
	var release: float = smoothstep(1.77, 2.27, age) # 松开后只留下一个短扩散的接触印。
	if release > 0.0 and release < 1.0:
		cue.draw_arc(end, (8.0 + 16.0 * release) * unit, 0, TAU, 24, Color(TARGET, 0.85 * (1.0 - release)), 2.0 * unit, true)

## 沿 [param start] 到 [param end] 的连线计算 [param progress] 处由 [param bow] 产生的侧向弧度。
static func _point(start: Vector2, end: Vector2, bow: Vector2, progress: float) -> Vector2:
	return start.lerp(end, progress) + bow * sin(PI * progress)
