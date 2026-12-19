## 单次局部粒子群。静态种子决定方向；仅存活的粒子群请求重绘。
extends Node2D

## 发射样式取自引起粒子的实际操作。
var _kind: String
## 亮片基色沿用商品或工具的材质色。
var _tint: Color
## 归一化时间由节点绑定的短补间驱动。
var _age: float = 0.0

## 商品受压时的轮廓半轴；小型加工溅射无需设置。
var _edge := Vector2.ZERO

## [param kind] 选择受力方向，[param tint] 指定材质色，[param extent] 是当前立绘尺寸；结束后释放整群粒子。
func emit(kind: String, tint: Color, extent: Vector2 = Vector2.ZERO) -> void:
	_kind = kind
	_tint = tint
	_edge = Vector2(clampf(extent.x * 0.41, 44.0, 172.0), clampf(extent.y * 0.34, 35.0, 145.0))
	var lifetime := 0.41 if kind == "buy" else 0.38 # 较大商品的轮廓爆点比细碎加工火花稍长。
	var tail := create_tween().set_ignore_time_scale(true) # 粒子独立于工具的下一次动作。
	tail.tween_method(_advance, 0.0, 1.0, lifetime)
	tail.tween_callback(queue_free)

## [param age] 是本帧归一化寿命。刷新范围只覆盖这个局部节点。
func _advance(age: float) -> void:
	_age = age
	queue_redraw()

## 在工具接触点按固定出射角绘制，收敛、旋转及上升对应不同加工力。
func _draw() -> void:
	if _kind == "buy":
		_purchase()
		return
	var ink := _tint # 按寿命衰减后作几何轮廓颜色。
	ink.a *= 1.0 - _age
	for index in range(9): # 每颗粒子拥有固定角度及不同射程。
		var angle := -PI + (index + 0.5) * PI / 9.0 # 上半平面的扇形发射角。
		var ray := Vector2.from_angle(angle) # 初始出射方向。
		var reach := 20.0 + float((index * 17) % 39) # 不均匀射程，单位为画布像素。
		var point := ray * reach * _age + Vector2.DOWN * 21.0 * _age * _age # 默认抛物线碎屑。
		match _kind:
			"fusion":
				point = ray * (1.0 - _age) * reach
			"extract":
				point = Vector2(ray.x * reach * 0.26, -reach * _age)
			"enchant", "upgrade_book", "upgrade_affix":
				point = Vector2.from_angle(index * TAU / 9.0) * reach * _age * 0.65
			"reroll":
				point = Vector2(sin(index + _age * 4.0) * 13.0, -reach * _age)
				draw_arc(point, 2.0 + 4.0 * _age, angle, angle + PI, 6, ink, 1.5, true)
				continue
		draw_line(point, point - ray * (3.0 + 3.0 * (1.0 - _age)), ink, 2.0, true)

## 从受压商品的外缘向四面迸发，金白亮芯在深色木纹和商品亮部均可辨认。
func _purchase() -> void:
	var travel := 1.0 - pow(1.0 - _age, 2.4) # 前半段快速外射，末段自然减速。
	var alpha := 1.0 - smoothstep(0.33, 1.0, _age) # 保留冲击前几帧的清晰边缘。
	var gold := Color("#efb855").lerp(_tint, 0.20) # 金色混入商品自己的品级色。
	var white := Color("#fff2c8") # 即使商品本体色暗，冲击仍有可见亮芯。
	for index in range(22): # 不等角、不同长短的二十二条外射线。
		var angle := TAU * index / 22.0 + 0.08 * sin(index * 2.3) # 避开规则的放射图案。
		var ray := Vector2.from_angle(angle) # 沿受压轮廓法线向外。
		var reach := 88.0 + float((index * 37) % 67) # 每条火线向外行进约 90 至 150 像素。
		var point := ray * _edge + ray * travel * reach + Vector2.DOWN * _age * _age * 19.0 # 冲击后有很轻的重力。
		var length := (14.0 + float(index * 7 % 24)) * (1.0 - 0.64 * _age) # 拖尾随材质冷却而缩短。
		draw_line(point - ray * length, point, Color(gold, alpha * 0.91), 3.8, true)
		draw_line(point - ray * length * 0.4, point, Color(white, alpha), 2.2, true)
		if index % 4 == 1:
			var core := point + ray * 9.0 # 六枚短促星屑脱离主火线。
			var r := (5.0 + float(index % 3)) * (1.0 - 0.55 * _age) # 小星屑有尖角而不铺满背景。
			draw_colored_polygon(PackedVector2Array([core - Vector2(0,r),core + Vector2(r * 0.55,0),core + Vector2(0,r),core - Vector2(r * 0.55,0)]), Color(white, alpha))
	if _age < 0.39:
		var flash := 1.0 - _age / 0.39 # 碎弧在火线伸长前迅速消隐。
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, _edge.y / _edge.x))
		for index in range(4): # 四段短弧勾出受力轮廓，不覆盖商品内部。
			var start := 0.18 + index * PI * 0.5 # 避免闭合边框。
			draw_arc(Vector2.ZERO, _edge.x + 15.0 * travel, start, start + 0.48, 12, Color(white, flash * 0.8), 3.0, true)
