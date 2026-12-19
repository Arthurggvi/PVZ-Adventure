## 学校普通直射集中后端：批次核对租约，按局部能力回退，不改变逐发伤害。
extends Node
const Index = preload("res://scripts/adventure/abandoned_school/phase_pea_index.gd")
const Art = preload("res://scripts/adventure/abandoned_school/phase_pea_art.gd")
const Impacts = preload("res://scripts/fx/bullet_effect/pea_impact_pool.gd")
const Compatibility = preload("res://scripts/adventure/abandoned_school/phase_pea_compatibility.gd")
const Flight = preload("res://scripts/adventure/abandoned_school/phase_pea_flight.gd")
const Resolver = preload("res://scripts/adventure/abandoned_school/phase_pea_hit_resolver.gd")
const ImpactSnapshot = preload("res://scripts/bullet/three_pea_impact_snapshot.gd")
const Param = Bullet000NormBase.E_InitParasAttr
const PEA_PATH: String = "res://scenes/bullet/bullet_001_pea.tscn"

## 本场可选择观察数据弹的唯一层，脱离测试容器仍可独立执行。
var _projectile_layer: ProjectileRuntime
var _game: MainGameManager
var _lease: PhaseBattleLease
var _rows: Array[Array] = []
var _index := Index.new()
var _compatibility := Compatibility.new()
var _resolver := Resolver.new()
var _art: Art
var _impacts: Impacts
var _speed: float
var _base_damage: int
var _max_distance: float
var _enabled: bool = true
var _compatible: bool = false
var _count: int = 0
var _native_budget_count: int = 0
var _sample_step: int = 0
var _world: Transform2D
var _world_dirty: bool = false
var _callback_happened: bool = false
var admitted: int = 0
var hit_count: int = 0
var fallback_count: int = 0
var peak_fallback_step: int = 0
var geometry_refreshes: int = 0

func configure(game: MainGameManager, lease: PhaseBattleLease) -> void:
	_game = game
	_lease = lease
	lease.invalidated.connect(clear)
	var sample := (load(PEA_PATH) as PackedScene).instantiate() as BulletLinear000Base
	_speed = sample.speed
	_base_damage = sample.attack_value
	_max_distance = sample.max_distance
	var collision := sample.get_node("Area2DAttack/CollisionShape2D") as CollisionShape2D
	var pose: Transform2D = (collision.get_parent() as Area2D).transform * collision.transform
	_index.configure(collision.shape, pose)
	_compatibility.configure(game, collision.shape, pose)
	var body := sample.get_node("Body/BulletBody") as Sprite2D
	var shadow := sample.get_node("BulletShadow") as Sprite2D
	_art = Art.new()
	_art.name = &"SchoolPeaBatches"
	_art.configure(body, shadow, body.transform)
	_impacts = Impacts.new()
	_impacts.name = &"SchoolPeaImpacts"
	var container := game.get_node("%Bullets") as Node2D
	_projectile_layer = container as ProjectileRuntime
	if _projectile_layer != null:
		_projectile_layer.register_data_source(_append_visible)
	container.add_child.call_deferred(_art)
	container.add_child.call_deferred(_impacts)
	sample.free()

func count() -> int:
	return _count
func native_budget_count() -> int:
	return _native_budget_count
func set_exposure_material(value: ShaderMaterial) -> void:
	_art.set_exposure_material(value)
func set_frozen(value: bool) -> void:
	_art.set_frozen(value, _rows)

## 只接受已知只读门禁；有未知逐弹回调或特殊词条的弹药继续原生执行。
func admit(payload: PhaseAttackPayload, lease_guard: Callable = Callable()) -> bool:
	if not _compatible or payload.scene.resource_path != PEA_PATH or payload.aim != PhaseAttackPayload.Aim.FIXED:
		return false
	var p: Dictionary = payload.parameters
	var direction: Vector2 = p.get(Param.Direction, Vector2.RIGHT)
	var lane: int = p.get(Param.BulletLane, -1)
	var impact: Callable = p.get(Param.ImpactEffect, Callable())
	var guard: Callable = p.get(Param.AttackValidity, Callable())
	var distance: float = float(p.get(Param.NativeMaxDistance, _max_distance))
	if lane < 0 or lane >= _game.board.lanes.size() or not bool(p.get(Param.IsActivateLane, true)) or absf(direction.y) > 0.00001 or absf(absf(direction.x) - 1.0) > 0.00001:
		return false
	if (impact.is_valid() and not ImpactSnapshot.is_impact(impact)) or p.get(Param.PlantHitScope) != null or not is_finite(distance) or distance <= 0.0:
		return false
	if guard.is_valid() and guard != lease_guard and not ImpactSnapshot.is_guard(guard) and not (guard.get_object() is RepeaterShotContext and guard.get_method() == &"is_active"):
		return false
	var source: RepeaterShotContext = p.get(Param.AttackSource) as RepeaterShotContext # 只接收无附加回调的内建冻结来源。
	var context: PlantAttackContext = p.get(Param.AttackContext) as PlantAttackContext # 派生词条可在资格查询中同步修改实体。
	if source != null and (source.get_script() != RepeaterShotContext or (guard.is_valid() and guard != lease_guard) \
			or (context != null and context.get_script() != PlantAttackContext)):
		return false
	var origin: Vector2 = _world * p[Param.Position]
	var heading: Vector2 = _world.basis_xform(direction).normalized()
	# 已知全程存在交互时从出膛走原生，避免密集飞行群到同一个区域再集体实例化。
	var endpoint: Vector2=origin+heading*distance
	if is_finite(payload.entry_y):
		endpoint.y=payload.entry_y
	if _compatibility.requires_native(lane, origin, endpoint):
		return false
	var shot := Flight.new()
	shot.configure(payload, _world, _base_damage, distance, lease_guard)
	shot.native_budget = bool(p.get(Param.NativeReleaseBudget, false)) or is_finite(payload.entry_y) or ImpactSnapshot.is_guard(guard) or impact.is_valid()
	if shot.native_budget:
		_native_budget_count += 1
	while _rows.size() <= lane:
		_rows.append([])
	_rows[lane].append(shot)
	_count += 1
	admitted += 1
	_art.request_flights(_rows)
	return true

## 批次中只有真实同步回调才可能使租约或几何失效。
func advance(delta: float) -> void:
	var ticket: int = _lease.generation
	if not _lease.is_active(ticket):
		return
	_compatible = _enabled and Compatibility.allows(_game)
	_art.advance_fade(delta)
	if not _compatible:
		_restore_global(ticket)
		return
	_world = _game.bullets.global_transform
	_compatibility.refresh()
	if _count == 0:
		return
	_refresh_index()
	_sample_step += 1
	var fallback_before: int = fallback_count
	for row: Array in _rows:
		var write: int = 0
		for i: int in range(row.size()):
			if _world_dirty:
				_world = _game.bullets.global_transform
				_compatibility.refresh()
				_refresh_index()
			_callback_happened = false
			var shot: Flight = row[i]
			var survives: bool = _advance_one(shot, delta)
			if _callback_happened and not _lease.is_active(ticket):
				return # 同步认领结算可能已清空旧数组。
			if survives:
				row[write] = shot
				write += 1
			else:
				_retire(shot)
				_count -= 1
				if shot.native_budget:
					_native_budget_count -= 1
		row.resize(write)
	peak_fallback_step = maxi(peak_fallback_step, fallback_count - fallback_before)
	_art.request_flights(_rows)

func _refresh_index() -> void:
	_index.set_world_basis(_world)
	_index.rebuild(_game.zombie_manager)
	_resolver.audit.reset()
	_world_dirty = false
	geometry_refreshes += 1

func _advance_one(shot: Flight, delta: float) -> bool:
	if not shot.active():
		return false
	var point: Vector2 = _world * shot.position
	var next: Vector2=shot.next_position(delta,_speed,_world)
	var end: Vector2=_world*next
	if _compatibility.has_local_interactions():
		var ahead: Vector2 = end + _world.basis_xform(shot.direction).normalized() * Compatibility.HANDOFF_MARGIN
		if _compatibility.requires_native(shot.lane, point, ahead):
			_restore(shot)
			return false
	var target_id: int = _index.query(point, shot.lane, shot.states)
	if target_id < 0:
		_restore(shot)
		return false
	if target_id > 0:
		var target := instance_from_id(target_id) as Zombie000Base
		if is_instance_valid(target):
			_callback_happened = true
			_retire(shot) # 溅射或击杀回调可能同步查询当前战场。
			_world_dirty = not _resolver.resolve(shot, target, point, _game, _impacts)
			hit_count += 1
			return false
	shot.commit_position(next,delta)
	if end.distance_squared_to(shot.origin) > shot.max_distance_squared:
		return false
	if _sample_step % 2 == 0:
		shot.sample()
	return true

func _restore(shot: Flight) -> void:
	var bullet := shot.payload.scene.instantiate() as BulletLinear000Base
	var params: Dictionary = shot.payload.parameters.duplicate()
	params[Param.Position] = shot.position
	bullet.init_bullet(params)
	bullet.max_distance = shot.max_distance
	bullet.school_merge_plain_pea_splats = true
	ProjectileRuntime.inherit_identity(shot, bullet)
	_retire(shot)
	ProjectileRuntime.attach(_game.bullets, bullet)
	bullet.start_world_position = shot.origin
	bullet.start_pos = shot.start_local
	if shot.entry_elapsed>=0.0:
		bullet.restore_y_transition(Vector3(shot.entry_start,shot.entry_end,shot.entry_elapsed))
	fallback_count += 1
	_callback_happened = true
	_world_dirty = true

## 仅全局特殊模式意外变化时保留安全逃生路径；火炬等动态局部对象不再调用它。
func _restore_global(ticket: int) -> void:
	for row: Array in _rows:
		for shot: Flight in row:
			_restore(shot)
			if not _lease.is_active(ticket):
				return
	clear()

## [param output] 追加显示中的真实弹体，[param limit] 是本次界面允许展示的总数。
func _append_visible(output: Array[ProjectileRuntime.Handle], limit: int) -> void:
	for row: Array in _rows: # 行内按原出膛顺序，压缩期间跳过重复槽位。
		for shot: Flight in row:
			if not shot.retired:
				var handle := ProjectileRuntime.track(_projectile_layer, shot) # 只在绘制者主动采样时分配。
				if not output.has(handle):
					output.append(handle)
					if output.size() >= limit:
						return

## 收走 [param shot] 的观察身份，幂等以兼容同步结束整局。
func _retire(shot: Flight) -> void:
	if not shot.retired:
		shot.retired = true
		ProjectileRuntime.retire_data(shot)

func _exit_tree() -> void:
	if is_instance_valid(_projectile_layer):
		_projectile_layer.unregister_data_source(_append_visible)
	clear()

func clear() -> void:
	for row: Array in _rows: # 租约撤销后不保留任何可见身份。
		for shot: Flight in row:
			_retire(shot)
	_rows.clear()
	_count = 0
	_native_budget_count = 0
	_world_dirty = false
	if is_instance_valid(_art):
		_art.clear()
