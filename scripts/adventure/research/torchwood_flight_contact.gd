## 火炬的公共连续接触几何。普通节点弹、真实矩形扫掠与独立电球共用实际火焰区域。
extends RefCounted

const Sweep = preload("res://scripts/battle/projectiles/combat/projectile_contact_sweep.gd")

## [param projectile] 未入场或 [param game] 已失效时拒绝接触，不分配几何缓存。
static func can_contact_native(projectile: Bullet000NormBase, game: MainGameManager) -> bool:
	if not is_instance_valid(projectile) or not is_instance_valid(game) or game.board == null:
		return false
	var index := game.board.torchwood_geometry # 只有真实火炬入树后才存在。
	return index != null and can_contact_index(projectile, index, projectile.is_physical_projectile())

## 调用方已验证弹体 [param projectile] 和火炬索引 [param index]。返回本步是否仍需查找火焰。
## [param physical] 为当前是否属物理弹。基础强化后仍可附魔，故每步重新检查转职火炬。
static func can_contact_index(projectile: Bullet000NormBase, index: BoardRuntime.TorchwoodGeometry, physical: bool) -> bool:
	if projectile.external_torchwood_only:
		if not projectile.payload_augmentation.is_valid():
			return false
	elif projectile.torchwood_base_boosted and not projectile.is_can_up and not projectile.payload_augmentation.is_valid():
		# 只剩转职附魔时，先排除已附魔或战场没有转职火炬的弹体。
		if projectile.torchwood_infusion != null or not projectile.is_inside_tree() \
				or not projectile.get_tree().has_group(&"promoted_torchwood"):
			return false
	return physical and projectile.bullet_camp == CharacterRegistry.CharacterType.Plant and projectile.is_inside_tree() \
			and index.has_sources() and (projectile.external_torchwood_only or projectile.can_receive_native_torchwood())

## [param projectile] 从当前世界位置直飞 [param finish]，用 [param index] 同步后的火焰范围排除远处弹道。
## 仅用于已检查资格、无更早障碍或反射的直线段。候选仍须回到完整的命中顺序判断。
static func near_torch(projectile: Bullet000NormBase, finish: Vector2, index: RefCounted) -> bool:
	var collider: CollisionShape2D = projectile.torchwood_contact_shape # 与原生精确扫掠使用同一碰撞器。
	if collider == null or collider.shape == null:
		return false
	var start: Rect2 = collider.global_transform * collider.shape.get_rect() # 保留当前旋转、缩放和偏移。
	var motion: Vector2 = finish - projectile.global_position # 不假定向右移动。
	return index.intersects_coverage(start.merge(Rect2(start.position + motion, start.size)))

## [param projectile] 为原生实体弹，先检查是否仍有可消费资格，再使用真实碰撞形状。
static func first_native(projectile: Bullet000NormBase, start: Vector2, finish: Vector2) -> Dictionary:
	if not can_contact_native(projectile, Global.main_game):
		return {}
	var collider: CollisionShape2D = projectile.torchwood_contact_shape
	if collider == null or collider.shape == null:
		return {}
	var pose: Transform2D = collider.global_transform # 真实弹体尺寸与偏移，不能假定美术中心。
	pose.origin += start - projectile.global_position
	return first_shape(projectile, collider.shape, pose, finish - start)

## 所有执行器使用同一真实形状扫掠；[param eligible] 仅决定剩余强化资格。
## 原生弹省略回调，直接读取火炬资格；空路径不分配逐弹闭包。
static func first_shape(projectile: Node2D, probe: Shape2D, pose: Transform2D, motion: Vector2, eligible: Callable = Callable()) -> Dictionary:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or game.board == null or not game.is_ancestor_of(projectile):
		return {}
	var index: RefCounted = game.board.torchwood_geometry # 单场共享的几何宽相。
	if index == null or not index.has_sources():
		return {}
	var native: Bullet000NormBase = projectile as Bullet000NormBase if not eligible.is_valid() else null # 独立弹仍使用自定义资格。
	if not eligible.is_valid() and native == null:
		return {}
	var bounds: Rect2 = pose * probe.get_rect()
	var swept: Rect2 = bounds.merge(Rect2(bounds.position + motion, bounds.size))
	var best: float = INF
	var selected: Plant023TorchWood
	for entry: RefCounted in index.candidates(swept):
		if not swept.intersects(entry.bounds, true) or not is_instance_valid(entry.torch) or not is_instance_valid(entry.flame):
			continue
		var torch: Plant023TorchWood = entry.torch as Plant023TorchWood # 只在局部宽相候选上核对即时战斗资格。
		var flame: CollisionShape2D = entry.flame
		if torch == null or flame.disabled or flame.shape == null:
			continue
		if not (torch.needs_projectile_contact(native) if native != null else bool(eligible.call(torch))):
			continue
		var fraction: float = Sweep.shape_fraction(probe, pose, motion, flame.shape, flame.global_transform)
		if fraction < best or (fraction == best and is_instance_valid(selected) and torch.get_instance_id() < selected.get_instance_id()):
			best = fraction
			selected = torch
	return {} if selected == null else {"torch": selected, "fraction": best}

## 经典卡火炬只查询弹身及前方40像素实际相交的候选，复用同一个棋盘索引。
static func delays_native_collision(projectile: Bullet000NormBase) -> bool:
	var game: MainGameManager = Global.main_game
	if not can_contact_native(projectile, game):
		return false
	var collider: CollisionShape2D = projectile.torchwood_contact_shape
	if not is_instance_valid(collider) or collider.shape == null:
		return false
	var rect: Rect2 = collider.global_transform * collider.shape.get_rect()
	var ahead: Rect2 = rect.merge(Rect2(rect.position + Vector2(40.0, 0.0), rect.size))
	for entry: RefCounted in game.board.torchwood_geometry.candidates(ahead):
		if ahead.intersects(entry.bounds, true) and is_instance_valid(entry.torch) and entry.torch.should_delay_collision(projectile):
			return true
	return false

## [param start]、[param finish] 为实际经过的区间；只消费区间内的强化，换形时同步停止旧弹。
static func consume_native(projectile: Bullet000NormBase, start: Vector2, finish: Vector2, exclusive_end: bool = false) -> bool:
	var cursor: Vector2 = start
	# 基础和转职最多两次；乱流回调没有接受时亦不得无限重复。
	for _step: int in 2:
		var contact: Dictionary = first_native(projectile, cursor, finish)
		if contact.is_empty() or (exclusive_end and float(contact.fraction) >= 1.0):
			return false
		var prior: Vector2 = projectile.global_position
		var point: Vector2 = cursor.lerp(finish, contact.fraction)
		projectile.global_position = point
		if is_instance_valid(contact.torch) and contact.torch.affect_projectile(projectile):
			return true
		projectile.global_position = prior
		cursor = point
	return false

## 仍由原生 Area2D 负责大多数命中。仅在真实过火的步长内，先兑现火焰之前
## 的新接触；否则在同一物理步跨过目标和火炬会使伤害错误地提前放大。
static func consume_ordered_native(projectile: Bullet000NormBase, start: Vector2, finish: Vector2, resolve_end: bool = false) -> bool:
	var cursor: Vector2 = start # 当前尚未兑现的轨迹。
	for _step: int in 2:
		var contact: Dictionary = first_native(projectile, cursor, finish)
		if contact.is_empty() or (resolve_end and float(contact.fraction) >= 1.0):
			break
		var point: Vector2 = cursor.lerp(finish, contact.fraction)
		if Sweep.resolve_native_prefix(projectile, cursor, point):
			return true
		var prior: Vector2 = projectile.global_position
		projectile.global_position = point
		if is_instance_valid(contact.torch) and contact.torch.affect_projectile(projectile):
			return true
		projectile.global_position = prior
		cursor = point
	return resolve_end and Sweep.resolve_native_prefix(projectile, cursor, finish)

## 独立弹体的基础和转职资格；实际接触仍由 first_shape 确认。
static func independent_eligible(torch: Plant023TorchWood, base_pending: bool, promotion_pending: bool,
		excluded_base_source: int = 0) -> bool:
	return torch.can_torch_act() and not torch.payload_modifier.is_valid() \
		and ((base_pending and torch.get_instance_id() != excluded_base_source) or (promotion_pending and not torch._promotion_rules.is_empty()))
