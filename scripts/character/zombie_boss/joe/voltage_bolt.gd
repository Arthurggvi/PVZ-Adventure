## 银白回击的连续羽化电芯、分层电晕与细密分枝；所有几何仍进原单次加法批。
extends RefCounted
## 无纹理三角形批，不修改约翰原技能或公共公式。
const Geometry = preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
## 银蓝体积鞘，保留白芯外围的冷色层次。
const SHEATH: Color = Color(0.28, 0.62, 1.0)
## 独立回击瞬间的银白内核。
const CORE: Color = Color(0.91, 0.98, 1.0)
## 从透明外缘到白芯的七条连续横向采样；不使用四根硬边等宽套管。
const OFFSETS: Array[float] = [-26.0, -9.0, -1.3, 0.0, 1.3, 9.0, 26.0]
## 同一横截面的alpha，线性插值直接羽化到零。
const OPACITY: Array[float] = [0.0, 0.115, 0.92, 1.0, 0.92, 0.115, 0.0]
## 大体积光提高到32个周向采样，避免现版16边白斑轮廓。
const HALO_STEPS: int = 32
## 六个非均匀径向采样，提高白芯附近柔变精度，不减原轮廓密度。
const HALO_RADII: Array[float] = [0.0, 0.14, 0.30, 0.50, 0.74, 1.0]
## 各有限电弧身份的最近48Hz形状，不保留历史帧或图像。
var _patterns: Dictionary[int, Dictionary] = {}
## 按当前细分数缓存的条带索引，不每段分配小Packed数组。
var _orders: Dictionary[int, PackedInt32Array] = {}
## 大光晕的固定单位顶点与alpha。
var _halo_points: PackedVector2Array = PackedVector2Array()
## 与单位顶点同序的解析高斯权重。
var _halo_weights: PackedFloat32Array = PackedFloat32Array()
## 固定高精度光晕拓扑，随本次特效对象释放。
var _halo_order: PackedInt32Array = PackedInt32Array()
## 原28段桥面压力环的固定透视方向。
var _ground_ring: PackedVector2Array = PackedVector2Array()
## 五节点各11颗原金属火花的横速、纵速和尾迹方向。
var _ground_sparks: Array[PackedVector3Array] = []

## 准备固定体积光拓扑；不读文件、不建纹理、不操作GPU。
func _init() -> void:
	for segment: int in 29: # 原28段闭合压力环，不在每帧求三角函数。
		var angle: float = TAU * float(segment) / 28.0 # 同一桥面透视方位。
		_ground_ring.append(Vector2(cos(angle), sin(angle) * 0.18))
	for node: int in 5: # 原五个命中节点的独立火花种子。
		var sparks: PackedVector3Array = PackedVector3Array() # 本节点原11颗抛物线参数。
		for spark: int in 11: # 原每节点11颗火花的编号。
			var phase: float = spark * 2.399 + node * 0.87 # 原确定性发射方向。
			sparks.append(Vector3(cos(phase) * (80.0 + spark * 7.0), sin(phase) * 21.0 - (85.0 + spark * 5.0), cos(phase) * 7.0))
		_ground_sparks.append(sparks)
	for ring: int in HALO_RADII.size(): # 只在特效准备阶段计算一次方向和衰减。
		var radial: float = HALO_RADII[ring] # 当前固定环半径。
		var weight: float = exp(-radial * radial * 5.0) if ring < HALO_RADII.size() - 1 else 0.0 # 外缘严格透明。
		for step: int in HALO_STEPS: # 32段保留原光斑的光滑体积。
			var angle: float = TAU * float(step) / float(HALO_STEPS) # 固定周向弧度。
			_halo_points.append(Vector2(cos(angle), sin(angle)) * radial); _halo_weights.append(weight)
			if ring == 0: continue
			var a: int = (ring - 1) * HALO_STEPS + step # 内环当前顶点。
			var b: int = (ring - 1) * HALO_STEPS + (step + 1) % HALO_STEPS # 内环连续下个顶点。
			_halo_order.append_array(PackedInt32Array([a, a + HALO_STEPS, b, b, a + HALO_STEPS, b + HALO_STEPS]))

## [param geometry]为现有批次，[param origin]/[param target]为真实世界端点。
## [param power]为当前电流，[param seed]/[param clock]固定形状；[param width]沿用原1.7倍主宽。
## [param breakup]在0到1间断裂；[param forks]仅防止短分枝递归，不削减主弧分枝。
func stroke(geometry: Geometry, origin: Vector2, target: Vector2, power: float, seed: float, clock: float, width: float, breakup: float = 0.0, forks: bool = true) -> void:
	var delta: Vector2 = target - origin # 同一时钟的真实世界位移。
	var distance: float = delta.length() # 零长度不提交三角形。
	if power < 0.003 or distance < 2.0: return
	var steps: int = clampi(ceili(distance / 12.0), 8, 72) # 原上限36提高到72，细碎电弧不再是规则大锯齿。
	var pattern: PackedVector3Array = _pattern(steps, seed, clock) # 本48Hz形状的弯折、宽度和断裂阈值。
	var points: PackedVector2Array = PackedVector2Array() # 本次端点变动后的实际路径，只有数值坐标。
	var normal: Vector2 = Vector2(-delta.y, delta.x) / distance # 原横向扰动方向。
	var displacement: float = minf(28.0 * width, distance * 0.11) # 本弧固定横向振幅。
	points.resize(steps + 1)
	for index: int in range(steps + 1): # 两端始终准确接入手掌或植物。
		points[index] = origin + delta * (float(index) / float(steps)) + normal * pattern[index].x * displacement
	var first: int = geometry.vertices.size() # 新条带在整批中的起点。
	var count: int = (steps + 1) * OFFSETS.size() # 连续共享顶点，不重复建立每段四边形。
	geometry.vertices.resize(first + count); geometry.colors.resize(first + count)
	for index: int in range(steps + 1): # 截面沿主行进轴单调排列，宽雾不在短折角处交叉翻面。
		var side: Vector2 = normal # 原路径只沿此法线抖动；所有横截面严格平行，不生成折返灰三角。
		var cut: bool = breakup > 0.0 and ((index > 0 and pattern[index].z < breakup) or (index < steps and pattern[index + 1].z < breakup)) # 真实缺段的两侧才收窄羽化，完整主峰不变。
		var taper: float = 1.0 if forks else lerpf(1.0, 0.045, float(index) / float(steps)) # 分枝末端自然尖灭。
		var span: float = width * pattern[index].y * taper # 不等宽电流，仍保持原主峰宽度级别。
		for cross: int in OFFSETS.size(): # 七条颜色带的边缘透明度连续插值。
			var vertex: int = first + index * OFFSETS.size() + cross # 当前顶点的批内编号。
			var tint: Color = CORE if cross >= 2 and cross <= 4 else SHEATH # 芯与鞘在三角形内自然渐变。
			geometry.vertices[vertex] = points[index] + side * OFFSETS[cross] * span
			var edge_fade: float = (1.0 if cross == 3 else (0.18 if cross >= 2 and cross <= 4 else 0.0)) if cut else 1.0 # 断面保留细白芯，宽鞘自然退到零，不丢单段闪电或降低路径密度。
			geometry.colors[vertex] = Color(tint, power * OPACITY[cross] * edge_fade)
	var order: PackedInt32Array = _order(steps) # 固定拓扑只建立一次。
	var offset: int = geometry.indices.size() # 本条弧的追加位置。
	var cursor: int = offset # 断裂后真实保留的索引终点。
	var stride: int = (OFFSETS.size() - 1) * 6 # 每段六个横向格的三角形索引跨度。
	geometry.indices.resize(offset + order.size())
	for segment: int in steps: # 断裂只撤指定段，保留150至210毫秒的离散消散。
		if pattern[segment + 1].z < breakup: continue
		for index: int in stride: # 直接写入大批，不创建逐段数组。
			geometry.indices[cursor] = first + order[segment * stride + index]; cursor += 1
	geometry.indices.resize(cursor)
	if not forks or distance < 115.0 or power < 0.12: return
	var forward: Vector2 = delta.normalized() # 四支分枝共用原主轴。
	for fork: int in 4: # 四支细密侧放电，均有自然尖端，不形成常亮电网。
		var index: int = clampi(roundi(float(steps) * (0.18 + float(fork) * 0.205)), 1, steps - 1) # 四个非等分支点。
		var spread: float = -1.0 if fork % 2 == 0 else 1.0 # 两侧交替爆出。
		var branch: Vector2 = points[index] + forward * (18.0 + 31.0 * pattern[index].y) * width + normal * spread * (24.0 + 44.0 * pattern[index].z) * width # 有限侧向枝长。
		stroke(geometry, points[index], branch, power * 0.48, seed + 47.0 + fork * 13.0, clock, width * 0.36, breakup, false)

## [param steps]/[param seed]/[param clock]定义本48Hz形状；高帧率只复用同一数值缓存。
func _pattern(steps: int, seed: float, clock: float) -> PackedVector3Array:
	var key: int = roundi(seed * 1000.0) # 有限弧身份，不按每帧追加历史。
	var frame: int = floori(clock * 48.0) # 保留原电弧更新频率，不降帧。
	var record: Dictionary = _patterns.get(key, {}) # 同身份最近一次形状。
	if int(record.get("frame", -1)) == frame and int(record.get("steps", -1)) == steps: return record.points
	var points: PackedVector3Array = PackedVector3Array() # 横偏、宽度和断裂阈值。
	points.resize(steps + 1)
	var coarse_samples:=PackedFloat64Array() # 6个路径段的7个原哈希端点，保留64位精度。
	coarse_samples.resize(7)
	for cell:int in 7: # 保留原seed、frame和运算顺序。
		coarse_samples[cell]=_hash(float(cell) + seed * 23.0 + frame * 0.31)
	for index: int in range(steps + 1): # 大尺度路径与细碎分形叠加，不用等幅锯齿。
		var u: float = float(index) / float(steps) # 路径归一位置。
		var cell: float = floorf(u * 5.0) # 少量不规则主弯折。
		var coarse: float = lerpf(coarse_samples[int(cell)], coarse_samples[int(cell)+1], smoothstep(0.0, 1.0, fposmod(u * 5.0, 1.0))) * 2.0 - 1.0 # 连续主路径。
		var fine: float = _hash(index * 13.7 + seed * 37.0 + frame * 0.73) * 2.0 - 1.0 # 原高频电流抖动。
		points[index] = Vector3((coarse * 0.72 + fine * 0.28) * sin(PI * u), 0.76 + _hash(index * 3.1 + seed + frame * 0.11) * 0.48, _hash(index * 5.7 + seed * 29.0))
	_patterns[key] = {"frame": frame, "steps": steps, "points": points}
	return points

## 为[param steps]缓存连续条带索引；不改变顶点精度、分枝数量或光强。
func _order(steps: int) -> PackedInt32Array:
	if _orders.has(steps): return _orders[steps]
	var order: PackedInt32Array = PackedInt32Array() # 相对索引，使用时只加批内偏移。
	for segment: int in steps: # 固定路径段。
		for cross: int in range(OFFSETS.size() - 1): # 同段的连续横向格。
			var a: int = segment * OFFSETS.size() + cross # 当前横向格起点。
			var b: int = a + OFFSETS.size() # 下一段同位置。
			order.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	_orders[steps] = order
	return order

## [param geometry]/[param point]为真实命中批和坐标，[param flash]保留36毫秒白芯主峰。
## [param age]为回击后秒数，[param unit]取290世界倍率；210毫秒结束体积冲击。
func impact(geometry: Geometry, point: Vector2, flash: float, age: float, unit: float) -> void:
	var haze: float = (1.0 - smoothstep(0.045, 0.21, age)) * exp(-maxf(0.0, age - 0.036) * 9.0) # 宽雾比白热芯略慢撤去。
	halo(geometry, point, Vector2(330.0, 258.0) * unit, SHEATH, haze * 0.78)
	halo(geometry, point, Vector2(212.0, 180.0) * unit, Color(0.55, 0.80, 1.0), haze * 0.72)
	halo(geometry, point, Vector2(142.0, 124.0) * unit, CORE, flash * 1.55)
	halo(geometry, point, Vector2(340.0, 27.0) * unit, SHEATH, flash * 0.43)
	halo(geometry, point, Vector2(263.0, 11.0) * unit, CORE, flash * 0.88)

## 将[param point]处半径[param radius]、颜色[param tint]、增益[param gain]的柔光写入[param geometry]。
## 全部方向、权重和索引在初始化时固定，持续帧只进行缩放平移，不构造纹理。
func halo(geometry: Geometry, point: Vector2, radius: Vector2, tint: Color, gain: float) -> void:
	if gain < 0.004: return
	var first: int = geometry.vertices.size() # 本柔光追加起点。
	var offset: int = geometry.indices.size() # 本柔光索引起点。
	geometry.vertices.resize(first + _halo_points.size()); geometry.colors.resize(first + _halo_points.size())
	for index: int in _halo_points.size(): # 32×6连续柔光采样。
		geometry.vertices[first + index] = point + _halo_points[index] * radius
		geometry.colors[first + index] = Color(tint, _halo_weights[index] * gain)
	geometry.indices.resize(offset + _halo_order.size())
	for index: int in _halo_order.size(): geometry.indices[offset + index] = first + _halo_order[index] # 复用原拓扑。

## 将[param point]处真实桥面的原压力波与火花追加到[param geometry]。
## [param age]保留0.72秒寿命，[param index]选原节点种子，[param unit]为世界倍率。
func ground(geometry: Geometry, point: Vector2, age: float, index: int, unit: float) -> void:
	var radius: float = (18.0 + age * 200.0) * unit # 原传播速率不变。
	var fade: float = pow(1.0 - age / 0.72, 2.0) # 原持续时间不变。
	halo(geometry, point, Vector2(radius, radius * 0.21), SHEATH, fade * 0.28)
	for segment: int in 28: # 保留原环段数量，额外宽软鞘只增强空气压力。
		var a: Vector2 = point + _ground_ring[segment] * radius # 原环起点。
		var b: Vector2 = point + _ground_ring[segment + 1] * radius # 原环终点。
		geometry.ribbon(a, b, 4.0 * unit, 3.2 * unit, Color(SHEATH, fade * 0.12))
		geometry.ribbon(a, b, 1.2 * unit, 1.2 * unit, Color(CORE, fade * 0.42))
	for spark: Vector3 in _ground_sparks[index]: # 原11颗金属碎屑，不新增物理实体。
		var offset: Vector2 = Vector2(spark.x * age, spark.y * age + 210.0 * age * age) * unit # 原重力轨迹。
		geometry.ribbon(point + offset, point + offset + Vector2(spark.z, -3.0) * unit, 0.5 * unit, 1.0 * unit, Color(0.96, 0.75, 0.35, fade * 0.8))

## 停止即丢弃当招有限数值缓存，固定光晕随对象释放。
func clear() -> void:
	_patterns.clear(); _orders.clear()

## [param value]给出确定性零至一值，不触碰游戏全局随机状态。
static func _hash(value: float) -> float:
	return fposmod(sin(value * 12.9898 + 78.233) * 43758.5453, 1.0)
