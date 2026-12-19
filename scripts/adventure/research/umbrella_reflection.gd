## 反弹：同一实际弹体和索敌共享世界线段、保护伞受击框及前向通路。
extends RefCounted

const Visual = preload("res://scripts/adventure/research/umbrella_promotion_visual.gd")
const Routes = preload("res://scripts/battle/plant_projectile_routes.gd")
const PEAS = [1, 2, 6]
const GROUP: StringName = &"umbrella_reflectors"

## 只在存在有效保护伞时求交；按实际路径顺序选择第一株。
static func contact(game: MainGameManager, start: Vector2, finish: Vector2,
		lane: int = -1, padding: float = 5.0) -> Dictionary:
	if not is_instance_valid(game) or game.board == null or not game.is_inside_tree() \
			or finish.x >= start.x or not game.get_tree().has_group(GROUP):
		return {}
	var best: float = INF
	var selected: Plant038UmbrellaLeaf
	for node: Node in game.get_tree().get_nodes_in_group(GROUP):
		var guard := node as Plant038UmbrellaLeaf
		if not _eligible_guard(game, guard) or (lane >= 0 and guard.lane != lane):
			continue
		var rect: Rect2 = bounds(guard, padding)
		if not rect.has_area() or start.x < rect.get_center().x:
			continue
		var fraction: float = _entry_fraction(rect, start, finish)
		if fraction < best:
			best = fraction
			selected = guard
	return {} if selected == null else {"guard":selected,"point":start.lerp(finish,best)}

## 原生实际承伤区域，不使用美术矩形或整个保护范围反弹友军子弹。
static func _eligible_guard(game: MainGameManager, guard: Plant038UmbrellaLeaf) -> bool:
	return is_instance_valid(game) and Plant038UmbrellaLeaf.active_guard(guard) \
		and game.is_ancestor_of(guard) and guard.plant_cell.board == game.board \
		and guard.phase_allows_hit() and guard.has_rule("umbrella_reflect")

static func bounds(guard: Plant038UmbrellaLeaf, padding: float = 5.0) -> Rect2:
	var collider := guard.hurt_box_component.hurt_box_real.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if collider == null or collider.disabled or collider.shape == null:
		return Rect2()
	return (collider.global_transform * collider.shape.get_rect()).grow(padding)

static func _entry_fraction(rect: Rect2, start: Vector2, finish: Vector2) -> float:
	var enter: float = 0.0
	var exit: float = 1.0
	var motion: Vector2 = finish-start
	for axis: int in range(2):
		if is_zero_approx(motion[axis]):
			if start[axis] < rect.position[axis] or start[axis] > rect.end[axis]:
				return INF
			continue
		var a: float = (rect.position[axis]-start[axis])/motion[axis]
		var b: float = (rect.end[axis]-start[axis])/motion[axis]
		enter = maxf(enter,minf(a,b))
		exit = minf(exit,maxf(a,b))
		if enter > exit:
			return INF
	return enter

## 判断两段路是否被棋盘或原生单向坡面阻断。
static func clear_path(game: MainGameManager, start: Vector2, finish: Vector2, attack_mask: int, lane: int = -1) -> bool:
	return not AttackPath.first_contact(game, start, finish, lane, attack_mask, true).is_finite()

## 统一反弹起手查询：固定反向弹只取水平路线，星弹仍按原星角选择。
## 入射先经过真实接触选择，出射使用同一反弹规则，不能凭空穿过甲板或其他反射者。
static func aim(game: MainGameManager, origin: Vector2, nominal: Vector2, target: Character000Base,
		lane: int, type_: int, tolerance: float, states: int = 1) -> Vector2:
	if not is_instance_valid(game) or game.board == null or nominal.x >= -0.001 \
			or not game.get_tree().has_group(GROUP) or not DetectComponent.matches_homing_target(target,states):
		return Vector2.INF
	var target_rect: Rect2 = DetectComponent.ActiveQuery.bounds(target)
	if not target_rect.has_area():
		return Vector2.INF
	var center: Vector2 = target_rect.get_center()
	var best: float = INF
	var result: Vector2 = Vector2.INF
	var probe := CircleShape2D.new()
	for node: Node in game.get_tree().get_nodes_in_group(GROUP):
		var guard := node as Plant038UmbrellaLeaf
		if not _eligible_guard(game, guard) or (lane >= 0 and guard.lane != lane):
			continue
		var rect: Rect2 = bounds(guard)
		if not rect.has_area() or rect.end.x >= origin.x:
			continue
		var magic: bool = type_ == 8 and guard.has_rule("umbrella_magic")
		var y: float = origin.y if lane >= 0 else clampf(center.y, rect.position.y+1.0, rect.end.y-1.0)
		var proposed := Vector2(rect.end.x-1.0,y)
		if not rect.has_point(proposed) or proposed.distance_to(origin) > Routes.NativeRange \
				or nominal.dot(origin.direction_to(proposed)) < tolerance:
			continue
		var actual: Dictionary = contact(game,origin,proposed,lane)
		if actual.is_empty() or actual.guard != guard:
			continue
		var hit: Vector2 = actual.point
		if not clear_path(game,origin,hit,Global.bullet_registry.obstacle_mask_for_type(type_),lane):
			continue
		var outgoing: Vector2 = hit + Vector2(3.0,0.0)
		if not magic and not _row_accepts(guard.lane,target,lane):
			continue
		if magic:
			var homing_mask: int = Global.bullet_registry.obstacle_mask_for_type(type_) & ~AttackInteraction.LINEAR_PROJECTILE # 魔弹反射后改为追踪。
			if center.x <= outgoing.x or outgoing.distance_to(center) > Routes.NativeRange \
					or not clear_path(game,outgoing,center,homing_mask,-1):
				continue
		else:
			var finish: Vector2 = Routes.end_at(game,outgoing,Vector2.RIGHT,Routes.NativeRange,type_,lane)
			if center.x <= outgoing.x or not Routes.intersects(target,outgoing,finish,probe):
				continue
		var distance: float = origin.distance_squared_to(hit)
		if distance < best:
			best = distance
			result = hit
	return result

## 固定行弹反射后仍保持原生行限制；星弹的原生非锁行模式不变。
static func _row_accepts(row: int, target: Character000Base, lane: int) -> bool:
	return lane < 0 or target is ZB000Base or target.lane == row \
		or (target is Zombie000Base and target.covers_attack_lane(row))

## 后向武器只计算一次真实入射与反射路径，再扫描实际返回行。
static func reflected_target(game: MainGameManager, origin: Vector2, nominal: Vector2,
		lane: int, states: int, type_: int) -> Character000Base:
	if not is_instance_valid(game) or game.board == null or not game.get_tree().has_group(GROUP) \
			or nominal.x > -0.99:
		return null
	var incident: Vector2 = Routes.end_at(game,origin,Vector2.LEFT,Routes.NativeRange,type_,lane)
	var hit: Dictionary = contact(game,origin,incident,lane)
	if hit.is_empty():
		return null
	var guard: Plant038UmbrellaLeaf = hit.guard
	var outgoing: Vector2 = hit.point + Vector2(3.0,0.0)
	var finish: Vector2 = Routes.end_at(game,outgoing,Vector2.RIGHT,Routes.NativeRange,type_,guard.lane)
	var probe := CircleShape2D.new()
	for target: Character000Base in game.plant_target_query.lane_targets(game,guard.lane,outgoing.x,1.0,states,Routes.NativeRange):
		if Routes.intersects(target,outgoing,finish,probe):
			return target
	return null

## 同一弹体仅反弹一次；友方弹按词条保留伤害，敌弹改阵营、清除旧攻击归因。
static func reflect(bullet: Bullet000NormBase, guard: Plant038UmbrellaLeaf, point: Vector2) -> bool:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(bullet) or not bullet.is_physical_projectile() or bullet.umbrella_reflected or not bullet._native_contact_open() \
			or not bullet.is_attack_active() or not _eligible_guard(game, guard) or not game.is_ancestor_of(bullet):
		return false
	var hostile: bool = bullet.bullet_camp == CharacterRegistry.CharacterType.Zombie
	bullet.umbrella_reflected = true
	bullet.global_position = point + Vector2(3.0,0.0)
	var parent := bullet.get_parent() as Node2D
	bullet.direction = parent.global_transform.affine_inverse().basis_xform(Vector2.RIGHT).normalized()
	bullet.body.rotation = bullet.direction.angle()
	bullet.speed *= float(guard.promotion_rules["umbrella_reflect"].speed_multiplier)
	bullet.start_world_position = bullet.global_position
	bullet.start_pos = bullet.position
	bullet.lane = guard.lane
	if hostile:
		bullet._plant_hit_scope = CombatHitScope.for_plant_attack(guard)
		bullet.set_combat_side(bullet._plant_hit_scope.source_faction, true)
		bullet.hit_scope = CombatHitScope.for_cause(CombatHitScope.DeathCause.NORMAL)
		bullet.hit_scope.set_attack_origin(guard)
		bullet.attack_context = null
		bullet.area_2d_attack.set_deferred("collision_mask",513)
		bullet.can_attack_zombie_status = bullet.reflection_zombie_states
		bullet.is_activate_lane = true
	if not hostile:
		var retained: float = float(guard.promotion_rules["umbrella_reflect"].friendly_damage_multiplier) # 友方弹保留50%原伤。
		_scale_damage(bullet, retained)
	if guard.has_rule("umbrella_magic") and (int(bullet.bullet_type) in PEAS or int(bullet.bullet_type)==8):
		var multiplier: float = float(guard.promotion_rules["umbrella_magic"].damage_multiplier)
		_scale_damage(bullet, multiplier)
		if int(bullet.bullet_type) in PEAS:
			# 魔弹只开放三段实际命中，既有命中账本和次数不清零。
			bullet.promotion_hit_factors = PackedFloat32Array(guard.promotion_rules["umbrella_magic"].hit_factors)
			bullet.max_attack_num = bullet.promotion_hit_factors.size()
			bullet.bullet_mode = BulletRegistry.AttackMode.Penetration
			bullet.unique_target_hits = true
		else:
			bullet.umbrella_homing = true
			bullet.is_activate_lane = false
	# 篮球和雪球反射后也走平射路径，只有追踪魔弹仍可越过平射障碍。
	bullet.linear_flight = not bullet.umbrella_homing
	# 保留既有命中账本：反弹不得重置其他同轮子弹共享的命中记录。
	bullet.body.modulate *= Color(1.08,1.26,1.16)
	guard.trigger_guard()
	Visual.emit_at(guard,point,&"reflect")
	if hostile:
		guard.pay_health(float(guard.promotion_rules["umbrella_reflect"].health_cost))
		# 阵营转换必须同步进入现有植物弹体相位登记，不能跨冻结窗口继续执行。
		if is_instance_valid(bullet) and not bullet.is_queued_for_deletion() \
				and is_instance_valid(game) and is_instance_valid(game.battle_phase_policy):
			game.battle_phase_policy.register_projectile(bullet)
	return true

## [param bullet] 为正在反射的真实弹体；[param multiplier] 同步修改直接伤害及溅射缓存。
static func _scale_damage(bullet: Bullet000NormBase, multiplier: float) -> void:
	bullet.scale_projectile_damage(multiplier)

## 魔弹星仅追踪前方仍有真实受击资格的敌人；无目标维持原方向。
static func steer(bullet: Bullet000NormBase) -> void:
	if not bullet.umbrella_homing:
		return
	var frame: int = Engine.get_physics_frames()
	if frame < bullet.umbrella_next_aim_frame:
		return
	bullet.umbrella_next_aim_frame = frame + maxi(1,roundi(Engine.physics_ticks_per_second*0.08))
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(bullet):
		return
	var chosen: Vector2 = Vector2.INF
	var best: float = INF
	for target: Character000Base in game.detect_component_global.field_homing_targets(bullet.can_attack_zombie_status):
		if not DetectComponent.matches_homing_target(target,bullet.can_attack_zombie_status) or bullet._promotion_hit_ids.has(target.get_instance_id()):
			continue
		var point: Node2D = DetectComponent.homing_target_point(target)
		if point == null or point.global_position.x <= bullet.global_position.x:
			continue
		var distance: float = bullet.global_position.distance_squared_to(point.global_position)
		if distance < best:
			best=distance
			chosen=point.global_position
	if chosen.is_finite():
		bullet.direction = bullet.position.direction_to(bullet.get_parent().to_local(chosen))
		bullet.body.rotation = bullet.direction.angle()
