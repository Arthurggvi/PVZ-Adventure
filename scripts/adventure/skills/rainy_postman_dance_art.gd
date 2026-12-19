## 雨中舞前景：水迹把雨天的邮印带到真实卡栏，卡边只显示原生冷却和本次增益。
extends Node2D

## 参考战场画布，用于缩放装饰而不移动真实卡片。
const DESIGN := Vector2(1066.0, 600.0)
## 深蓝徽底，保证雨线盖在浅色场景上仍可辨认。
const INK := Color("172340")
## 邮印内圈和印头的清冷高光。
const ICE := Color("e5f9ff")
## 水纹的蓝绿折射。
const RAIN := Color("72dffa")
## 背光及双圈邮戳的紫色墨迹。
const VIOLET := Color("a99cff")
## 邮印在连续加速中巡回的周期，单位为游戏秒。
const POSTMARK_PERIOD: float = 2.05

## 真实出战卡栏；每次重绘直接投影当前仍可见的卡片。
var _slots: CardSlotRoot
## 低画质省略部分水迹与镜头装饰，卡牌反馈保持完整。
var _reduced: bool
## 已经过的加速游戏秒。
var _age: float = 0.0
## 结算时确定的真实加速时长。
var _duration: float = 0.0

## 保存 [param slots] 的真实 HUD 引用；[param reduced] 为是否裁剪可选装饰。
func _init(slots: CardSlotRoot, reduced: bool) -> void:
	_slots = slots
	_reduced = reduced

## 以已经经过的游戏秒 [param age] 和实际效果总秒数 [param duration] 请求重绘。
func paint(age: float, duration: float) -> void:
	_age = age
	_duration = duration
	queue_redraw()

## 按当前战场画布预留操作区，先绘水花、再绘真实卡槽和状态标记。
func _draw() -> void:
	if _duration <= 0.0 or not is_instance_valid(_slots):
		return
	var from_canvas: Transform2D = get_global_transform_with_canvas().affine_inverse() # 同时适配战场画布跟随与 HUD 画布。
	var view: Rect2 = from_canvas * get_viewport().get_visible_rect() # 当前演出节点的局部可见区域。
	var fit: float = minf(view.size.x / DESIGN.x, view.size.y / DESIGN.y) # 围绕 1066×600 等比换算线宽。
	var remaining: float = maxf(0.0, _duration - _age) # 使用战斗秒，暂停时停在同一帧。
	var water_opacity: float = smoothstep(0.0, 0.20, _age) * smoothstep(0.0, 0.54, remaining) # 雨脚先于 HUD 徽标消失。
	_draw_waterwork(view, fit, water_opacity)
	var bounds := Rect2() # 可见真实卡面的外包框，为到达轨迹和持续时间徽标提供锚点。
	var ordinal: int = 0 # 只对实际可见卡片排连续邮印。
	for card: Card in _slots.curr_cards: # 界面过滤依循真实战斗卡片，临时邮包不参与加速反馈。
		if not is_instance_valid(card) or not card.is_visible_in_tree() or card.card_context != Card.CardContext.Battle:
			continue
		var transform: Transform2D = from_canvas * card.get_global_transform_with_canvas() # 包含 HUD 缩放和实际卡片移动。
		var rect: Rect2 = transform * Rect2(Vector2.ZERO, card.size) # 使用该卡面实测大小。
		if not rect.has_area() or not view.intersects(rect):
			continue
		bounds = bounds.merge(rect) if bounds.has_area() else rect
		_draw_card(card, rect, ordinal, fit, remaining)
		ordinal += 1
	if not bounds.has_area():
		return
	_draw_dispatch(view, bounds, fit)
	_draw_timer(view, bounds, fit, remaining)

## [param view] 内的落雨水迹由固定数量的透视漩涡组成。[param fit] 与 [param opacity] 决定笔触。
func _draw_waterwork(view: Rect2, fit: float, opacity: float) -> void:
	for curl: int in range(2 if _reduced else 4): # 各着水点散在战场纵深内，水纹低而薄。
		var x: float = 0.13 + fposmod(float(curl) * 0.39 + 0.63, 0.76) # 两侧的迂回水痕大于中间的水痕。
		var y: float = 0.66 + fposmod(float(curl) * 0.109, 0.25) # 反光留在较低的地表落点。
		var center: Vector2 = view.position + view.size * Vector2(x, y) # 战场变化时保留雨迹的构图位置。
		var cycle: float = fposmod(_age * 0.63 + float(curl) * 0.33, 1.0) # 水纹的重复相位。
		var flash: float = sin(cycle * PI) * opacity # 波峰散尽后才循环。
		var trail := PackedVector2Array() # 一道向外展开的压扁旋线。
		for tip: int in range(27): # 统一点数便于一批提交一整道水纹。
			var t: float = float(tip) / 26.0 # 从细内卷到外溢水纹的路径比例。
			var a: float = t * 7.8 - cycle * 1.9 + float(curl) * 1.5 # 水流内卷方向。
			var radius: float = (9.0 + 22.0 * cycle + 49.0 * t * t) * fit # 外端柔和向外展开。
			trail.append(center + Vector2.from_angle(a) * Vector2(radius, radius * 0.23))
		draw_polyline(trail, Color(VIOLET, flash * 0.27), 5.5 * fit, true)
		draw_polyline(trail, Color(ICE, flash * 0.62), 1.5 * fit, true)
		var glints := PackedVector2Array() # 雨滴跳起的少量短光痕。
		for drop: int in range(4): # 同一处积水溅起几滴，轨迹长短错开。
			var point: Vector2 = center + Vector2((float(drop) - 1.5) * cycle * 33.0, -sin(cycle * PI) * (12.0 + float(drop) * 3.0)) * fit # 短小抛物线。
			glints.append(point)
			glints.append(point + Vector2(2.0, 5.0 - 3.0 * cycle) * fit)
		draw_multiline(glints, Color(RAIN, flash * 0.72), 1.6 * fit, true)

## [param view] 是安全区，[param bounds] 是真实卡栏。首枚飞印从棋盘侧翼飞抵卡栏，[param fit] 调整笔宽。
func _draw_dispatch(view: Rect2, bounds: Rect2, fit: float) -> void:
	if _age >= 0.88:
		return
	var takeoff: Vector2 = view.position + view.size * Vector2(0.92, 0.55) # 与从右侧卷入的雨前沿同一方向。
	var target: Vector2 = Vector2(bounds.position.x + 18.0 * fit, bounds.end.y + 2.0 * fit) # 真实卡栏首枚邮印接收处。
	var bend: Vector2 = view.position + view.size * Vector2(0.74, 0.135) # 飞印在抵达卡栏前向上切弯。
	var travel: float = ease(clampf(_age / 0.69, 0.0, 1.0), 0.67) # 雨印进场后逐渐刹停。
	var opacity: float = smoothstep(0.0, 0.10, _age) * (1.0 - smoothstep(0.62, 0.88, _age)) # 交给真实卡面上的连锁水印。
	for filament: int in range(2 if _reduced else 3): # 水尾以三股细丝留出速度和回旋方向。
		var points := PackedVector2Array() # 单股尾迹合批提交。
		for section: int in range(25): # 只绘旅程最后一段，避免一条线长期横穿棋盘。
			var t: float = lerpf(maxf(0.0, travel - 0.40), travel, float(section) / 24.0) # 当前尾梢所在的二次贝塞尔参数。
			var p: Vector2 = takeoff.lerp(bend, t).lerp(bend.lerp(target, t), t) # 二次曲线同时经过两个切向插值。
			p.y += sin(float(section) * 0.23 + float(filament) * 1.8) * (1.0 - float(section) / 24.0) * 18.0 * fit
			points.append(p)
		draw_polyline(points, Color(VIOLET, opacity * 0.29), (6.0 - float(filament)) * fit, true)
		draw_polyline(points, Color(RAIN, opacity * 0.82), (2.2 - float(filament) * 0.32) * fit, true)
	var head: Vector2 = takeoff.lerp(bend, travel).lerp(bend.lerp(target, travel), travel) # 水纹头部是可以辨认的邮印而非光球。
	_draw_seal(head, (14.0 + 10.0 * travel) * fit, lerpf(-0.8, 0.13, travel), opacity)

## 在 [param card] 的真实 [param rect] 周围绘制水纹，按 [param ordinal] 错峰；[param fit] 为缩放，[param remaining] 为增益剩余秒。
func _draw_card(card: Card, rect: Rect2, ordinal: int, fit: float, remaining: float) -> void:
	var delay: float = minf(float(ordinal) * 0.065, 0.68) # 水印依次经过每个实际卡位。
	var local_age: float = _age - 0.30 - delay # 邮印到达后才染亮该卡边缘。
	var visibility: float = smoothstep(-0.13, 0.20, local_age) * smoothstep(0.0, 0.34, remaining) # 卡槽收到水印后保留持续边光。
	if visibility <= 0.0:
		return
	var cycle: float = fposmod(maxf(0.0, local_age), POSTMARK_PERIOD) # 每次接触时在该卡槽走同一条竖向水路。
	var pass_amount: float = smoothstep(0.0, 0.58, cycle) # 邮戳沿真实卡牌的外侧上行。
	var flash: float = smoothstep(0.0, 0.12, cycle) * (1.0 - smoothstep(0.30, 0.64, cycle)) # 盖印仅在经过时明亮，不遮挡常用卡图。
	var edge: float = minf(fit, rect.size.x / 52.0) # 长卡栏缩小后，卡边装饰同步缩小。
	var frame: Rect2 = rect.grow(1.7 * edge) # 角签和水轨留在卡片的外沿。
	var arms: Vector2 = Vector2(11.0, 13.0) * edge # 航邮角签的大小，随实卡缩放。
	for quadrant: int in range(4): # 四个切角围绕真实卡面，不绘底色。
		var side := Vector2(-1.0 if quadrant % 2 == 0 else 1.0, -1.0 if quadrant < 2 else 1.0) # 朝向卡面外侧。
		var corner: Vector2 = frame.get_center() + side * frame.size * 0.5 # 所在角的画布坐标。
		var bracket := PackedVector2Array([corner - Vector2(arms.x, 0.0) * side, corner - Vector2(3.0, 0.0) * side * edge, corner - Vector2(0.0, 3.0) * side * edge, corner - Vector2(0.0, arms.y) * side]) # 圆角斜切处露出纸白折线。
		draw_polyline(bracket, Color(INK, visibility * 0.77), 3.8 * edge, true)
		draw_polyline(bracket, Color(RAIN, visibility * (0.58 + flash * 0.4)), 1.55 * edge, true)
	if card._is_cooling:
		var filled: float = 1.0 - clampf(card._cool_timer / maxf(0.001, card._cool_mask.max_value), 0.0, 1.0) # 与原冷却遮罩同源，同样支持额外冷却。
		var bottom := Vector2(frame.position.x, frame.end.y - 4.0 * edge) # 左边水银线始终避开卡上费用和字样。
		var tip := Vector2(bottom.x, lerpf(bottom.y, frame.position.y + 4.0 * edge, filled)) # 水银头精确跟随已恢复的比例。
		if filled > 0.0:
			draw_line(bottom, tip, Color(VIOLET, visibility * 0.65), 3.5 * edge, true)
		draw_circle(tip, 2.2 * edge, Color(ICE, visibility), true, -1.0, true)
	if flash > 0.0:
		var stamp := Vector2(frame.end.x, lerpf(frame.end.y, frame.position.y + 6.0 * edge, pass_amount)) # 小邮戳沿右边缘扫过。
		_draw_seal(stamp, (7.0 + 3.2 * flash) * edge, lerpf(-0.42, 0.15, pass_amount), visibility * flash)

## 带航邮信封和三道注销线的邮印。[param center]、[param radius] 为节点局部像素，[param rotation] 为角度，[param opacity] 为透明度。
func _draw_seal(center: Vector2, radius: float, rotation: float, opacity: float) -> void:
	draw_set_transform(center, rotation, Vector2.ONE * radius / 12.0)
	draw_circle(Vector2.ZERO, 12.5, Color(VIOLET, opacity * 0.38), true, -1.0, true)
	draw_circle(Vector2.ZERO, 10.6, Color(INK, opacity * 0.80), true, -1.0, true)
	draw_arc(Vector2.ZERO, 11.1, -0.30, TAU - 0.30, 32, Color(ICE, opacity * 0.95), 1.25, true)
	draw_arc(Vector2.ZERO, 8.3, 0.44, 5.46, 24, Color(VIOLET, opacity * 0.92), 0.9, true)
	draw_rect(Rect2(-5.5, -3.2, 11.0, 6.8), Color(RAIN, opacity), false, 1.0)
	draw_polyline(PackedVector2Array([Vector2(-5.4, -3.0), Vector2(0.0, 0.9), Vector2(5.4, -3.0)]), Color(ICE, opacity), 0.9, true)
	var cancellation := PackedVector2Array() # 注销线是邮戳独有的尾迹，并不覆盖卡面中心。
	for stripe: int in range(3): # 中间一道长，两侧两道短。
		var y: float = (float(stripe) - 1.0) * 3.6 # 套印间距。
		cancellation.append(Vector2(-13.0, y))
		cancellation.append(Vector2(-20.5 - (4.0 if stripe == 1 else 0.0), y - 1.8))
	draw_multiline(cancellation, Color(RAIN, opacity * 0.88), 1.2, true)
	draw_set_transform(Vector2.ZERO)

## [param bounds] 下方的滴水徽标使用真实 [param remaining]，宽度与位置按 [param view]、[param fit] 适配。
func _draw_timer(view: Rect2, bounds: Rect2, fit: float, remaining: float) -> void:
	var opacity: float = smoothstep(0.0, 0.34, _age) * smoothstep(0.0, 0.16, remaining) # 状态牌最后退场，让读数接近真实归零。
	var left: float = clampf(bounds.position.x, view.position.x + 5.0 * fit, view.end.x - 151.0 * fit) # 清楚显示在真实卡槽左下方。
	var right: float = minf(view.end.x - 6.0 * fit, maxf(bounds.end.x, left + 145.0 * fit)) # 至少容纳一个完整状态牌。
	var baseline := Vector2(left, bounds.end.y + 7.0 * fit) # 两条持续时间水线从卡栏底侧出发。
	var span: float = right - left # 宽度随实际卡栏展开。
	var active_end: Vector2 = baseline + Vector2(span * clampf(remaining / _duration, 0.0, 1.0), 0.0) # 消耗线完全由真实加速时长决定。
	draw_line(baseline, Vector2(right, baseline.y), Color(INK, 0.82 * opacity), 5.2 * fit, true)
	draw_line(baseline, active_end, Color(VIOLET, 0.92 * opacity), 3.5 * fit, true)
	draw_line(baseline, active_end, Color(RAIN, opacity), 1.6 * fit, true)
	draw_circle(active_end, 3.05 * fit, Color(ICE, opacity), true, -1.0, true)
	draw_set_transform(baseline + Vector2(0.0, 5.0) * fit, 0.0, Vector2.ONE * fit)
	var tablet := PackedVector2Array([Vector2(0, 0), Vector2(137, 0), Vector2(127, 22), Vector2(8, 22), Vector2(0, 15)]) # 邮政防水铭牌的倒切轮廓。
	draw_colored_polygon(tablet, Color(INK, opacity * 0.93))
	draw_polyline(PackedVector2Array([Vector2(0, 0), Vector2(137, 0), Vector2(127, 22), Vector2(8, 22), Vector2(0, 15), Vector2(0, 0)]), Color(VIOLET, opacity * 0.69), 0.85, true)
	draw_polyline(PackedVector2Array([Vector2(8, 13), Vector2(13, 5), Vector2(18, 13), Vector2(13, 17), Vector2(8, 13)]), Color(RAIN, opacity * 0.96), 1.2, true)
	draw_line(Vector2(77, 5), Vector2(77, 17), Color(RAIN, opacity * 0.42), 0.9, true)
	var font: Font = ThemeDB.fallback_font # 跟随 Godot 的战斗界面字体回退。
	draw_string(font, Vector2(24, 16), Global.localization.revision_text("ui.adventure.skills.rainy_postman_dance_art._draw_timer", "雨中舞"), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(ICE, opacity))
	draw_string(font, Vector2(85, 16), "%04.1f s" % remaining, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color(RAIN, opacity))
	draw_set_transform(Vector2.ZERO)
