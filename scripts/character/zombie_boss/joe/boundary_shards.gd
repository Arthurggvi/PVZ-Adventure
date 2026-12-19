## 参考V3的整壁碎裂：160块原位三角片分别翻转飞散，白热断边包裹蓝色柔光。
extends RefCounted

## 有限三角片的原位形状与独立运动数据，不创建碎片节点。
var _pieces: Array[Dictionary] = []
## 290高度对应的独立特效比例。
var _unit: float = 1.0
## 每片25个顶点：三角面、三条柔边、短尾光；动作内原地复用。
var _vertices := PackedVector2Array()
## 与固定顶点一一对应的光色。
var _colors := PackedColorArray()
## 每片45个固定索引，配置时生成一次。
var _indices := PackedInt32Array()
## 当前片的三个变换顶点，避免每片每帧新建数组。
var _triangle := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

## [param corners] 与活跃壁面同源，[param unit] 不再跟随本体缩小。
func configure(corners: PackedVector2Array, unit: float) -> void:
	stop()
	_unit = unit
	if corners.size() != 4: return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new() # 局部固定种子不污染游戏随机数。
	rng.seed = 643118
	var grid := PackedVector2Array() # 4乘20小格的共边顶点，破碎起点完整覆盖原壁。
	for row: int in range(21): # 共21行顶点。
		for column: int in range(5): # 共5列顶点。
			var u: float = float(column) / 4.0 # 归一横向位置。
			var v: float = float(row) / 20.0 # 归一纵向位置。
			if column > 0 and column < 4: u += rng.randf_range(-0.08, 0.08)
			if row > 0 and row < 20: v += rng.randf_range(-0.016, 0.016)
			grid.append(corners[0].lerp(corners[1], u).lerp(corners[3].lerp(corners[2], u), v))
	for row: int in range(20): # 每格两片，共160片，保留全部原演出数量。
		for column: int in range(4): # 固定有界细分。
			var first: int = row * 5 + column # 当前格左上角。
			if (row + column) % 2 == 0:
				_add(PackedVector2Array([grid[first], grid[first + 1], grid[first + 5]]), rng)
				_add(PackedVector2Array([grid[first + 1], grid[first + 6], grid[first + 5]]), rng)
			else:
				_add(PackedVector2Array([grid[first], grid[first + 1], grid[first + 6]]), rng)
				_add(PackedVector2Array([grid[first], grid[first + 6], grid[first + 5]]), rng)
	_vertices.resize(_pieces.size() * 25)
	_colors.resize(_vertices.size())
	for index: int in range(_pieces.size()): # 缓存各片填充面、柔边和尾光的固定连接表。
		var offset: int = index * 25 # 本片第一个顶点。
		_indices.append_array(PackedInt32Array([offset, offset + 1, offset + 2]))
		for edge: int in range(3): # 每条边用一个横向透明度渐变带，不叠加硬边矩形。
			var first: int = offset + 3 + edge * 6 # 当前柔边首顶点。
			_indices.append_array(PackedInt32Array([first, first + 3, first + 1, first + 1, first + 3, first + 4, first + 1, first + 4, first + 2, first + 2, first + 4, first + 5]))
		_indices.append_array(PackedInt32Array([offset + 21, offset + 22, offset + 23, offset + 21, offset + 23, offset + 24]))

## 保存 [param triangle] 的真实质心与独立运动参数；[param rng] 只在准备期使用。
func _add(triangle: PackedVector2Array, rng: RandomNumberGenerator) -> void:
	var center: Vector2 = (triangle[0] + triangle[1] + triangle[2]) / 3.0 # 本片旋转中心。
	var local := PackedVector2Array() # 三个相对质心的原位顶点。
	for point: Vector2 in triangle: local.append(point - center) # 原位共边保证完整接管墙面。
	var direction: float = -1.0 if rng.randf() < 0.62 else 1.0 # 前后均有飞散，前侧略强。
	var velocity: Vector2 = Vector2(direction * rng.randf_range(72.0, 270.0), rng.randf_range(-150.0, 45.0)) * _unit # 原始爆裂初速度。
	_pieces.append({"center": center, "local": local, "velocity": velocity, "spin": rng.randf_range(-10.0, 10.0), "tilt": rng.randf_range(-7.0, 7.0), "depth": rng.randf_range(-0.38, 0.55), "glow": rng.randf_range(0.55, 1.0)})

## [param age] 从16.5秒起计，0.96秒全部消散；[param batch] 接收一次完整碎片网格。
func draw(batch: Object, age: float) -> void:
	if age < 0.0 or age >= 0.96: return
	for index: int in range(_pieces.size()): # 每片有独立运动，但没有新节点和逐片临时Packed数组。
		var piece: Dictionary = _pieces[index] # 当前固定碎片记录。
		var center: Vector2 = piece.center # 原始世界质心。
		var velocity: Vector2 = piece.velocity # 独立初速度。
		var local: PackedVector2Array = piece.local # 本片三个原位顶点。
		var angle: float = float(piece.spin) * age # 面内旋转角。
		var tilt: float = cos(float(piece.tilt) * age) # 翻面时的真实投影。
		var perspective: float = 1.0 / maxf(0.55, 1.0 + float(piece.depth) * age) # 前后纵深透视。
		var origin: Vector2 = center + velocity * age + Vector2(velocity.x * age * age * 0.36, 360.0 * _unit * age * age) # 原速度、加速度和重力不缩减。
		var alpha: float = (1.0 - smoothstep(0.60, 0.96, age)) * (0.79 + absf(tilt) * 0.21) # 原完整退场时长。
		var energy: float = float(piece.glow) * (0.65 + 0.35 * absf(tilt)) # 面向镜头时更炽热。
		var flash: float = exp(-age * 28.0) # 断裂瞬间的短白热层，随后迅速露出有色碎片。
		var offset: int = index * 25 # 本片固定顶点起点。
		for vertex: int in range(3): # 刚性翻面，不用整体平移蒙版伪装破碎。
			var point: Vector2 = local[vertex] # 当前相对顶点。
			_triangle[vertex] = origin + Vector2(point.x * tilt, point.y).rotated(angle) * perspective
			_vertices[offset + vertex] = _triangle[vertex]
			_colors[offset + vertex] = Color(Color(0.18, 0.55, 1.0).lerp(Color(0.86, 0.97, 1.0), float(vertex) * 0.30 + flash * 0.36), alpha * energy * (0.19 + float(vertex) * 0.07 + flash * 0.30))
		for edge: int in range(3): # 连续蓝雾柔边包住细白热断口。
			_edge(offset + 3 + edge * 6, _triangle[edge], _triangle[(edge + 1) % 3], 3.1 * _unit, alpha * energy * 0.92)
		_tail(offset + 21, origin, velocity, age, alpha * energy)
		if index % 11 == 0 and age < 0.55: # 仅15个主碎片保留更宽散射，数量固定。
			batch.glow(origin, Vector2(21.0, 13.0) * _unit, Color(0.17, 0.57, 1.0), alpha * energy * 0.26)
	batch.triangles(_vertices, _indices, _colors)

## [param first] 为固定网格偏移；[param a]、[param b] 是断口端点；[param width] 和 [param gain] 为柔光宽度及白热峰值。
func _edge(first: int, a: Vector2, b: Vector2, width: float, gain: float) -> void:
	var normal: Vector2 = Vector2(-(b - a).y, (b - a).x).normalized() * width # 横向连续羽化，不创建独立叠层。
	for side: int in range(3): # 外蓝透明、中间白热、外蓝透明。
		var shift: float = 1.0 - float(side) # 横向正侧、中心、负侧。
		var tint: Color = Color(0.86, 0.97, 1.0, gain) if side == 1 else Color(0.12, 0.48, 1.0, 0.0) # 透明外缘完全不描硬轮廓。
		_vertices[first + side] = a + normal * shift
		_vertices[first + side + 3] = b + normal * shift
		_colors[first + side] = tint
		_colors[first + side + 3] = tint

## 在 [param first] 偏移写入 [param origin] 后方、沿 [param velocity] 的短尾光；[param age] 控制长度，[param gain] 控制退场。
func _tail(first: int, origin: Vector2, velocity: Vector2, age: float, gain: float) -> void:
	var direction: Vector2 = velocity.normalized() # 原飞散方向。
	var normal: Vector2 = Vector2(-direction.y, direction.x) * 1.3 * _unit # 尾端半宽。
	var start: Vector2 = origin - direction * (4.0 + age * 24.0) * _unit # 运动拉出的短尾迹。
	var tint: Color = Color(0.25, 0.65, 1.0, gain * 0.17 * (1.0 - smoothstep(0.35, 0.50, age))) # 仅早期存在的离子尾光。
	_vertices[first] = start; _vertices[first + 1] = start
	_vertices[first + 2] = origin - normal; _vertices[first + 3] = origin + normal
	for vertex: int in range(4): _colors[first + vertex] = tint # 四角共同淡出。

## 离场后丢弃有限几何与运动数据，无场景引用、材质或纹理残留。
func stop() -> void:
	_pieces.clear()
	_vertices.clear()
	_colors.clear()
	_indices.clear()
