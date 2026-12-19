## 杨桃瞄准的局部目标索引。同一物理步共享一份坐标快照，首次需要分区检索时才建桶。
extends RefCounted

## 地面目标分桶宽度，单位世界像素，与普通格宽接近。
const BUCKET_SIZE: float = 96.0
## 稀疏超大地图直接遍历已占用的桶，不跨空白层逐级扩展。
const MAX_SHELL: int = 28
## 常见密度下先在连续点列上找最近项。更密集的场面继续使用分桶搜索。
const DIRECT_LIMIT: int = 256
## 同一物理步复用的各真实受击节点。
var _points: Array[Node2D] = []
## 和受击节点同序的当前世界坐标快照。
var _positions := PackedVector2Array()
## 与坐标配对的原始实例编号。等距时无需反复解引用，最终目标仍核对实时资格。
var _ids := PackedInt64Array()
## 和受击点同序的候选角色。
var _targets: Array[Character000Base] = []
## 桶的容器在相邻物理步之间复用。
var _buckets: Dictionary[Vector2i, Array] = {}
## 本步真正存在目标的桶索引。
var _occupied: Array[Vector2i] = []
## 当前有效桶的左上坐标，建桶前不可用。
var _first := Vector2i.ZERO
## 当前有效桶的右下坐标，建桶前不可用。
var _last := Vector2i.ZERO
## 已采样的物理帧，同帧所有星弹共用。
var _frame: int = -1
## 构建次数供压力测试核对跨弹共享。
var builds: int = 0

## [param game] 当前物理时间第一次发生锁定才采样，其他弹体不查询角色树。
func refresh(game: MainGameManager) -> void:
	var frame: int = Engine.get_physics_frames() # 官方场景物理步号。
	if _frame == frame:
		return
	_frame = frame
	builds += 1
	for key: Vector2i in _occupied: # 活跃桶复用容器，空桶不重新扫描。
		_buckets[key].clear()
	_occupied.clear()
	_points.clear()
	_positions.clear()
	_ids.clear()
	_targets.clear()
	var candidates: Array[Character000Base] = game.detect_component_global.field_homing_targets(
		Zombie000Base.E_BeAttackStatusZombie.IsNorm) # 和齐射共用全场地面候选。
	for target: Variant in candidates: # 区域刷新前仍可能保留已离场的引用。
		if is_instance_valid(target) and ground_target(target):
			_add(target)
	# 小规模战斗可能长期不再建桶，及时归还先前大场面遗留的空桶。
	if _positions.size() <= DIRECT_LIMIT and _buckets.size() > 128:
		_buckets.clear()

## 将有正式受击点的 [param target] 加入当前只读位置快照。
func _add(target: Character000Base) -> void:
	var point: Node2D = aim_point(target) # 比实体脚点更贴合真实碰撞。
	if point == null or not point.global_position.is_finite():
		return
	_targets.append(target)
	_points.append(point)
	_positions.append(point.global_position)
	_ids.append(target.get_instance_id())

## 只有点列搜索不能直接选定时，才按本步原始次序建立空间桶。目标退场不会改变快照位置。
func _build_buckets() -> void:
	for index: int in _positions.size(): # 采样顺序不因查询或目标失效改变。
		var position := _positions[index] # 本步固定的受击点。
		var key: Vector2i = _bucket(position) # 世界坐标允许负值。
		if not _buckets.has(key):
			_buckets[key] = []
		var entries: Array = _buckets[key] # 只复用空间存储，角色引用来自当前战斗。
		if entries.is_empty():
			if _occupied.is_empty():
				_first = key
				_last = key
			else:
				_first = _first.min(key)
				_last = _last.max(key)
			_occupied.append(key)
		entries.append(index)
	if _buckets.size() > maxi(128, _occupied.size() * 4):
		var live: Dictionary[Vector2i, Array] = {} # 释放远处移动地形留下的历史桶。
		for key: Vector2i in _occupied: # 每项直接转移已获容器。
			live[key] = _buckets[key]
		_buckets = live

## [param origin] 是星弹当前位置，[param excluded] 为该弹已经命中的敌人。
## 返回欧氏距离最近的有效目标下标；不考虑原弹道方向。
func nearest(origin: Vector2, excluded: Dictionary[int, bool]) -> int:
	if _positions.is_empty() or not origin.is_finite():
		return -1
	if _positions.size() <= DIRECT_LIMIT:
		var closest: int = _nearest_sample(origin, excluded) # 若该目标已失效，仍需按原快照搜索。
		if closest >= 0:
			return closest
	if _occupied.is_empty():
		_build_buckets()
	var center: Vector2i = _bucket(origin).clamp(_first, _last) # 盘外查询从最近的索引边开始。
	var extent: Vector2i = (center - _first).max(_last - center) # 覆盖所有有效桶所需壳层。
	var limit: int = maxi(extent.x, extent.y) # 极端稀疏范围走占用列表。
	var best: int = -1 # 对应当前最近目标的下标。
	if limit > MAX_SHELL:
		for key: Vector2i in _occupied: # 跳过超大地图的空白空间。
			best = _scan(key, origin, excluded, best)
		return best
	for layer: int in range(limit + 1): # 从近到远访问每个空间桶一次。
		var raw_min: Vector2i = center - Vector2i(layer, layer) # 当前壳层左上角。
		var raw_max: Vector2i = center + Vector2i(layer, layer) # 当前壳层右下角。
		var low: Vector2i = raw_min.max(_first) # 有效区域内的左上角。
		var high: Vector2i = raw_max.min(_last) # 有效区域内的右下角。
		for y: int in range(low.y, high.y + 1): # 上下边横扫，中间只查左右边。
			if y == raw_min.y or y == raw_max.y:
				for x: int in range(low.x, high.x + 1): # 本壳唯一的整行。
					best = _scan(Vector2i(x, y), origin, excluded, best)
			else:
				if raw_min.x >= _first.x:
					best = _scan(Vector2i(raw_min.x, y), origin, excluded, best)
				if raw_max.x <= _last.x and raw_max.x != raw_min.x:
					best = _scan(Vector2i(raw_max.x, y), origin, excluded, best)
		if best >= 0:
			var outside: float = _outer_gap(origin, low, high) # 未查询区的最小可能距离。
			if _positions[best].distance_squared_to(origin) < outside * outside:
				return best
	return best

## [param origin] 与本步坐标比较，跳过 [param excluded] 中已命中的实例。等距按编号选取。
## 仅在选中的目标确实仍有资格时返回下标；失效或未找到则返回 -1，回到完整分桶搜索。
func _nearest_sample(origin: Vector2, excluded: Dictionary[int, bool]) -> int:
	var best: int = -1 # 尚未找到合格距离。
	var distance: float = INF # 使用与分桶路径相同的精度和平方距离。
	var identity: int = 0 # 同分时仅接受更小的实例编号。
	for index: int in _positions.size(): # 同一帧内即使已有对象被移除，也只先比几何。
		var score: float = _positions[index].distance_squared_to(origin) # 当前受击点的平方距离。
		if score > distance:
			continue
		var id: int = _ids[index] # 采样时的编号，不在此处解引用可能已退场的角色。
		if (score < distance or id < identity) and not excluded.has(id):
			distance = score
			identity = id
			best = index
	if best >= 0:
		var target: Variant = _targets[best] # 其他星弹可在同一物理帧移除该角色。
		if is_instance_valid(target) and ground_target(target):
			return best
	return -1

## 对 [param key] 内的目标按距 [param origin] 的平方距离排序，[param excluded] 与 [param best] 延续之前结果。
func _scan(key: Vector2i, origin: Vector2, excluded: Dictionary[int, bool], best: int) -> int:
	var entries: Variant = _buckets.get(key) # 多数查询只会碰到很少的已占用桶。
	if entries == null or entries.is_empty():
		return best
	var chosen: int = best # 当前赢家。
	var best_score: float = INF if best < 0 else _positions[best].distance_squared_to(origin) # 当前能获胜的距离代价。
	var identity: int = 0 if best < 0 else _targets[best].get_instance_id() # 同分按稳定身份。
	for index: int in entries: # 优先比较快照数字，再访问真实实体。
		var score: float = _positions[index].distance_squared_to(origin) # 仅比较世界距离。
		if score > best_score:
			continue
		var candidate: Variant = _targets[index] # 同帧其他命中可能已将它移除。
		if not is_instance_valid(candidate) or not ground_target(candidate):
			continue
		var id: int = candidate.get_instance_id() # 被本发击中的角色不能重新锁定。
		if not excluded.has(id) and (score < best_score or id < identity):
			chosen = index
			best_score = score
			identity = id
	return chosen

## 从 [param origin] 到 [param low]、[param high] 已查区域外最近有效桶的欧氏距离下界。
func _outer_gap(origin: Vector2, low: Vector2i, high: Vector2i) -> float:
	var boundary: float = INF # 没有未查区域时可以直接选定。
	if low.x > _first.x:
		boundary = minf(boundary, maxf(0.0, origin.x - low.x * BUCKET_SIZE))
	if high.x < _last.x:
		boundary = minf(boundary, maxf(0.0, (high.x + 1) * BUCKET_SIZE - origin.x))
	if low.y > _first.y:
		boundary = minf(boundary, maxf(0.0, origin.y - low.y * BUCKET_SIZE))
	if high.y < _last.y:
		boundary = minf(boundary, maxf(0.0, (high.y + 1) * BUCKET_SIZE - origin.y))
	return boundary

## [param point] 所在的世界桶。
static func _bucket(point: Vector2) -> Vector2i:
	return Vector2i((point / BUCKET_SIZE).floor())

## 返回快照 [param index] 的地面角色。
func target_at(index: int) -> Character000Base:
	return _targets[index]

## 返回快照 [param index] 对应的真实受击点节点，用于锁定后跟踪。
func point_at(index: int) -> Node2D:
	return _points[index]

## [param target] 仍是可锁定的活跃地面敌方角色。
static func ground_target(target: Character000Base) -> bool:
	return DetectComponent.matches_homing_target(target, Zombie000Base.E_BeAttackStatusZombie.IsNorm)

## 取得 [param target] 的真实受击形状中心，而非装饰精灵或影子的中心。
static func aim_point(target: Character000Base) -> Node2D:
	return DetectComponent.homing_target_point(target)
