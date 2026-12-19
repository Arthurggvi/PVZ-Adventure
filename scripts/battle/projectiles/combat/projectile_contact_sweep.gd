## 连续弹道通用窄相与局部有序命中；只有实际交互段才启用。
extends RefCounted

const CONTACT_STEPS: int = 12

## [param probe] 从 [param pose] 沿 [param motion] 与 [param target] 首次相交的比例，未命中返回 INF。
static func shape_fraction(probe: Shape2D, pose: Transform2D, motion: Vector2,
		target: Shape2D, target_pose: Transform2D) -> float:
	if target == null:
		return INF
	if probe.collide(pose, target, target_pose):
		return 0.0
	if not probe.collide_with_motion(pose, motion, target, target_pose, Vector2.ZERO):
		return INF
	var low: float = 0.0 # 尚未接触的前缀。
	var high: float = 1.0 # 已确认接触的前缀。
	for _step: int in CONTACT_STEPS:
		var middle: float = (low + high) * 0.5
		if probe.collide_with_motion(pose, motion * middle, target, target_pose, Vector2.ZERO):
			high = middle
		else:
			low = middle
	return high

## 裁切后的实际运动前缀：先处理边界前的新接触，伤害仍由原生分派结算。
static func resolve_native_prefix(projectile: Bullet000NormBase, start: Vector2, finish: Vector2) -> bool:
	if start.is_equal_approx(finish) or not is_instance_valid(projectile.area_2d_attack) or not projectile.area_2d_attack.monitoring:
		return false
	var collider: CollisionShape2D = projectile.get_node_or_null(^"Area2DAttack/CollisionShape2D") as CollisionShape2D
	if collider == null or collider.shape == null:
		return false
	var pose: Transform2D = collider.global_transform
	pose.origin += start - projectile.global_position
	var motion: Vector2 = finish - start
	var bounds: Rect2 = pose * collider.shape.get_rect()
	var swept: Rect2 = bounds.merge(Rect2(bounds.position + motion, bounds.size))
	var broad := RectangleShape2D.new()
	broad.size = swept.size
	var areas: Array[Area2D] = CombatExplosion.query_shape(projectile.get_world_2d().direct_space_state, broad,
		Transform2D(0.0, swept.get_center()), projectile.area_2d_attack.collision_mask, true)
	var contacts: Array[Dictionary] = [] # 先冻结接触顺序，回调期间逐个验证实例。
	for area: Area2D in areas:
		if projectile.area_2d_attack.overlaps_area(area) or not projectile.can_sweep_native_area(area):
			continue
		var fraction: float = INF
		for owner_id: int in area.get_shape_owners():
			if area.is_shape_owner_disabled(owner_id):
				continue
			var target_pose: Transform2D = area.global_transform * area.shape_owner_get_transform(owner_id)
			for index: int in area.shape_owner_get_shape_count(owner_id):
				var target: Shape2D = area.shape_owner_get_shape(owner_id, index)
				fraction = minf(fraction, shape_fraction(collider.shape, pose, motion, target, target_pose))
		if fraction < 1.0:
			contacts.append({"area": area, "fraction": fraction})
	contacts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.fraction < b.fraction if a.fraction != b.fraction else a.area.get_instance_id() < b.area.get_instance_id())
	var prior: Vector2 = projectile.global_position
	var direction_before: Vector2 = projectile.direction
	for hit: Dictionary in contacts:
		if not is_instance_valid(hit.area) or not projectile.can_sweep_native_area(hit.area):
			continue
		projectile.global_position = start.lerp(finish, hit.fraction)
		projectile.dispatch_swept_native_contact(hit.area)
		if not projectile._native_contact_open() or not projectile.is_attack_active() or projectile.direction != direction_before:
			return true
	projectile.global_position = prior
	return false
