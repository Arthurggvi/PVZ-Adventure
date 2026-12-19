## 矩阵仅在显示帧准备一份表现快照。所有命中仍以物理步的真实端点为准。
extends RefCounted

const DECORATION_BUDGET: int = 96
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_electric_peashooter_promotion_art.gd")
const ArcVisual = preload("res://scripts/fx/electric_pea_arc_visual.gd")
const StrokeBatch = preload("res://scripts/fx/electric_pea_stroke_batch.gd")
const MatrixBeams = preload("res://scripts/fx/electric_pea_matrix_beams.gd")

## 按母株登记顺序冻结的球心、外观和实例号。后台任务不持有任何弹体。
var _points := PackedVector2Array()
## 对应球心的离手等阶。
var _ranks := PackedInt32Array()
## 参与同位置排序和装饰相位的完整 64 位实例号。
var _identities := PackedInt64Array()
## 各母株有效端点区间的上界，不含末端。
var _ends := PackedInt32Array()
## 当前世界快照到矩阵宿主坐标的变换。
var _to_local := Transform2D.IDENTITY
## 每组仅排序整数下标，所有数组均归本展示器独占。
var _indices: Array[int] = []
## 展开后的展示坐标，每条连线一对。
var _lines := PackedVector2Array()
var _line_ranks := PackedInt32Array()
var _line_seeds := PackedInt64Array()
var _colors: Array[Dictionary] = []
var _visual_time: float = 0.0
## 矩阵只绘制连续折线，复用本场画布已经展开的三角索引。
var _strokes := StrokeBatch.new(true)
var _main_beams := MatrixBeams.new()
## 本场主线的数值缓冲，与同帧装饰共用一次任务调度。
var _geometry := MatrixBeams.Geometry.new()
## 当前主线与装饰折线的生成任务，负值表示没有在途写入。
var _job: int = -1
## 少量连线留到确实绘制时才同步计算，避免隐藏画布和无绘制环境额外工作。
var _pending: bool = false

func configure(host: Node2D) -> void:
	host.add_child(_main_beams)
	for rank: int in range(5):
		_colors.append(PromotionArt.effect_colors(rank))

## 在主线程读取 [param groups] 的原生弹体，不改变结算列表。
## [param world_to_local] 对应当前世界端点，[param clock] 为矩阵累计游戏秒数。
func capture(groups: Dictionary[int, Array], world_to_local: Transform2D, clock: float) -> void:
	finish_geometry()
	_points.clear()
	_ranks.clear()
	_identities.clear()
	_ends.clear()
	_to_local = world_to_local
	_visual_time = clock
	var count: int = 0 # 只统计同一母株中相邻有效端点的连线数。
	for members: Array in groups.values(): # 每株独立建立排序区间。
		if members.size() < 2:
			continue
		var first: int = _points.size() # 当前组在平铺数组中的起点。
		for reference: Variant in members: # 按原生端点身份过滤已释放或已排队的球。
			if not is_instance_valid(reference) or reference.is_queued_for_deletion():
				continue
			var ball: ElectricPeaProjectile = reference # 展示阶段只读取一次世界变换。
			_points.append(ball.global_position)
			_ranks.append(clampi(ball.shot.appearance_rank, 0, 4))
			_identities.append(ball.get_instance_id())
		_ends.append(_points.size())
		count += maxi(0, _points.size() - first - 1)
	_pending = count > 0
	if count >= 32 and _main_beams.is_visible_in_tree() and DisplayServer.get_name() != "headless":
		_job = WorkerThreadPool.add_task(_prepare_frame, true, "Electric matrix geometry")
		_pending = false
	else:
		_build_lines()
		if not _pending:
			_geometry.used = 0


## [param a] 和 [param b] 是世界快照内下标。与物理网络一致，先按横纵坐标再按实例号排序。
func _point_less(a: int, b: int) -> bool:
	var first: Vector2 = _points[a] # 使用未做局部变换的原始位置。
	var second: Vector2 = _points[b] # 重合端点的编号不能以数组次序代替。
	if first.x != second.x:
		return first.x < second.x
	if first.y == second.y:
		return _identities[a] < _identities[b]
	return first.y < second.y


## 对数值快照排序并生成所有线段。主线程仅在任务回收后读取结果。
func _build_lines() -> void:
	_lines.clear()
	_line_ranks.clear()
	_line_seeds.clear()
	var first: int = 0 # 当前母株的下标起点。
	for end: int in _ends: # 允许一组中的所有端点同帧退场。
		if end - first >= 2:
			_indices.clear()
			for slot: int in range(first, end): # 同步快照内只按原生位置排序。
				_indices.append(slot)
			_indices.sort_custom(_point_less)
			var previous_point: Vector2 = _to_local * _points[_indices[0]] # 当前连线起点。
			var previous_id: int = _identities[_indices[0]] # 只用于装饰相位。
			for index: int in range(1, _indices.size()): # 不跨母株连接。
				var slot: int = _indices[index] # 本段右端。
				var point: Vector2 = _to_local * _points[slot] # 当前实际终点。
				var ball_id: int = _identities[slot] # 保留原有时间错位。
				_lines.append(previous_point)
				_lines.append(point)
				_line_ranks.append(_ranks[slot])
				_line_seeds.append(previous_id ^ (ball_id * 31))
				previous_point = point
				previous_id = ball_id
		first = end


## 大批次用同一个纯数值任务完成快照排序、连线和描边。
func _prepare_frame() -> void:
	_build_lines()
	_build_geometry()


## 同步 [param host] 上的主线与装饰，主线仍只使用本显示帧的真实端点。
func draw(host: Node2D) -> void:
	finish_geometry()
	if _pending:
		_build_geometry()
		_pending = false
	_main_beams.submit(_geometry)
	if not _lines.is_empty():
		_strokes.submit(host)


## 在改写快照、绘制或释放战场前回收本次纯几何任务。
func finish_geometry() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


## 仅读取当前物理快照，打包全部主线与原有装饰折线，写入该展示器独占的数值缓冲。
func _build_geometry() -> void:
	_geometry.build(_lines, _line_ranks)
	_strokes.clear()
	for index: int in range(mini(_line_ranks.size(), DECORATION_BUDGET)): # 超出预算只省略装饰，所有真实线与结算仍保留。
		_draw_current(_lines[index * 2], _lines[index * 2 + 1], _line_seeds[index],
			_colors[_line_ranks[index]])


## 在 [param start] 至 [param finish] 的真实直线上绘制短电流前沿。
## [param seed] 固定各连线错开的节奏，[param colors] 为出手三色；侧偏不足一像素，不冒充额外碰撞宽度。
func _draw_current(start: Vector2, finish: Vector2, seed: int, colors: Dictionary) -> void:
	var direction: Vector2 = finish - start # 主判定始终是未偏移的两点直线。
	var length: float = direction.length() # 过短的连线只保留准确主线。
	if length < 8.0:
		return
	var clock: float = _visual_time + ArcVisual.noise(seed, 1) * 0.54 # 每条线错开脉冲，避免整片矩阵同步频闪。
	var cycle: int = floori(clock / 0.54) # 每半秒只换一次固定细碎形态。
	var phase: float = fposmod(clock, 0.54) / 0.54 # 一个电流包由前端滑到后端。
	var energy: float = sin(phase * PI) * 0.76 # 在每轮首尾完全淡出后才切换形态。
	var span: float = minf(0.30, 28.0 / length) # 亮包只占短段，长连线也不出现大片光带。
	var head: float = lerpf(span, 1.0, phase) # 亮包的前端始终停在真实端点以内。
	var tail: Vector2 = start.lerp(finish, head - span) # 短包开始处精确贴合主线。
	var tip: Vector2 = start.lerp(finish, head) # 短包结束处精确贴合主线。
	var path: PackedVector2Array = ArcVisual.make_path(tail, tip, seed + cycle * 71, 0.85, 5.5, 7) # 最多七段且偏移小于真实半宽。
	_strokes.add_strand(path, colors, energy, 0.85)
	if phase > 0.25 and phase < 0.63:
		var root: Vector2 = path[path.size() / 2] # 短枝从当前电流包中段发出。
		var side: float = -1.0 if seed % 2 == 0 else 1.0 # 由线身份决定朝向，保持稳定。
		var spur := PackedVector2Array([root, root + direction.normalized() * 1.7 + direction.normalized().orthogonal() * side * 2.2,
			root + direction.normalized() * 4.0 + direction.normalized().orthogonal() * side * 3.8]) # 仅一根不超过四像素侧偏的小枝。
		_strokes.add_polyline_pair(spur, Color(colors.rim, energy * 0.16), 1.6, Color(colors.core, energy * 0.36), 0.65)
