## 杨桃五弹口的统一分配与障碍判定；即时蓄力和胶片执行共享真实星角。
extends RefCounted
const Query = preload("res://scripts/battle/plant_target_query.gd")
const UmbrellaAim = preload("res://scripts/adventure/research/umbrella_reflection.gd")
## 原生55度方向容差及贴身重叠范围。
const MIN_ALIGNMENT: float = 0.574
const CLOSE_AIM_DISTANCE_SQUARED: float = 28.0 * 28.0

## 供弹口分配使用的候选资料；选中后保留为这一轮唯一的目标锁。
class AimLock:
	## 活敌及其真正受击点；每次读取前复核。
	var target: Character000Base
	## 用于瞄准的真实形状中心。
	var point: Node2D
	## 动画开始时的受击点世界坐标，用于估计这一轮的移动量。
	var start: Vector2
	## 候选与植株的距离平方，较近威胁先参与分配。
	var distance_squared: float
	## 可直击目标的弹口下标，原始角度较贴近的排在前面。
	var mouths: Array[int] = []
	## 本帧预示的世界方向，失去直射机会时为零。
	var direction := Vector2.ZERO

## [param locks] 由本次齐射持有；优先近敌，保证每个合法星角尽量覆盖不同目标。
static func assign(game: MainGameManager, origins: PackedVector2Array, world_rays: PackedVector2Array,
		center: Vector2, states: int, candidates: Array[Character000Base], include_roof: bool,
		locks: Array[AimLock]) -> int:
	var available: Array[AimLock] = [] # 只排序至少能从一个弹口命中的目标。
	var alignment := PackedFloat32Array() # 索敌时重复使用五个相对角度。
	alignment.resize(origins.size())
	# 仅本次分配复用，下一株开火前可能增减伞、障碍或斜坡。
	var direct: bool = unobstructed(game) and not game.get_tree().has_group(UmbrellaAim.GROUP) # 只剩方向和距离约束。
	for candidate: Variant in candidates: # 同帧退场可能发生在区域刷新之前。
		if not is_instance_valid(candidate) or not Query.eligible(candidate, states):
			continue
		var point: Node2D = DetectComponent.homing_target_point(candidate) # 避开动画外观和逻辑行号。
		if not is_instance_valid(point):
			continue
		var position_world: Vector2 = point.global_position # 单个候选与所有真实弹口比较。
		var mouths: Array[int] = [] # 每个实际可达的弹口都可参与分配。
		for index: int in range(origins.size()): # 五个弹口的候选以较小转角优先。
			if direct:
				var offset: Vector2 = position_world - origins[index] # 直达时同一向量同时决定可达性和排序。
				if offset.is_zero_approx() or not position_world.is_finite():
					continue
				var cosine: float = offset.normalized().dot(world_rays[index]) # 用原精度判断方向，再写入排序数组。
				if not (offset.length_squared() <= CLOSE_AIM_DISTANCE_SQUARED or cosine >= MIN_ALIGNMENT):
					continue
				alignment[index] = cosine
			else:
				var route: Vector2 = route_point(game, origins[index], world_rays[index], candidate, position_world, include_roof) # 保留伞反射和斜坡。
				if not route.is_finite():
					continue
				alignment[index] = world_rays[index].dot(origins[index].direction_to(route))
			var rank: int = mouths.size() # 五项以内直接插入，保持等角度的原生顺序。
			while rank > 0 and alignment[index] > alignment[mouths[rank - 1]]:
				rank -= 1
			mouths.insert(rank, index)
		if not mouths.is_empty():
			var lock := AimLock.new() # 整轮只创建每个可用敌人的一份候选。
			lock.target = candidate
			lock.point = point
			lock.start = position_world
			lock.distance_squared = center.distance_squared_to(position_world)
			lock.mouths = mouths
			available.append(lock)
	available.sort_custom(_nearer_target)
	var assigned: int = 0 # 五个弹口都已分配后即可停止。
	for lock: AimLock in available: # 较远的目标可占空弹口，也可促使较近者换到另一个合适弹口。
		var visited := PackedByteArray() # 只标记本次分配已检查的弹口。
		visited.resize(locks.size())
		if _place_lock(lock, visited, locks):
			assigned += 1
			if assigned == locks.size():
				break
	return assigned

## [param first] 和 [param second] 优先比较实际距离，同距离以实例身份稳定排序。
static func _nearer_target(first: AimLock, second: AimLock) -> bool:
	if first.distance_squared == second.distance_squared:
		return first.target.get_instance_id() < second.target.get_instance_id()
	return first.distance_squared < second.distance_squared

## 将 [param lock] 放入空弹口。必要时移动已锁定目标来增加本轮覆盖数，[param visited] 将深度限制在弹口数内。
static func _place_lock(lock: AimLock, visited: PackedByteArray, locks: Array[AimLock]) -> bool:
	for index: int in lock.mouths: # 有可用空位时维持已分配目标的原方向。
		if visited[index] == 0 and locks[index] == null:
			locks[index] = lock
			return true
	for index: int in lock.mouths: # 五个扇区有重叠时，尝试找到一条能腾出空位的分配路径。
		if visited[index] != 0:
			continue
		visited[index] = 1
		if _place_lock(locks[index], visited, locks):
			locks[index] = lock
			return true
	return false

## 原生合法直接射线或已有反射路线。
static func route_point(game: MainGameManager, origin: Vector2, ray: Vector2, target: Character000Base,
		center: Vector2, include_roof: bool) -> Vector2:
	if can_aim(game, origin, center, ray, include_roof):
		return center
	return UmbrellaAim.aim(game,origin,ray,target,-1,8,MIN_ALIGNMENT)

static func can_aim(game: MainGameManager, origin: Vector2, aim: Vector2, nominal: Vector2, include_roof: bool) -> bool:
	var offset: Vector2 = aim - origin # 贴身重叠时仍可朝受击点离手。
	return not offset.is_zero_approx() \
		and (offset.length_squared() <= CLOSE_AIM_DISTANCE_SQUARED or offset.normalized().dot(nominal) >= MIN_ALIGNMENT) \
		and clear_path(game, origin, aim, include_roof)

## [param game] 当前棋盘无直线阻挡源也无斜坡时，任意两点都能通过 [method clear_path]。
static func unobstructed(game: MainGameManager) -> bool:
	return is_instance_valid(game) and game.board != null and not game.board.has_linear_projectile_obstacles() \
		and not is_instance_valid(game.main_game_slope) and game.is_inside_tree()

## 用线性弹体相同的棋盘轮廓与单向坡面检查 [param origin] 到 [param destination] 的直路。
static func clear_path(game: MainGameManager, origin: Vector2, destination: Vector2, include_roof: bool) -> bool:
	if game.board.first_attack_obstacle(origin, destination, AttackInteraction.ALL).is_finite():
		return false
	var slope: MainGameSlope = game.main_game_slope # 斜坡在棋盘轮廓之外拥有独立的实体碰撞面。
	if is_instance_valid(slope):
		for row: int in range(game.board.lanes.size()): # 杨桃跨行飞行，沿途各行迎面坡均可能挡弹。
			if slope.first_projectile_contact(origin, destination, row, include_roof) != destination:
				return false
	return true

## [param rays] 为冻结的容器局部方向；到真正执行时才分配当前目标，不持有跨帧敌人。
static func resolve_rays(game: MainGameManager, origins: PackedVector2Array, rays: PackedVector2Array,
		center: Vector2, include_roof: bool) -> PackedVector2Array:
	var basis: Transform2D = game.bullets.global_transform # 原始五向统一转换成世界轴。
	var world_rays := PackedVector2Array()
	for ray: Vector2 in rays:
		world_rays.append(basis.basis_xform(ray).normalized())
	var locks: Array[AimLock] = []
	locks.resize(origins.size())
	assign(game, origins, world_rays, center, Zombie000Base.E_BeAttackStatusZombie.IsNorm,
		game.plant_target_query.field(game), include_roof, locks)
	var inverse: Transform2D = basis.affine_inverse() # 实际发射仍使用原容器坐标。
	var result: PackedVector2Array = rays.duplicate()
	for index: int in locks.size():
		var lock: AimLock = locks[index] # 未匹配星角保留原生散射。
		if lock==null or not is_instance_valid(lock.target):
			continue
		var point: Vector2 = route_point(game, origins[index], world_rays[index], lock.target, lock.point.global_position, include_roof)
		if point.is_finite() and not point.is_equal_approx(origins[index]):
			result[index] = inverse.basis_xform(origins[index].direction_to(point)).normalized()
	return result
