## 双发原有彗尾、光丝、星冠几何的集中绘制版本；共享画布接收真实轨迹。
extends RefCounted
const Record = preload("res://scripts/fx/repeater/repeater_trail_record.gd")
const Batch = preload("res://scripts/fx/repeater/repeater_trail_batch.gd")
var _points: PackedVector2Array
var _age: float
var _kind: StringName
var _palette: PackedColorArray
var _ornate: bool
var _celestial: bool
var _phase: float
var _retire_age: float
var _position: Vector2
var _batch: Batch

func emit(record: Record, batch: Batch, glow: bool) -> void:
	_points=record._points
	_age=record._age
	_kind=record._kind
	_palette=record._palette
	_ornate=record._ornate
	_celestial=record._celestial
	_phase=record._phase
	_retire_age=record._retire_age
	_position=record.position
	_batch=batch
	if glow:
		_draw_glow()
	else:
		_draw()

func to_local(point: Vector2) -> Vector2:
	return point-_position

func _draw() -> void:
	if _ornate:
		_draw_ornate_trail()
		return
	for index: int in range(1, _points.size()): # 时间较新的片段更亮、更粗。
		var weight: float = float(index) / float(_points.size()) # 使尾端自然收尖。
		var a: Vector2 = to_local(_points[index - 1]) # 旧世界采样转为当前局部画布。
		var b: Vector2 = to_local(_points[index]) # 新世界采样。
		var color: Color = _palette[1] # 保留主体色，不靠纯白堆亮。
		color.a = weight * weight * 0.42
		_batch.draw_line(a, b, color, 1.0 + 4.0 * weight, true)
		if _kind == &"hades" and index % 3 == 0:
			_batch.draw_texture_rect(RepeaterVisualPalette.PEA_TEXTURE, Rect2(a - Vector2.ONE * 9.0, Vector2.ONE * 18.0), false, Color(0.025, 0.02, 0.035, weight * 0.55))
		if _kind == &"morning" or _kind == &"kaguya" or _kind == &"star_dark" or _kind == &"star_light":
			var pulse: float = pow(0.5 + 0.5 * sin(_age * 8.0 + index * 1.9), 3.0) # 错相闪烁不整齐开关。
			var spark: Vector2 = a + Vector2(0.0, sin(index * 3.7 + _age * 2.0) * 6.0) # 小幅旁逸的纯装饰。
			_batch.draw_texture_rect(RepeaterVisualPalette.STAR_TEXTURE, Rect2(spark - Vector2.ONE * 3.0, Vector2.ONE * 6.0), false, Color(_palette[2], pulse * weight * 0.65))
func _draw_glow() -> void:
	if _ornate:
		_draw_ornate_glow()
		return
	var onset: float = RepeaterVisualPalette.smooth(_age / 0.07) # 出膛光在数帧内展开。
	var pulse: float = 0.85 + 0.15 * sin(_age * 6.0) # 缓慢呼吸代替突变闪灭。
	var halo: float = 38.0 if _kind != &"shock" else 27.0 # 铅黑弹更克制。
	if _retire_age < 0.0:
		_batch.draw_texture_rect(RepeaterVisualPalette.halo_texture(), Rect2(Vector2.ONE * -halo * 0.5, Vector2.ONE * halo), false, Color(_palette[2], 0.24 * onset * pulse))
	for index: int in range(1, _points.size()): # 柔光沿实际尾迹连续渐细。
		var weight: float = float(index) / float(_points.size()) # 新片段透明度更高。
		_batch.draw_line(to_local(_points[index - 1]), to_local(_points[index]), Color(_palette[2], weight * weight * 0.22), 1.2 + weight * 1.8, true)
func _draw_ornate_trail() -> void:
	if _points.size() < 2:
		return
	var daughter: bool = _kind in [&"star_dark", &"star_light"] # 子星控制面积，密集分裂仍能看清轨迹。
	var width: float = 5.0 if daughter else (9.5 if _celestial else 12.0) # 尾部最宽半径，单位原生像素。
	var path: PackedVector2Array = _trail_path(1.2 if _celestial else 2.8, _phase) # 真实弹道旁仅作小幅波动。
	var shadow: Color = Color(0.055, 0.025, 0.13, 0.0) if _celestial else Color(0.11, 0.016, 0.025, 0.0) # 最旧采样完全透明。
	var rim: Color = Color(0.22, 0.10, 0.48, 0.62) if _celestial else Color(0.28, 0.025, 0.065, 0.73) # 深轮廓在明亮草地上托住光芯。
	_draw_ribbon(_batch, path, width, shadow, rim)
	var tail: Color = Color(0.28, 0.15, 0.76, 0.0) if _celestial else Color(0.58, 0.04, 0.08, 0.0) # 尾端冷色或暗火。
	var head: Color = Color(0.45, 0.65, 0.96, 0.62) if _celestial else Color(1.0, 0.28, 0.055, 0.78) # 主体附近的饱和色层。
	if daughter:
		tail = Color(_palette[1], 0.0)
		head = Color(_palette[2].lerp(Color(0.45, 0.65, 0.96), 0.28), 0.62) # 同轮子星保留各自的棱彩色相。
	_draw_ribbon(_batch, path, width * 0.56, tail, head)
	var core: Color = Color(1.0, 0.84, 0.47, 0.82) if _celestial else Color(1.0, 0.79, 0.30, 0.88) # 窄暖芯使亮度集中，不铺开白雾。
	if _kind == &"kaguya":
		core = Color(0.67, 0.91, 1.0, 0.84) # 辉夜用冰蓝银芯与晨星的日金色分开。
	_draw_ribbon(_batch, path, width * 0.16, Color(core, 0.0), core)
	if _kind in [&"morning", &"kaguya"] and _retire_age < 0.0:
		_draw_orbit(_batch, Color(0.23, 0.12, 0.43, 0.78), 2.5) # 星核背后的斜轨先描暗边，再由光层描细边。
func _trail_path(amplitude: float, phase: float) -> PackedVector2Array:
	var result := PackedVector2Array() # 上限二十一点，运行时间不会增加顶点数。
	var stride: int = 2 if RepeaterVisualBudget.quality() == RepeaterVisualBudget.CHEAP else 1 # 低预算跳过中间采样，端点仍准确。
	for index: int in range(0, _points.size(), stride): # 装饰偏移由真实轨迹局部法线决定。
		var unit: float = float(index) / maxf(1.0, float(_points.size() - 1)) # 从旧尾到新头的归一化距离。
		var next: int = mini(index + 1, _points.size() - 1) # 末段使用前一采样避免零向量。
		var previous: int = maxi(0, index - 1) # 局部切线覆盖一前一后的实际轨迹。
		var normal: Vector2 = (_points[next] - _points[previous]).normalized().orthogonal() # 不假设水平发射。
		var wave: float = sin(unit * TAU * 1.45 - _age * 14.0 + phase) * amplitude * sin(unit * PI) # 首尾收敛到真实弹道。
		var point: Vector2 = to_local(_points[index]) + normal * wave # 当前候选曲线顶点。
		if result.is_empty() or result[result.size() - 1].distance_squared_to(point) > 0.0025:
			result.append(point) # 静止或低速时去掉重合顶点，避免零面积网格。
	if result.is_empty() or result[result.size() - 1].length_squared() > 0.0025:
		result.append(Vector2.ZERO) # 最近一次采样之后的当前头部位置。
	return result
func _draw_ribbon(canvas: Batch, path: PackedVector2Array, width: float, tail: Color, head: Color) -> void:
	canvas.ribbon(path,width,tail,head)
func _draw_ornate_glow() -> void:
	var daughter: bool = _kind in [&"star_dark", &"star_light"] # 子星的装饰减半，保持分裂识别度。
	var quality: int = RepeaterVisualBudget.quality() # 预算只削减装饰数量。
	var onset: float = RepeaterVisualPalette.smooth(_age / 0.08) # 出膛时平滑点亮。
	var shine: Color = Color(1.0, 0.86, 0.55, onset * 0.64) if _celestial else Color(1.0, 0.46, 0.15, onset * 0.64) # 暖主光。
	if _kind == &"kaguya":
		shine = Color(0.51, 0.85, 1.0, onset * 0.69) # 银蓝主光延续辉夜的冰晶星核。
	if _retire_age < 0.0:
		var halo_size: Vector2 = Vector2(30.0, 26.0) if daughter else Vector2(48.0, 34.0) # 仅核心附近有软光。
		_batch.draw_texture_rect(RepeaterVisualPalette.halo_texture(), Rect2(-halo_size * 0.5, halo_size), false, Color(shine, onset * 0.24))
		if _celestial:
			var nucleus: Color = Color(0.72, 0.94, 1.0) if _kind == &"kaguya" else Color(1.0, 0.91, 0.67) # 两种母弹的核心色温明确不同。
			_draw_spark(_batch, Vector2.ZERO, 9.0 if daughter else 16.0, _age * 0.12, Color(nucleus, onset * (0.58 if daughter else 0.76)))
			if _kind == &"kaguya":
				_draw_spark(_batch, Vector2.ZERO, 10.0, PI * 0.25 - _age * 0.18, Color(0.45, 0.58, 1.0, onset * 0.42)) # 辉夜双层反转星冠。
			if not daughter:
				_draw_orbit(_batch, Color(0.60, 0.76, 1.0, onset * 0.46), 0.85)
		else:
			_batch.draw_line(Vector2(-9.0, 0.0), Vector2(5.0, 0.0), Color(1.0, 0.81, 0.38, onset * 0.74), 2.0, true)
	if _points.size() < 3:
		return
	var strands: int = 1 if daughter or quality == RepeaterVisualBudget.CHEAP else 2 # 两条细光形成绞合的彗尾或火舌。
	for strand: int in range(strands): # 每股各一条有界色带，不分配粒子节点。
		var path: PackedVector2Array = _trail_path(4.0 if _celestial else 6.0, _phase + float(strand) * PI) # 绞合幅度限制在原生弹体宽度内。
		var hue: Color = Color(0.42, 0.64, 1.0, 0.40) if _celestial and strand == 0 else shine # 晨星冷暖两股，地狱保持火焰色。
		_draw_ribbon(_batch, path, 0.75 if daughter else 1.1, Color(hue, 0.0), hue)
	var sparks: int = 2 if daughter or quality != RepeaterVisualBudget.FULL else 4 # 每枚最多四个侧逸闪点。
	for index: int in range(sparks): # 固定索引保证降级时闪点不会重新随机跳位。
		var unit: float = 0.18 + float(index) * 0.19 # 闪点沿已有尾迹分散，不在头部挤成一团。
		var sample: int = clampi(int(unit * float(_points.size() - 1)), 0, _points.size() - 2) # 留下一点用于法线。
		var normal: Vector2 = (_points[sample + 1] - _points[sample]).normalized().orthogonal() # 星屑在弧线两侧摆动。
		var phase: float = _phase + float(index) * 2.73 # 每粒独立闪烁相位。
		var pulse: float = pow(0.5 + 0.5 * sin(_age * 9.0 + phase), 3.0) # 闪亮尖峰之间保留暗部。
		var point: Vector2 = to_local(_points[sample]) + normal * sin(_age * 4.0 + phase) * (6.0 + unit * 7.0) # 不脱离实际飞行轨迹太远。
		if _celestial:
			_draw_spark(_batch, point, 1.5 + pulse * (2.0 if daughter else 3.2), phase, Color(0.73, 0.83, 1.0, unit * pulse * 0.78))
		else:
			_batch.draw_line(point, point - normal * (2.0 + pulse * 3.0), Color(1.0, 0.49 + pulse * 0.25, 0.12, unit * pulse * 0.85), 1.15, true)
func _draw_spark(canvas: Batch, point: Vector2, radius: float, angle: float, tint: Color) -> void:
	var vertices := PackedVector2Array() # 四个长尖与四个短内角组成八顶点星芒。
	for index: int in range(8): # 按圆周顺序闭合，始终为简单凹多边形。
		var length: float = radius if index % 2 == 0 else radius * 0.14 # 内角细窄，光核不会变成方块。
		vertices.append(point + Vector2.from_angle(angle + float(index) * TAU / 8.0) * length)
	canvas.draw_colored_polygon(vertices, tint)
func _draw_orbit(canvas: Batch, tint: Color, width: float) -> void:
	var path := PackedVector2Array() # 只绘制一段偏心轨道，避免完整圆环套住弹体。
	for index: int in range(17): # 十六线段足以表现原生尺寸的平滑轨道。
		var angle: float = float(index) / 16.0 * TAU * 0.72 + _age * 2.7 + _phase # 缺口绕核旋转。
		path.append(Vector2(cos(angle) * 19.0, sin(angle) * 6.5).rotated(-0.55))
	canvas.draw_polyline(path, tint, width, true)
