## 大嘴花咬合/吸入/富饶：单画布短寿命，直接使用已结算的世界坐标。
extends Node2D

## 本次战局身份，跨场景或阶段不留旧效果。
var _shot: RepeaterShotContext
## 已冻结的接触点，相对画布位置，最多八个。
var _points: PackedVector2Array = []
## 画布类型：钢牙/普通/巨口或治疗。
var _kind: StringName
## 动画年龄及生命周期，服从战场暂停。
var _age: float = 0.0
var _duration: float = 0.48

## [param host] 为正式战场或受治疗格；[param start] 为实际口部/治疗脚点。
## [param points] 由命中时冻结；不读取已释放的僵尸。
static func emit(host: Node2D, start: Vector2, points: PackedVector2Array, kind: StringName,
		depth: int, shot: RepeaterShotContext = null) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var fx := new() # 独立短命绘制节点，不增加资源纹理。
	fx._shot = shot
	fx._kind = kind
	fx._duration = 0.85 if kind == &"heal" else 0.48
	for point: Vector2 in points: # 每个咬合最多八条可见轨迹。
		if fx._points.size() >= 8:
			break
		fx._points.append(point - start)
	fx.z_as_relative = false
	fx.z_index = depth
	fx.top_level = true
	host.add_child(fx)
	fx.global_position = start
	fx.queue_redraw()

## 正常战斗时间播放，不建立粒子发射器及独立材质。
func _process(delta: float) -> void:
	_age += delta
	if _age >= _duration or (_shot != null and not _shot.is_same_battle()):
		queue_free()
		return
	queue_redraw()

## 解析吸入尾迹、断续咬痕和治疗叶芒，不覆盖战场信息。
func _draw() -> void:
	var t: float = clampf(_age / _duration, 0.0, 1.0) # 当前相位。
	var fade: float = pow(1.0 - t, 1.6) # 快速冲击，平滑消散。
	if _kind == &"heal":
		_draw_heal(t, fade)
		return
	var steel: bool = _kind == &"steel" # 金属撕咬使用暖白火花。
	var giant: bool = _kind == &"giant" # 群体吞噬强调真实吸入方向。
	var dark := Color(0.23, 0.09, 0.30, 0.85 * fade) # 大嘴花深紫轮廓。
	var edge := Color(1.0, 0.88, 0.60, 0.96 * fade) if steel else Color(0.81, 0.98, 0.63, 0.92 * fade)
	for index: int in _points.size(): # 不按所有命中者创建独立节点。
		var point: Vector2 = _points[index] # 实际命中点，允许邻格纵向偏移。
		var direction: Vector2 = (point - Vector2.ZERO).normalized() # 指向口部外侧。
		if direction.is_zero_approx():
			direction = Vector2.RIGHT
		if giant:
			var head: Vector2 = point.lerp(Vector2.ZERO, 1.0 - pow(1.0 - minf(t * 1.8, 1.0), 3.0)) # 加速卷入口中。
			var tail: Vector2 = point.lerp(Vector2.ZERO, maxf(0.0, t * 1.5 - 0.18)) # 长尾滞后于头。
			draw_line(tail, head, Color(dark, dark.a * 0.6), 6.0 * fade + 0.5, true)
			draw_line(tail, head, Color(edge, edge.a * 0.7), 1.8 * fade + 0.4, true)
		if index >= 4:
			continue
		var center: Vector2 = point + Vector2(9.0 * t, 0.0) # 接触后的短促撕裂。
		for tooth: int in range(3): # 三枚错位咬痕呈对向闭合。
			var x: float = float(tooth - 1) * 13.0 # 横向齿距。
			var close: float = 1.0 - minf(t * 5.0, 1.0) # 上下颚迅速夹合。
			var high := center + Vector2(x, -18.0 - close * 14.0)
			var low := center + Vector2(x + 7.0, 13.0 + close * 12.0)
			_slash(high, Vector2(8.0, 18.0), dark, edge, fade)
			_slash(low, Vector2(-8.0, -16.0), dark, edge, fade)
		if steel:
			for spark: int in range(5): # 火花沿着实际接触向外短抛，不绕圈。
				var angle: float = -1.1 + float(spark) * 0.43 # 错峰方向。
				var ray := Vector2.from_angle(angle)
				var tip: Vector2 = center + ray * (12.0 + 48.0 * t)
				draw_line(tip - ray * (15.0 * fade), tip, edge, 1.5 + fade, true)

## [param at] 是咬痕根，[param axis] 是牙齿切入方向，几何随衰减缩短。
func _slash(at: Vector2, axis: Vector2, dark: Color, edge: Color, fade: float) -> void:
	var tip: Vector2 = at + axis * (0.65 + 0.35 * fade) # 尖端保留方向。
	var side: Vector2 = axis.orthogonal().normalized() * (3.8 * fade + 0.4) # 楔形而非长条。
	draw_colored_polygon(PackedVector2Array([at - side, at + side, tip]), dark)
	draw_line(at, tip, edge, 1.1 + 1.5 * fade, true)

## 富饶使用从植物脚边长出的叶形流光，明确标记实际恢复者。
func _draw_heal(t: float, fade: float) -> void:
	for i: int in range(7): # 固定七枚异步叶芒。
		var phase: float = fposmod(t * 1.18 + float(i) * 0.145, 1.0) # 沿上升流错开。
		var x: float = sin(float(i) * 2.4 + phase * 2.2) * (17.0 + 7.0 * phase)
		var point := Vector2(x, -8.0 - phase * 65.0)
		var alpha: float = sin(phase * PI) * fade
		var length: float = 8.0 + 5.0 * alpha
		draw_colored_polygon(PackedVector2Array([point, point + Vector2(-4.0, -length * 0.5),
			point + Vector2(2.0, -length), point + Vector2(5.0, -length * 0.45)]), Color(0.45, 0.87, 0.28, alpha))
		draw_line(point, point + Vector2(2.0, -length), Color(0.92, 1.0, 0.58, alpha), 1.3, true)
