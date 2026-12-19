## 冥弹原有墨刃、银裂、幽影使用相同几何流，不增加独立画布。
extends RefCounted
const Record = preload("res://scripts/fx/repeater/repeater_trail_record.gd")
const Batch = preload("res://scripts/fx/repeater/repeater_trail_batch.gd")
var _history: PackedVector2Array
var _age: float
var _stopped: bool
var _position: Vector2
var _batch: Batch

func emit(record: Record,batch: Batch) -> void:
	_history=record._points
	_age=record._age
	_stopped=record._retire_age>=0
	_position=record.position
	_batch=batch
	_draw()

func to_local(point: Vector2) -> Vector2:
	return point-_position

func _draw() -> void:
	var sample_count: int = _history.size() # 当前有效的世界空间采样数。
	if sample_count < 2:
		return
	var quality: int = RepeaterVisualBudget.quality() # 并发只影响装饰层，黑色主刃始终保留。
	var stride: int = 1 if quality == RepeaterVisualBudget.FULL else (2 if quality == RepeaterVisualBudget.MEDIUM else 3) # 单次最多二十四点。
	var path := PackedVector2Array() # 真实飞行曲线，不以固定方向假造尾迹。
	for index: int in range(0, sample_count, stride): # 先过滤重复采样，静止弹体不会产生退化画布数据。
		var point: Vector2 = to_local(_history[index]) # 旧世界点映射到当前弹头所在的画布。
		if path.is_empty() or path[-1].distance_squared_to(point) > 0.0025:
			path.append(point)
	var head: Vector2 = to_local(_history[-1]) # 精确连接最后采样点，低预算也不提前断尾。
	if path.is_empty() or path[-1].distance_squared_to(head) > 0.0025:
		path.append(head)
	if path.size() < 2:
		return
	var shadow_path: PackedVector2Array = _wisp_path(path, 3.0, 0.0) # 主刃轻微摆动，轮廓仍紧贴真实轨迹。
	_ribbon(shadow_path, 12.0, Color(0.12, 0.10, 0.21, 0.0), Color(0.13, 0.14, 0.23, 0.40)) # 大轮廓薄雾只铺低透明度。
	_ribbon(shadow_path, 8.2, Color(0.035, 0.025, 0.070, 0.0), Color(0.016, 0.020, 0.035, 0.92)) # 不透明主刃与草地建立明确黑色剪影。
	var silver_path: PackedVector2Array = _wisp_path(path, 3.2, PI) # 银裂在黑色魂焰中穿行，与主刃反相。
	_ribbon(silver_path, 1.3, Color(0.26, 0.34, 0.52, 0.0), Color(0.70, 0.84, 0.98, 0.84))
	_ribbon(silver_path, 0.42, Color(0.50, 0.63, 0.80, 0.0), Color(0.96, 0.98, 1.0, 0.91)) # 白色只保留亚像素裂芯，不形成整片白尾。
	if quality != RepeaterVisualBudget.CHEAP:
		for side: int in range(2): # 两条宽度和错相不同的分叉幽烟。
			var wisp: PackedVector2Array = _wisp_path(path, 9.0 + float(side) * 3.0, float(side) * PI + 0.8) # 两侧飘逸幅度仍在单格范围内。
			var hue: Color = Color(0.40, 0.54, 0.70, 0.31) if side == 0 else Color(0.40, 0.31, 0.63, 0.27) # 青银与紫影仅作边缘辅色。
			_ribbon(wisp, 2.8, Color(hue, 0.0), hue)
			_ribbon(wisp, 0.55, Color(hue, 0.0), Color(0.69, 0.79, 0.91, 0.46))
	if quality == RepeaterVisualBudget.FULL:
		_draw_echoes(path) # 低预算去掉鬼影，主刃层级仍完整。
	if not _stopped:
		var heading: Vector2 = (path[-1] - path[-2]).normalized() # 刃尖跟随真实弹道转向。
		var normal: Vector2 = heading.orthogonal() # 上下两道银裂抱住原生深银弹体。
		_batch.draw_texture_rect(RepeaterVisualPalette.halo_texture(), Rect2(head - Vector2(22.0, 17.0), Vector2(44.0, 34.0)), false, Color(0.29, 0.40, 0.66, 0.19))
		for side: int in [-1, 1]: # 向后拉长的两个弯刃构成锋利的弹头外轮廓。
			var fin := PackedVector2Array([head + heading * 11.0, head - heading * 2.0 + normal * float(side) * 10.0, head - heading * 26.0 + normal * float(side) * 7.0, head - heading * 7.0 + normal * float(side) * 5.0]) # 四点简单凹刃，不依赖曲线自动三角化。
			_batch.draw_colored_polygon(fin, Color(0.075, 0.085, 0.14, 0.84))
			_batch.draw_polyline(PackedVector2Array([fin[2], fin[1], fin[0]]), Color(0.63, 0.77, 0.94, 0.78), 0.9, true)
func _wisp_path(path: PackedVector2Array, amplitude: float, phase: float) -> PackedVector2Array:
	var result := PackedVector2Array() # 与原路径同样有界的装饰中心线。
	var opening: float = clampf(path[0].distance_to(path[-1]) / 45.0, 0.0, 1.0) # 出膛短轨迹压低波幅，避免轮廓突然张开。
	for index: int in range(path.size()): # 两端侧摆归零，始终准确接回弹头。
		var unit: float = float(index) / float(path.size() - 1) # 旧尾到新头的比例。
		var tangent: Vector2 = path[mini(index + 1, path.size() - 1)] - path[maxi(0, index - 1)] # 实际路径的近似切线。
		var displacement: float = sin(unit * TAU * 1.15 - _age * 6.2 + phase) * sin(unit * PI) * amplitude * opening # 水墨般连续蜿蜒，不随机抖动。
		result.append(path[index] + tangent.normalized().orthogonal() * displacement)
	return result
func _ribbon(path: PackedVector2Array, width: float, tail: Color, head: Color) -> void:
	_batch.ribbon(path,width,tail,head,true)
func _draw_echoes(path: PackedVector2Array) -> void:
	for echo: int in range(3): # 固定三枚残影，无额外节点或生命周期。
		var unit: float = 0.25 + float(echo) * 0.23 # 分散在尾迹中段，避开实际弹头。
		var index: int = mini(int(unit * float(path.size() - 1)), path.size() - 2) # 留一后继点计算方向。
		var angle: float = (path[index + 1] - path[index]).angle() # 原生豌豆形状的长轴朝向飞行方向。
		var size: Vector2 = Vector2(14.0 + unit * 11.0, 8.0 + unit * 7.0) # 越接近弹头越接近原生尺寸。
		_batch.draw_set_transform(path[index], angle)
		_batch.draw_texture_rect(RepeaterVisualPalette.PEA_TEXTURE, Rect2(-size * 0.57, size * 1.14), false, Color(0.59, 0.67, 0.84, unit * 0.18))
		_batch.draw_texture_rect(RepeaterVisualPalette.PEA_TEXTURE, Rect2(-size * 0.5, size), false, Color(0.025, 0.028, 0.055, unit * 0.48))
	_batch.draw_set_transform(Vector2.ZERO) # 后续刃尖绘制必须恢复原坐标。
