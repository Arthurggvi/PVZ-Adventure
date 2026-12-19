extends AdventureZombieTierAbility
class_name AdventureZombieCatapultTier

const FactionRules = preload("res://scripts/battle/combat_relations.gd")
const Targets = preload("res://scripts/battle/combat_target_query.gd")
var _car: Zombie023Catapult
var _attack: AttackComponentBulletPultBase
var _damage_scale := 1.0
var _blast := 0
var _aura_dr := 0.0
var _profile: CombatExplosionProfile
## 范围保护的复查周期，单位为游戏秒。
const AURA_INTERVAL := 0.2
## 等阶索敌的复查周期，单位为游戏秒。攻击起手时重新锁定目标。
const TARGET_INTERVAL := 0.075
## 本实例所属战场的调度器。
var _updates: ZombieUpdateScheduler
var _three_lane_volley := false
## 是否拥有移动射击策略；沉默时恢复原生攻击停步。
var _shoot_moving := false
## 三、四阶沿用原生检测形状的横向射程，忽略地形造成的纵向高差。
var _single_lane_range: CollisionShape2D
## 接管策略前的原生回调连接情况，恢复时不制造原本不存在的连接。
var _native_stop_connected := false
## 原本行检测的命中连接是否存在。
var _native_plus_connected := false
## 原本行检测的脱离连接是否存在。
var _native_minus_connected := false
## 已获得本光环减伤的盟友实例 ID，撤销时再查找仍存在的角色。
var _affected: Dictionary[int, bool] = {}

func setup(car: Zombie023Catapult, rule: Dictionary) -> void:
	bind_tier(car)
	_car = car
	_attack = car.attack_component as AttackComponentBulletPultBase
	_damage_scale = float(rule.get("basket_multiplier", 1.0))
	_blast = int(rule.get("blast", 0))
	_aura_dr = float(rule.get("aura_dr", 0.0))
	set_tier_speed(float(rule.get("speed", 1.0)))
	_shoot_moving = bool(rule.get("shoot_moving", false))
	_three_lane_volley = bool(rule.get("volley", false))
	_updates = Global.main_game.zombie_manager.periodic_updates
	_car.signal_character_death.connect(_stop_checks)
	_car.signal_character_be_hypno.connect(_on_faction_changed)
	if _attack != null:
		_attack.signal_bullet_instantiated.connect(_on_projectile)
		var native_stop: Callable = Callable(car.move_component, "update_move_factor").bind(MoveComponent.E_MoveFactor.IsAttack) # 只接管原有停步回调。
		_native_stop_connected = _attack.signal_change_is_attack.is_connected(native_stop)
		var plus: Callable = Callable(_attack, "update_is_attack_factors").bind(true, AttackComponentBase.E_IsAttackFactors.RayEnemy) # 原本行检测的可攻击信号。
		var minus: Callable = Callable(_attack, "update_is_attack_factors").bind(false, AttackComponentBase.E_IsAttackFactors.RayEnemy) # 原本行检测的不可攻击信号。
		_native_plus_connected = _attack.detect_component.signal_can_attack.is_connected(plus)
		_native_minus_connected = _attack.detect_component.signal_not_can_attack.is_connected(minus)
		if _three_lane_volley:
			set_tier_property(_attack, &"shoot_override", _shoot_three_lanes)
			set_tier_property(_attack, &"target_override", _choose_three_lane_primary)
		elif _shoot_moving:
			_single_lane_range = _attack.detect_component.get_node_or_null(^"Area2d/CollisionShape2D") as CollisionShape2D
			set_tier_property(_attack, &"target_override", _choose_single_lane_target)
		_apply_attack_strategy(tier_enabled())
	if _blast > 0:
		_profile = AdventureZombieTierExplosionGeometry.small_radius(car, 1)
	if _aura_dr > 0.0:
		_refresh_aura()
	_start_checks()

func _on_projectile(bullet: Bullet000Base) -> void:
	if not tier_can_trigger():
		return
	var ball: Bullet000NormBase = bullet as Bullet000NormBase
	if ball == null:
		return
	ball.attack_value = maxi(0, roundi(float(ball.attack_value) * _damage_scale))
	if _blast > 0:
		var game: MainGameManager = Global.main_game
		ball.impact_resolved.connect(_on_projectile_impact.bind(ball, _blast, _profile,
			weakref(game), game.curr_game_round, AdventureSession.get_active_phase(game.game_para)))

## Released payload owns its impact metadata, even after the shooter leaves the battle.
static func _on_projectile_impact(target: Character000Base, location: Vector2,
		projectile: Bullet000NormBase, damage: int, profile: CombatExplosionProfile,
		battle: WeakRef, round_id: int, phase: StagePhaseDefinition) -> void:
	var game: MainGameManager = battle.get_ref() as MainGameManager
	if not battle_context_active(game, round_id, phase) or not is_instance_valid(projectile):
		return
	if not is_instance_valid(target) or not projectile._faction_allows_target(target):
		return
	var side: bool = projectile.combat_side() == FactionRules.Side.FRIENDLY
	var source_id: int = projectile._plant_hit_scope.attacker_id if projectile._plant_hit_scope != null else 0
	_resolve_ball_burst.call_deferred(battle, round_id, phase, location, projectile.lane,
		source_id, side, damage, profile, projectile._plant_hit_scope)

static func _resolve_ball_burst(battle: WeakRef, round_id: int, phase: StagePhaseDefinition,
		location: Vector2, lane: int, source_id: int, side: bool, damage: int,
		profile: CombatExplosionProfile, released: CombatHitScope) -> void:
	var game: MainGameManager = battle.get_ref() as MainGameManager
	if battle_context_active(game, round_id, phase):
		CombatExplosion.detonate(game, location, lane, source_id, side, damage, profile, false, released)


## Three distinct targeted projectiles, not one projectile repeated three times.
## Target lanes are the field's top, middle and bottom rows.
func _choose_three_lane_primary() -> Character000Base:
	if not is_instance_valid(Global.main_game):
		return null
	var board: BoardRuntime = Global.main_game.board
	if board == null or board.extent.x == 0:
		return null
	for lane: int in [0, board.extent.x >> 1, board.extent.x - 1]:
		var target: Character000Base = _choose_opponent_in_lane(lane, board)
		if is_instance_valid(target):
			return target
	return null

## 查找本车前方、实际同行且可被篮球命中的植物。没有植物候选时保留原生检测目标。
func _choose_single_lane_target() -> Character000Base:
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or game.board == null \
			or not is_instance_valid(_single_lane_range) or _single_lane_range.shape == null:
		return _attack.choose_detected_pult_target()
	var reach: Rect2 = _single_lane_range.global_transform * _single_lane_range.shape.get_rect()
	return _choose_lane_target(_car.lane, reach.position.x, reach.end.x)

## 将等阶索敌结果交给原生冷却。移动单发已起手时允许动画完成这次出手。
func _update_attack_target() -> void:
	if not is_instance_valid(_attack) or not tier_can_trigger():
		return
	var has_target: bool = _car.is_attack_pos and is_instance_valid(_attack._choose_pult_target()) # 与冷却结束时使用同一选敌入口。
	if not has_target and not _three_lane_volley and _attack.is_attack_res:
		# 丢失最后一株植物时，保留已请求或正在播放的投篮，仍由动画方法轨发球。
		if _attack.attack_animation_busy() or (_attack.animation_tree.get(_attack.attack_para)
				== AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE):
			return
	var factor := AttackComponentBase.E_IsAttackFactors.RayEnemy # 只更新目标许可，入场与弹药条件仍由车身控制。
	if has_target != _attack.is_attack_factors[factor]:
		_attack.update_is_attack_factors(has_target, factor)

func _shoot_three_lanes() -> void:
	if not tier_can_trigger():
		return
	if _attack == null or not is_instance_valid(Global.main_game):
		return
	var board: BoardRuntime = Global.main_game.board
	if board == null or board.extent.x == 0:
		return
	var lanes: Array[int] = [0, board.extent.x >> 1, board.extent.x - 1]
	var release_revision: int = _car.faction_revision
	var used: Dictionary[int, bool] = {}
	for lane: int in lanes:
		if not is_instance_valid(_car) or _car.faction_revision != release_revision:
			break
		if used.has(lane):
			continue
		used[lane] = true
		var target: Character000Base = _choose_opponent_in_lane(lane, board)
		if target == null or _car.curr_num_shoot_bullet >= _car.MaxNumBullet:
			continue
		# One ammo/animation-state update per actual basketball. Three-lane
		# volleys cannot bypass the finite stock of the original vehicle.
		var marker: Marker2D = _attack.markers_2d_bullet[0]
		var spawn_at: Vector2 = marker.global_position
		var source_row: int = clampi(_car.lane, 0, board.extent.x - 1)
		var zombie_rows: Array[ZombieRow] = Global.main_game.zombie_manager.all_zombie_rows # 物理出生行与有无植物格无关。
		var dy: float = zombie_rows[lane].zombie_create_position.global_position.y - zombie_rows[source_row].zombie_create_position.global_position.y
		spawn_at.y += dy
		var direction: Vector2 = _attack.detect_component.ray_area_direction[0]
		var args: Dictionary = _attack.get_bullet_paras(spawn_at, direction)
		args[Bullet000NormBase.E_InitParasAttr.Position] = _attack.bullets.to_local(spawn_at)
		args[Bullet000NormBase.E_InitParasAttr.BulletLane] = lane
		args[Bullet000NormBase.E_InitParasAttr.Enemy] = target
		args[Bullet000NormBase.E_InitParasAttr.EnemyGloPos] = target.hurt_box_component.global_position
		_attack.signal_shoot_bullet.emit()
		var bullet: Bullet000NormBase = Global.bullet_registry.get_bullet_scenes(
				_attack.attack_bullet_type).instantiate() as Bullet000NormBase
		_attack.signal_bullet_instantiated.emit(bullet)
		bullet.init_bullet(args)
		ProjectileRuntime.attach(_attack.bullets, bullet)
	_attack.play_throw_sfx()

func _choose_opponent_in_lane(lane: int, _board: BoardRuntime) -> Character000Base:
	return _choose_lane_target(lane, -INF, INF)

func _choose_lane_target(lane: int, minimum: float, maximum: float) -> Character000Base:
	var game: MainGameManager = Global.main_game
	var best: Character000Base
	var direction: int = _car.direction_x_root
	for target: Character000Base in Targets.in_row(game, lane, _car.combat_faction(), _car.get_instance_id(),
			true, _attack.can_attack_plant_status, _attack.can_attack_zombie_status):
		if target is Plant000Base and target.is_cold_frozen():
			continue
		var x: float = target.hurt_box_component.global_position.x
		if x < minimum or x > maximum or (x - _car.global_position.x) * direction > 0.0:
			continue
		if best == null or (x - best.hurt_box_component.global_position.x) * direction < 0.0:
			best = target
	return best

## 注册启用的邻域及索敌资格检查。
func _start_checks() -> void:
	if not is_instance_valid(_updates) or not tier_can_trigger():
		return
	if _aura_dr > 0.0:
		_updates.schedule(_refresh_aura, AURA_INTERVAL)
	if _shoot_moving or _three_lane_volley:
		_updates.schedule(_update_attack_target, TARGET_INTERVAL)

## 死亡、沉默或离树时注销检查并撤销仍在生效的减伤。
func _stop_checks() -> void:
	if is_instance_valid(_updates):
		_updates.cancel(_refresh_aura)
		_updates.cancel(_update_attack_target)
	_clear_aura()

## 刷新范围内的减伤来源，光环失效时撤销已有来源。
func _refresh_aura() -> void:
	if _aura_dr <= 0.0 or not tier_can_trigger():
		_clear_aura()
		return
	var manager: ZombieManager = Global.main_game.zombie_manager # 此时已核对战场归属。
	var width: float = manager.main_game.board.cell_width_at(_car.global_position, _car.lane) # 当前地点格宽。
	if width <= 0.0:
		_clear_aura()
		return
	var next: Dictionary[int, bool] = {} # 本次仍处于保护范围内的盟友实例 ID。
	for ally: Zombie000Base in AdventureZombieTierNeighbors.nearby_allies(manager, _car, width, 1): # 本次查询到的存活盟友。
		var ally_id: int = ally.get_instance_id() # 同一盟友只在进入范围时写入来源。
		next[ally_id] = true
		if not _affected.has(ally_id):
			ally.signal_character_be_hypno.connect(_on_aura_target_changed.bind(ally_id))
			ally.hp_component.damage_reduction.set_source(get_instance_id(), _aura_dr)
	for ally_id: int in _affected: # 离开范围或已退场的旧目标。
		if not next.has(ally_id):
			_remove_aura_source(ally_id)
	_affected = next

## 撤销本投石车施加的全部减伤来源，并清空目标记录。
func _clear_aura() -> void:
	for ally_id: int in _affected: # 仍登记着本光环减伤的目标 ID。
		_remove_aura_source(ally_id)
	_affected.clear()


## 撤销 [param ally_id] 对应盟友的本光环减伤，允许盟友或生命组件已经释放。
func _remove_aura_source(ally_id: int) -> void:
	var ally: Zombie000Base = instance_from_id(ally_id) as Zombie000Base # 已释放的盟友无法再按 ID 找到。
	if is_instance_valid(ally) and is_instance_valid(ally.hp_component):
		var callback: Callable = _on_aura_target_changed.bind(ally_id)
		if ally.signal_character_be_hypno.is_connected(callback):
			ally.signal_character_be_hypno.disconnect(callback)
		ally.hp_component.damage_reduction.set_source(get_instance_id(), 0.0)

func _on_aura_target_changed(ally_id: int) -> void:
	_remove_aura_source(ally_id)
	_affected.erase(ally_id)


## [param active] 撤销或恢复主动策略与光环；原生单行攻击继续，冷却与弹药保持进度。
func _tier_state_changed(active: bool) -> void:
	_apply_attack_strategy(active)
	if active:
		_refresh_aura()
		_start_checks()
	else:
		_stop_checks()


## 按 [param active] 切换本能力拥有的连接，不删除或重建攻击组件。
func _apply_attack_strategy(active: bool) -> void:
	if not is_instance_valid(_attack) or not is_instance_valid(_car):
		return
	if _shoot_moving:
		var native_stop: Callable = Callable(_car.move_component, "update_move_factor").bind(MoveComponent.E_MoveFactor.IsAttack) # 与原生绑定完全相同，防重复连接。
		_set_connection(_attack.signal_change_is_attack, native_stop, _native_stop_connected and not active)
		_car.move_component.update_move_factor(false if active else _attack.is_attack_res, MoveComponent.E_MoveFactor.IsAttack)
	if not (_shoot_moving or _three_lane_volley):
		return
	var plus: Callable = Callable(_attack, "update_is_attack_factors").bind(true, AttackComponentBase.E_IsAttackFactors.RayEnemy) # 恢复原有本行检测。
	var minus: Callable = Callable(_attack, "update_is_attack_factors").bind(false, AttackComponentBase.E_IsAttackFactors.RayEnemy) # 只改本能力接管的两个回调。
	_set_connection(_attack.detect_component.signal_can_attack, plus, _native_plus_connected and not active)
	_set_connection(_attack.detect_component.signal_not_can_attack, minus, _native_minus_connected and not active)
	if active:
		_update_attack_target()
	else:
		_attack.detect_component.judge_is_have_enemy()
		_attack.last_target_enemy = _attack._choose_pult_target()
		if is_instance_valid(_attack.last_target_enemy):
			_attack.last_target_enemy_global_pos = _attack.last_target_enemy.hurt_box_component.global_position


## [param source] 仅对 [param callback] 按 [param connected] 调整连接，重复切换无副作用。
func _set_connection(source: Signal, callback: Callable, connected: bool) -> void:
	if connected and not source.is_connected(callback):
		source.connect(callback)
	elif not connected and source.is_connected(callback):
		source.disconnect(callback)

func _exit_tree() -> void:
	if is_instance_valid(_car) and _car.is_changing_lane:
		return
	_stop_checks()

func _on_faction_changed() -> void:
	_clear_aura()
	if tier_enabled():
		_refresh_aura()
		_update_attack_target()
