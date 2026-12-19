## 物品图标沿弧线飞向目标并留下折光与回响。效果随一次补间结束。
extends Control

## 尾迹按固定数量的短线段绘制，兼顾曲线平滑和绘制开销。
const TRAIL_SEGMENTS := 10
## 抵达回响的暖金色外弧。
const IMPACT_GOLD := Color("ffc977")

## 由调用方提供的飞行尾迹色和抵达碎光色。
var _tint: Color
## 图标起点，使用表现节点本地坐标。
var _origin: Vector2
## 图标的落点，与起点使用同一坐标系。
var _target: Vector2
## 当前飞行跟随的控件，移动工具栏时仍以真实槽位为准。
var _destination: Control
## 参与飞行的已有物品图标。
var _icon: Texture2D
## 默认保留原色，调用方也可传入自己的色调。
var _icon_modulate := Color.WHITE
## 归一化的画面进度，0 到 1 为飞行，1 到 2 为抵达回响。
var _beat: float = 0.0
## 页面离开或再次成功时替换旧补间。
var _motion: Tween

## [param origin] 为表现节点内的起点，[param target] 的中心为实时落点。
## [param icon] 以 [param icon_tint] 着色，[param tint] 只影响尾迹和碎光。
## 抵达后调用 [param arrive]，目标隐藏或离场时结束表现。[param real_time] 为 true 时以真实秒推进。
func play_transfer(origin: Vector2, target: Control, icon: Texture2D,
		icon_tint: Color, tint: Color, arrive: Callable, real_time: bool = false) -> void:
	stop()
	if not is_instance_valid(target) or not target.is_visible_in_tree():
		return
	_origin = origin
	_destination = target
	_icon = icon
	_icon_modulate = icon_tint
	_tint = tint
	_set_beat(0.0)
	show()
	_motion = create_tween().set_ignore_time_scale(real_time)
	_motion.tween_method(_set_beat, 0.0, 1.0, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_callback(arrive)
	_motion.tween_method(_set_beat, 1.0, 2.0, 0.46).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_callback(hide)

## 上下文变动时收回旧轨迹，后续结果只指向当前可见选项。
func stop() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null
	_destination = null
	hide()

## 根据 [param value] 刷新路径及碎光，动画结束后不再重绘。
func _set_beat(value: float) -> void:
	if not is_instance_valid(_destination) or not _destination.is_visible_in_tree():
		stop()
		return
	var center: Vector2 = _destination.get_global_transform_with_canvas() * (_destination.size * 0.5) # 目标可在自己的画布中缩放或滑动。
	_target = get_global_transform_with_canvas().affine_inverse() * center
	_beat = value
	queue_redraw()

## 分两段绘制飞行和回响，由成交补间决定当前进度。
func _draw() -> void:
	if _beat < 1.0:
		_draw_flight()
	else:
		_draw_impact(_beat - 1.0)

## 沿飞行弧线绘制收尖的尾迹，在物品图标前缘留下高光。
func _draw_flight() -> void:
	var trail_start := maxf(0.0, _beat - 0.27) # 只保留最近一段飞行距离。
	var previous := _arc(trail_start) # 从尾端往物品图标绘制相连的线段。
	var ribbon := _tint.darkened(0.16) # 在浅色羊皮纸上也能保住尾迹的角色色。
	var highlight := _tint.lightened(0.64) # 中心的细亮线表现切面折光。
	for index: int in range(1, TRAIL_SEGMENTS + 1): # 线宽和透明度向物品图标逐步增加。
		var weight := float(index) / TRAIL_SEGMENTS # 尾端为 0，图标处为 1。
		var next := _arc(lerpf(trail_start, _beat, weight)) # 当前线段的终点。
		draw_line(previous, next, Color(_tint, weight * 0.34), 1.0 + weight * 11.0, true)
		draw_line(previous, next, Color(ribbon, weight * 0.78), 0.8 + weight * 4.0, true)
		draw_line(previous, next, Color(highlight, weight * 0.82), 0.5 + weight, true)
		previous = next
	var center := _arc(_beat) # 本体沿相同轨迹停在尾迹最前端。
	var gleam := sin(PI * _beat) # 高光在飞行中段最亮，起止时自然收敛。
	var half_size := Vector2.ONE * (23.0 + 5.0 * gleam) # 中段放大，抵达前恢复到近似原尺寸。
	draw_circle(center, 26.0, Color(_tint, 0.14 * gleam), true, -1.0, true)
	if _icon != null:
		draw_texture_rect(_icon, Rect2(center - half_size, half_size * 2.0), false, _icon_modulate)
	_draw_glint(center + Vector2(-14.0, -17.0), 7.0 * gleam, Color(highlight, gleam))

## 用 [param progress] 推开双层弧光及碎光，保持落点中心可见。
func _draw_impact(progress: float) -> void:
	var remaining := 1.0 - progress # 回响及碎片共享消隐进度。
	var radius := 24.0 + 56.0 * progress # 外圈从铭牌中心向边缘扩张。
	var angle := -1.08 + 0.42 * progress # 对向弧段在扩张时稍微旋开。
	var sweep := 1.72 - 0.48 * progress # 弧端随回响收束。
	draw_arc(_target, radius, 0.0, TAU, 48, Color(_tint, 0.26 * remaining), 1.3, true)
	draw_arc(_target, radius - 6.0, angle, angle + sweep, 16, Color(IMPACT_GOLD, 0.92 * remaining), 2.0, true)
	draw_arc(_target, radius - 6.0, angle + PI, angle + PI + sweep, 16,
		Color(IMPACT_GOLD, 0.92 * remaining), 2.0, true)
	_draw_glint(_target, 19.0 * remaining * remaining, Color(IMPACT_GOLD.lightened(0.57), 0.78 * remaining))
	for index: int in range(8): # 错开碎晶的速度和尺寸以显出层次。
		var direction := Vector2.UP.rotated(TAU * index / 8.0 + 0.18) # 各碎晶的扩散方向。
		var distance := 21.0 + (43.0 + 11.0 * (index % 3)) * progress # 三档扩散距离。
		var length := (7.0 + 2.0 * (index % 2)) * remaining # 每枚碎晶随扩散收尖。
		var color := Color(_tint.lightened(0.5), remaining) # 透明度衰减，保留角色色。
		_draw_glint(_target + direction * distance, length, color)

## 在 [param center] 绘制半长为 [param radius] 的四角星芒，颜色由 [param color] 控制。
func _draw_glint(center: Vector2, radius: float, color: Color) -> void:
	if radius < 0.5:
		return
	var tip := radius * 0.24 # 内角贴近中心，形成晶体边缘的尖锐反光。
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(tip, -tip),
		center + Vector2(radius * 0.76, 0.0),
		center + Vector2(tip, tip),
		center + Vector2(0.0, radius),
		center + Vector2(-tip, tip),
		center + Vector2(-radius * 0.76, 0.0),
		center + Vector2(-tip, -tip),
	]), color)

## 取 [param t] 在起点到落点的飞行弧线上的位置。
func _arc(t: float) -> Vector2:
	return _origin.lerp(_target, t) + Vector2(0.0, -115.0 * sin(PI * t))
