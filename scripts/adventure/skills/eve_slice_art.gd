## 星图绘制的即时刃迹与无字提示。只有实际指针移动留下取样，只有真实承伤出现结晶。
extends RefCounted

## 刃迹与碎冰分别使用短暂的战斗秒。
const TRAIL_LIFE: float = 0.235
const IMPACT_LIFE: float = 0.40
## 快速连续划动时仅保留最近三笔与十二个真实闪点。
const TRACE_LIMIT: int = 3
const SAMPLE_LIMIT: int = 12
const CONTACT_LIMIT: int = 12
## 暗色冷玻璃包住白刃，确保亮草地和雪地上仍清楚。
const NIGHT := Color("141d3c")
## 远端冷蓝冰与下缘虹色偏振。
const GLACIER := Color("478dff")
const VIOLET := Color("a17bef")
## 白刃与贴近接触时的极光折射。
const SILVER := Color("f2fbff")
const MINT := Color("79f6e7")
## 只有亮到动作峰值时才露出的浅金。
const FLARE := Color("ffe5ac")

## 每条原生指针迹按到达顺序存入固定数量的点。
class Ribbon:
	## 位于绘制控件本地坐标。
	var points := PackedVector2Array()
	## 每个点生效的战斗秒。
	var born := PackedFloat32Array()

## 原生伤害回执的瞬间位置和刀锋朝向。
class Spark:
	## 控件本地坐标中的真实承伤位置。
	var origin: Vector2
	## 单位向量与实际划动一致。
	var direction: Vector2
	## 承伤发生时的战斗秒。
	var born: float

## 角色当前演出剩下的有限轨迹。
var _ribbons: Array[Ribbon] = []
## 实际承伤位置的短暂玻璃碎光。
var _sparks: Array[Spark] = []
## 随战斗冻结的表现时钟；不参与伤害。
var _age: float = 0.0
## 小尺寸柔光贴图由 Godot 一次变换，复用于刀头与碎晶。
var _bloom: GradientTexture2D

func _init() -> void:
	var profile := Gradient.new() # 中央透亮，半径外不留方形边。
	profile.offsets = PackedFloat32Array([0.0, 0.25, 0.60, 1.0])
	profile.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.57), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0)])
	_bloom = GradientTexture2D.new()
	_bloom.gradient = profile
	_bloom.fill = GradientTexture2D.FILL_RADIAL
	_bloom.fill_from = Vector2(0.5, 0.5)
	_bloom.fill_to = Vector2(1.0, 0.5)
	_bloom.width = 64
	_bloom.height = 64

## 在 [param from]、[param to] 间写入一段即时刀光。[param fresh] 额外保留上一笔的收尾。
func trace(from: Vector2, to: Vector2, fresh: bool) -> void:
	if from.distance_squared_to(to) < 0.09:
		return
	if fresh or _ribbons.is_empty() or _ribbons.back().points[-1].distance_squared_to(from) > 0.25:
		var ribbon := Ribbon.new() # 每笔最多留一组连贯的取样。
		ribbon.points.append(from)
		ribbon.born.append(_age)
		_ribbons.append(ribbon)
		if _ribbons.size() > TRACE_LIMIT:
			_ribbons.pop_front()
	var active: Ribbon = _ribbons.back() # 真实输入到来以前不重复写入轨迹。
	active.points.append(to)
	active.born.append(_age)
	if active.points.size() > SAMPLE_LIMIT:
		active.points.remove_at(0)
		active.born.remove_at(0)

## 只为 [param point] 上实际受伤的对象添加碎晶，沿 [param direction] 张开。
func contact(point: Vector2, direction: Vector2) -> void:
	var spark := Spark.new() # 命中光留在当时接触处，不追着已离场敌人移动。
	spark.origin = point
	spark.direction = direction if direction.length_squared() > 0.001 else Vector2.RIGHT
	spark.born = _age
	_sparks.append(spark)
	if _sparks.size() > CONTACT_LIMIT:
		_sparks.pop_front()

## [param delta] 是战斗秒，结束的样本不会在画面外继续占位。
func advance(delta: float) -> void:
	_age += delta
	for index: int in range(_ribbons.size() - 1, -1, -1): # 倒序清理而不挪动相邻索引。
		var ribbon: Ribbon = _ribbons[index] # 本笔的样本按时序排列。
		while not ribbon.born.is_empty() and _age - ribbon.born[0] >= TRAIL_LIFE:
			ribbon.born.remove_at(0)
			ribbon.points.remove_at(0)
		if ribbon.points.is_empty():
			_ribbons.remove_at(index)
	while not _sparks.is_empty() and _age - _sparks[0].born >= IMPACT_LIFE:
		_sparks.pop_front()

## 仍有可见尾迹时返回 false，以便结束时放完最后一帧光。
func is_empty() -> bool:
	return _ribbons.is_empty() and _sparks.is_empty()

## 暂停、失焦或离场时清空原来的一笔。
func clear() -> void:
	_ribbons.clear()
	_sparks.clear()

## 在 [param canvas] 上绘制即时刃迹与真实承伤反馈。
func draw_strokes(canvas: CanvasItem) -> void:
	for ribbon: Ribbon in _ribbons: # 后续笔迹绘制在前一笔淡影之上。
		_draw_ribbon(canvas, ribbon)
	for spark: Spark in _sparks: # 打击峰值位于刀刃前方，短暂强调真正命中。
		_draw_spark(canvas, spark)

## [param ribbon] 的片状冰刃在路径中部宽展，尾端和刀尖收窄。
func _draw_ribbon(canvas: CanvasItem, ribbon: Ribbon) -> void:
	var end: int = ribbon.points.size() - 1 # 保留上次真正移动时的刀尖。
	for index: int in range(1, end + 1): # 线段共用位置，在拐点接合。
		var from: Vector2 = ribbon.points[index - 1] # 刃脊起点。
		var to: Vector2 = ribbon.points[index] # 刃脊终点。
		var delta: Vector2 = to - from # 用实际扫掠方向对齐所有发光面。
		var normal: Vector2 = delta.normalized().orthogonal() # 冷玻璃的两个折面。
		var alpha: float = 1.0 - smoothstep(0.018, TRAIL_LIFE, _age - ribbon.born[index]) # 前两帧压实白刃，之后只留薄残影。
		var width: float = lerpf(5.3, 15.5, smoothstep(3.0, 94.0, delta.length())) * sqrt(alpha) # 快挥展开更宽的折面。
		_draw_glass(canvas, from, to, normal, width, alpha, index == end)
	if end > 0:
		var tip: Vector2 = ribbon.points[end] # 来自原生指针，而非追向敌人的补间。
		var aim: Vector2 = ribbon.points[end - 1].direction_to(tip) # 刃尖光与当前挥动对齐。
		var freshness: float = 1.0 - smoothstep(0.01, 0.091, _age - ribbon.born[end]) # 端点停下后先收亮光。
		if freshness > 0.0:
			_glow(canvas, tip, Vector2(32.0, 26.0), Color(GLACIER, freshness * 0.69))
			_shard(canvas, tip, aim, 13.0, 2.4, freshness, MINT)

## [param from] 到 [param to] 是刃脊，[param normal] 指出外沿。[param head] 尾端在真实指针处收刀。
func _draw_glass(canvas: CanvasItem, from: Vector2, to: Vector2, normal: Vector2, width: float, alpha: float, head: bool) -> void:
	if width < 0.24:
		return
	var left: Vector2 = from + (to - from) * 0.27 # 顺开刃方向将白光压到前半段。
	var crown: Vector2 = from.lerp(to, 0.66) + normal * width # 上折面饱满但边缘透明。
	var keel: Vector2 = from.lerp(to, 0.51) - normal * width * 0.67 # 下折面呈偏振紫。
	var tip: Vector2 = to + normal * (0.0 if head else width * 0.13) # 头段保持端点精准。
	canvas.draw_line(from, to, Color(NIGHT, alpha * 0.68), 5.3, true)
	canvas.draw_polygon(PackedVector2Array([from, crown, tip]), PackedColorArray([
		Color(GLACIER, alpha * 0.15), Color(MINT, alpha * 0.49), Color(SILVER, alpha * 0.92)]))
	canvas.draw_polygon(PackedVector2Array([from, tip, keel]), PackedColorArray([
		Color(VIOLET, alpha * 0.16), Color(GLACIER, alpha * 0.72), Color(VIOLET, alpha * 0.48)]))
	canvas.draw_line(left, to, Color(MINT, alpha * 0.91), 3.1, true)
	canvas.draw_line(left.lerp(to, 0.28), to, Color(SILVER, alpha * 0.98), 1.25, true)

## [param spark] 把真实接触读成短暂白闪、霜晶飞离及轻薄余辉。
func _draw_spark(canvas: CanvasItem, spark: Spark) -> void:
	var life: float = _age - spark.born # 零秒以刀锋划过的位置起亮。
	var alpha: float = 1.0 - smoothstep(0.055, IMPACT_LIFE, life) # 把最亮阶段留给伤害帧。
	var spread: float = smoothstep(0.0, 0.27, life) # 冰片先散开，再降低亮度。
	var cross: Vector2 = spark.direction.orthogonal() # 区分刀向和受冲击方向。
	_glow(canvas, spark.origin, Vector2(92.0, 70.0) * (0.70 + spread * 0.41), Color(GLACIER, alpha * 0.71))
	_glow(canvas, spark.origin, Vector2(54.0, 38.0), Color(MINT, alpha * (1.0 - spread) * 0.87))
	_shard(canvas, spark.origin, cross, lerpf(22.0, 12.0, spread), 4.7 * alpha, alpha, FLARE)
	_shard(canvas, spark.origin, spark.direction, lerpf(35.0, 17.0, spread), 4.0 * alpha, alpha, MINT)
	for index: int in 7: # 固定七片有反光面的飞晶，不堆叠粒子节点。
		var angle: float = spark.direction.angle() + float(index) * TAU / 7.0 + 0.21 # 与实际刃向一起旋动。
		var axis: Vector2 = Vector2.from_angle(angle) # 单个碎晶的飞行方向。
		var distance: float = lerpf(7.0, 29.0 + float((index * 11) % 17), spread) # 大小不同的冰片自然分层。
		var center: Vector2 = spark.origin + axis * distance + Vector2(0.0, 12.0 * spread * spread) # 余势带少量下坠。
		var color: Color = FLARE if index == 2 else MINT # 少量暖色只强调裂面。
		_shard(canvas, center, axis, float(6 + (index * 5) % 9) * alpha, (1.2 + float(index % 3)) * alpha, alpha, color)

## [param center] 发光锚点，[param axis] 为晶片长轴。[param shade] 给反射面上色。
func _shard(canvas: CanvasItem, center: Vector2, axis: Vector2, length: float, width: float, alpha: float, shade: Color) -> void:
	if width < 0.22 or length < 0.8:
		return
	var near: Vector2 = center - axis * length * 0.48 # 短尾端低亮。
	var far: Vector2 = center + axis * length * 0.84 # 朝动作方向有长尖。
	var rib: Vector2 = axis.orthogonal() * width # 两片折面左右受光不同。
	canvas.draw_polygon(PackedVector2Array([near, center + rib, far, center - rib]), PackedColorArray([
		Color(GLACIER, alpha * 0.44), Color(shade, alpha * 0.90), Color(SILVER, alpha), Color(VIOLET, alpha * 0.66)]))
	canvas.draw_line(near, far, Color(SILVER, alpha * 0.75), 0.9, true)

## [param size] 是辉光直径，使用软贴图以免亮边在低分辨率出现色块。
func _glow(canvas: CanvasItem, center: Vector2, size: Vector2, tint: Color) -> void:
	canvas.draw_texture_rect(_bloom, Rect2(center - size * 0.5, size), false, tint)

## [param center] 紧贴技能槽。待命时演示短滑动，开始后才显示 [param fraction] 与 [param cuts] 的无字刻度。
func draw_cue(canvas: CanvasItem, center: Vector2, timing: bool, fraction: float, cuts: int, capacity: int) -> void:
	if not timing:
		_draw_swipe_glyph(canvas, center)
		return
	var light: Color = MINT.lerp(FLARE, 1.0 - smoothstep(0.0, 0.37, fraction)) # 结尾自然从冷光转暖。
	_glow(canvas, center, Vector2(46.0, 45.0), Color(NIGHT, 0.84))
	canvas.draw_circle(center, 16.8, Color(NIGHT, 0.84), true, -1.0, true)
	canvas.draw_arc(center, 16.8, 0.0, TAU, 40, Color(GLACIER, 0.41), 2.6, true)
	if fraction > 0.006:
		canvas.draw_arc(center, 16.8, -PI * 0.5, -PI * 0.5 + TAU * fraction, 40, Color(light, 0.96), 2.4, true)
	for index: int in capacity: # 每次实切熄去一格，间隔紧凑也仍贴在原有栏边。
		var ray: Vector2 = Vector2.from_angle(TAU * float(index) / float(capacity) - PI * 0.5) # 从十二点方向读剩余名额。
		canvas.draw_line(center + ray * 10.9, center + ray * 13.4, Color(SILVER, 0.82 if index < cuts else 0.23), 0.95, true)
	_shard(canvas, center, Vector2(0.76, -0.65), 7.2, 1.8, 0.92, light)

## [param center] 处是一段斜划的示范，带小触点环与向外收尖的光尾。
func _draw_swipe_glyph(canvas: CanvasItem, center: Vector2) -> void:
	var phase: float = fposmod(_age, 1.42) / 1.42 # 只表示手势，不是技能倒数。
	var fraction: float = smoothstep(0.18, 0.69, phase) # 触点停一拍后迅速滑过。
	var begin: Vector2 = center + Vector2(-24.0, 9.0) # 短提示从左下起势。
	var finish: Vector2 = center + Vector2(25.0, -9.0) # 刃锋指向右上。
	var axis: Vector2 = begin.direction_to(finish) # 在同一直线上显示触点和刀尾。
	var point: Vector2 = begin.lerp(finish, fraction) # 实际绘制的小触点位置。
	_glow(canvas, center, Vector2(74.0, 35.0), Color(NIGHT, 0.86))
	canvas.draw_line(begin, finish, Color(NIGHT, 0.85), 4.5, true)
	canvas.draw_line(begin, finish, Color(GLACIER, 0.59), 1.3, true)
	_shard(canvas, finish, axis, 9.7, 2.7, 0.91, MINT)
	if fraction > 0.02:
		var wake: Vector2 = begin.lerp(finish, maxf(0.0, fraction - 0.48)) # 示范尾巴不占整条路径。
		canvas.draw_line(wake, point, Color(MINT, 0.90), 2.1, true)
	canvas.draw_circle(point, 4.5, Color(NIGHT, 0.98), true, -1.0, true)
	canvas.draw_arc(point, 4.5, 0.0, TAU, 20, Color(SILVER, 0.94), 1.25, true)
