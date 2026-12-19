## 已批准V3的连续能量壁绑定真实后三列前沿；命中、四桥接触与碰撞共用世界几何。
extends RefCounted

## 仅预览使用的确定性演示事件，正式战斗只接受真实拦截。
const HIT_TIMES: Array[float] = [2.55, 3.28, 4.42, 5.16, 6.32, 7.07, 8.22, 9.01, 10.17, 11.0, 12.11, 12.95, 14.12, 14.9, 15.67, 16.18]
## 四角按左上、右上、右下、左下排列，同一面交给shader和破碎。
var corners := PackedVector2Array()
## 实际壁面世界宽高。
var face_size: Vector2 = Vector2(112.85, 780.0)
## 真实四桥脚点Y。
var rows := PackedFloat32Array()
## 仅特效尺寸比例，固定使用290高度口径。
var _unit: float = 1.0
## 与正式表现共享的世界数据，不保存角色或弹体引用。
var _context: Dictionary = {}
## 预览命中表，坐标为面内UV。
var _hits: Array[Vector4] = []
## 当前四个有效命中槽，正式模式来自boundary_hits。
var _visible_hits: Array[Vector4] = []
## 外气鞘固定117个连续顶点，每帧原地更新。
var _haze_points := PackedVector2Array()
## 固定网格的颜色和透明度。
var _haze_colors := PackedColorArray()
## 不随帧变化的气鞘拓扑。
var _haze_indices := PackedInt32Array()

## 只预建一次13乘9的连续网格，避免每个格子逐帧分配小索引数组。
func _init() -> void:
	_haze_points.resize(117)
	_haze_colors.resize(117)
	for row: int in range(12): # 相邻纵截面。
		for column: int in range(8): # 相邻横截面。
			var first: int = row * 9 + column # 当前格左上角。
			_haze_indices.append_array(PackedInt32Array([first, first + 9, first + 1, first + 1, first + 9, first + 10]))

## [param ctx] 提供实际后三列边界和四桥；[param unit] 是独立特效比例。
func configure(ctx: Dictionary, unit: float) -> void:
	stop()
	_context = ctx
	_unit = unit
	rows = ctx.get("rows", PackedFloat32Array([220.0, 310.0, 400.0, 490.0]))
	var bounds: Rect2 = ctx.get("bounds", Rect2(-200.0, 0.0, 1500.0, 750.0)) # 可视世界范围。
	var anchor: Vector2 = Vector2(float(ctx.get("barrier_x", 750.0)), rows[0] if not rows.is_empty() else bounds.get_center().y) # 前沿先锚在第一条真实桥，不漂进前场。
	var front: PackedVector2Array = ctx.get("barrier_front_points", PackedVector2Array()) # 可选真实各行后三列边界。
	var slope: float = 0.05 # 参考V3的向后透视倾斜。
	if front.size() > 1 and absf(front[-1].x - front[0].x) > unit:
		slope = clampf((front[-1].x - front[0].x) / maxf(1.0, front[-1].y - front[0].y), -0.12, 0.12)
	for front_point: Vector2 in front: # 任何桥面上的可见前沿均不越过其真实保护边界到前场。
		anchor.x = maxf(anchor.x, front_point.x - (front_point.y - anchor.y) * slope)
	var top: float = bounds.position.y - 65.0 * unit # 原画面上方的完整墙体余量。
	var bottom: float = bounds.end.y + 75.0 * unit # 保留原破碎范围和每片尺寸。
	var left_top: Vector2 = Vector2(anchor.x + (top - anchor.y) * slope, top) # 真前沿上端。
	var left_bottom: Vector2 = Vector2(anchor.x + (bottom - anchor.y) * slope, bottom) # 真前沿下端。
	corners = PackedVector2Array([left_top, left_top + Vector2(103.6, -9.0) * unit, left_bottom + Vector2(122.1, -8.0) * unit, left_bottom])
	face_size = Vector2(112.85 * unit, bottom - top)
	ctx["barrier_outline"] = outline(bounds) # 实际子弹截获与可见四角共用此闭合世界多边形。
	if bool(ctx.get("combat_enabled", false)): return
	for index: int in range(HIT_TIMES.size()): # 仅预览保留各行交错命中。
		var lane: int = (index * 3 + floori(float(index) / 4.0)) % maxi(1, rows.size()) # 确定性桥面序号。
		var height: float = rows[lane] - (25.0 + float(index % 3) * 6.0) * unit if not rows.is_empty() else (top + bottom) * 0.5 # 演示弹道高于钢板。
		_hits.append(Vector4(0.21 + float(index % 3) * 0.17, clampf((height - top) / (bottom - top), 0.0, 1.0), HIT_TIMES[index], 0.76 + float(index % 4) * 0.13))

## [param bounds] 之外各延伸512世界单位；可见段与四角同线，不额外造隐形直墙。
func outline(bounds: Rect2) -> PackedVector2Array:
	var upper: float = (bounds.position.y - 512.0 - corners[0].y) / maxf(1.0, corners[3].y - corners[0].y) # 向屏外延长上边。
	var lower: float = (bounds.end.y + 512.0 - corners[0].y) / maxf(1.0, corners[3].y - corners[0].y) # 向屏外延长下边。
	var a: Vector2 = corners[0].lerp(corners[3], upper) # 延伸前沿上端。
	var b: Vector2 = corners[1].lerp(corners[2], upper) # 延伸后沿上端。
	var c: Vector2 = corners[1].lerp(corners[2], lower) # 延伸后沿下端。
	var d: Vector2 = corners[0].lerp(corners[3], lower) # 延伸前沿下端。
	return PackedVector2Array([a, b, c, d, a])

## 返回真实壁面中 [param u]、[param v] 对应的世界位置。
func point(u: float, v: float) -> Vector2:
	return corners[0].lerp(corners[1], u).lerp(corners[3].lerp(corners[2], u), v) if corners.size() == 4 else Vector2.ZERO

## [param y] 为钢板世界高度，返回面内接触中心。
func at_y(y: float) -> Vector2:
	return point(0.43, clampf((y - corners[0].y) / maxf(1.0, corners[3].y - corners[0].y), 0.0, 1.0)) if corners.size() == 4 else Vector2.ZERO

## 将真实碰撞 [param world] 逆映射到同一倾斜面，迭代纠正顶边的轻微透视Y偏移。
func _uv(world: Vector2) -> Vector2:
	var v: float = (world.y - corners[0].y) / maxf(1.0, corners[3].y - corners[0].y) # 首次纵向估计。
	var u: float = 0.0 # 面内横向位置。
	for _pass: int in range(2): # 两次纠正同一透视面，不修改碰撞来源。
		var left: Vector2 = corners[0].lerp(corners[3], v) # 当前高度左界。
		var across: Vector2 = corners[1].lerp(corners[2], v) - left # 当前横向基向量。
		u = (world.x - left.x) / maxf(1.0, across.x)
		v = (world.y - corners[0].y - u * across.y) / maxf(1.0, corners[3].y - corners[0].y)
	return Vector2(u, v)

## [param t] 是真实动作秒数；正式模式返回真实boundary_hits，始终恰好四槽。
func impacts(t: float) -> Array[Vector4]:
	_visible_hits.clear()
	if bool(_context.get("combat_enabled", false)):
		for hit: Vector4 in _context.get("boundary_hits", []): # 世界XY、真实命中秒数、强度。
			if t >= hit.z and t - hit.z < 1.15:
				var uv: Vector2 = _uv(Vector2(hit.x, hit.y)) # 同shader平面的真实落点。
				_visible_hits.append(Vector4(uv.x, uv.y, hit.z, hit.w))
			if _visible_hits.size() == 4: break
	else:
		for index: int in range(_hits.size() - 1, -1, -1): # 仅预览按新到旧选取演示事件。
			var hit: Vector4 = _hits[index] # 当前演示命中。
			if t >= hit.z and t - hit.z < 1.15: _visible_hits.append(hit)
			if _visible_hits.size() == 4: break
	while _visible_hits.size() < 4: _visible_hits.append(Vector4(-10.0, -10.0, -100.0, 0.0))
	return _visible_hits

## [param t] 为动作秒数；只在身体还未提供strain时作为相同节拍回退。
static func pressure_at(t: float) -> float:
	if t < 0.8 or t >= 17.46: return 0.0
	var force: float = 0.75 + 0.13 * sin(t * 2.3) + 0.08 * sin(t * 5.1) # 正式身体保持时的呼吸节拍。
	return force * smoothstep(0.8, 1.5, t) * (1.0 - smoothstep(16.5, 17.46, t))

## [param batch] 接收连续外雾与真接触；[param t]、[param force] 与身体同帧。
func draw(batch: Object, t: float, force: float) -> void:
	if t < 0.65 or t >= 17.46 or corners.size() != 4: return
	var gain: float = smoothstep(0.65, 1.5, t) * (0.63 + force * 0.36) # 稳态宽散射。
	if t >= 16.5: gain = 1.5 * exp(-(t - 16.5) * 5.0)
	_haze(batch, t, gain, force)
	if t < 1.5 and not rows.is_empty():
		var base: Vector2 = at_y(rows[-1] + 45.0 * _unit) # 起手从最下桥外的真实壁脚点破空建立。
		var flash: float = exp(-pow((t - 1.06) / 0.15, 2.0)) # 只在起手短暂爆闪，不拉长正式持盾。
		batch.glow(base, Vector2(180.0, 25.0) * _unit, Color(0.15, 0.62, 1.0), flash * 1.35)
		batch.glow(base, Vector2(117.0, 7.0) * _unit, Color(0.88, 0.98, 1.0), flash * 1.20)
	for lane: int in range(rows.size()): # 每个实际桥面独立承压，保持真实纵深。
		var contact: Vector2 = at_y(rows[lane]) # 钢板与同一壁面的交点。
		var depth: float = 0.80 + float(lane) * 0.085 # 前排略宽。
		batch.glow(contact + Vector2(2.0, 2.0) * _unit, Vector2(152.0, 25.0) * _unit * depth, Color(0.12, 0.48, 1.0), gain * 0.54)
		batch.glow(contact - Vector2(0.0, 12.0) * _unit, Vector2(96.0, 48.0) * _unit * depth, Color(0.16, 0.59, 1.0), gain * 0.29)
		batch.glow(contact, Vector2(79.0, 3.4) * _unit * depth, Color(0.83, 0.96, 1.0), gain * 0.86)
	if t >= 16.5: return
	var events: Array[Vector4] = _visible_hits if bool(_context.get("combat_enabled", false)) else _hits # 正式模式绝不凭空造入射弹。
	for hit: Vector4 in events: # 只绘实际命中的短光晕，预览可见极短入射段。
		var age: float = t - hit.z # 命中相对秒数。
		if age < -0.2 or age > 0.68: continue
		var center: Vector2 = point(hit.x, hit.y) # 同一面内的真实命中点。
		if age < 0.0:
			var head: Vector2 = center + Vector2(age * 530.0 * _unit, 0.0) # 仅演示事件有负年龄入射段。
			batch.glow(head, Vector2(4.0, 3.0) * _unit, Color(0.39, 0.85, 1.0), 0.62)
			batch.ribbon(head - Vector2(15.0, 0.0) * _unit, head, 0.3 * _unit, 1.0 * _unit, Color(0.71, 0.94, 1.0, 0.55))
		else:
			batch.glow(center, Vector2(45.0, 34.0) * _unit, Color(0.61, 0.88, 1.0), exp(-age * 10.0) * hit.w)

## [param batch] 接收宽气鞘；[param t]、[param force] 控制翻卷，[param gain] 控制强度；固定网格原地更新。
func _haze(batch: Object, t: float, gain: float, force: float) -> void:
	for row: int in range(13): # 连续纵截面。
		var v: float = float(row) / 12.0 # 面内纵坐标。
		var center: Vector2 = point(0.5, v) # 同一透视中心。
		var across: Vector2 = point(1.0, v) - point(0.0, v) # 该高度的壁面宽度。
		var swell: float = 1.04 + 0.09 * sin(v * 13.0 - t * 2.3) * force # 受压时雾体横截面呼吸。
		for column: int in range(9): # 完全透明外缘避免大矩形或硬轮廓。
			var side: float = (float(column) - 4.0) / 4.0 # 横向负一至一。
			var density: float = pow(maxf(0.0, 1.0 - side * side), 2.2) # 柔软气鞘密度。
			var index: int = row * 9 + column # 当前复用顶点。
			_haze_points[index] = center + across * side * swell
			_haze_colors[index] = Color(0.13, 0.52, 1.0, gain * density * 0.26) # 原V3壁外宽冷雾，和主卷流体连续连接。
	batch.triangles(_haze_points, _haze_indices, _haze_colors)

## 清除动作数据，固定纯CPU网格留在本对象内供同一动作重用。
func stop() -> void:
	corners.clear()
	rows = PackedFloat32Array()
	_hits.clear()
	_visible_hits.clear()
	_context = {}
