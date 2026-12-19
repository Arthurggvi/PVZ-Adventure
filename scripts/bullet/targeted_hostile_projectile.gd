## 定点敌方直射弹：来程锁定、反射及返程共用正式弹体与命中事务。
extends BulletLinear000Base

const Routes = preload("res://scripts/battle/plant_projectile_routes.gd")
const Reflect = preload("res://scripts/adventure/research/umbrella_reflection.gd")

var _lease: PhaseBattleLease
var _ticket: int
var _target: WeakRef
var _destination: Vector2
var _remaining: float
@onready var _probe: CircleShape2D = $Area2DAttack/CollisionShape2D.shape

## 锁定本发原始命中对象及落点；反射成功后释放旧攻击对象。
func configure(game: MainGameManager, shooter: Zombie000Base, target: Character000Base,
		origin: Vector2, destination: Vector2, seconds: float, damage: int) -> bool:
	if is_inside_tree() or not is_instance_valid(game) or not is_instance_valid(shooter) \
			or not FactionRules.can_target(shooter, target) or not game.is_ancestor_of(shooter) \
			or not game.is_ancestor_of(target) or not origin.is_finite() or not destination.is_finite() \
			or seconds <= 0.0:
		return false
	var layer := game.bullets as ProjectileRuntime
	if layer == null:
		return false
	_lease = layer.current_battle_lease()
	if _lease == null:
		return false
	_ticket = _lease.generation
	if not _lease.is_active(_ticket):
		return false
	_target = weakref(target)
	_destination = destination
	_remaining = seconds
	var local_origin: Vector2 = layer.to_local(origin)
	var local_destination: Vector2 = layer.to_local(destination)
	speed = local_origin.distance_to(local_destination) / seconds
	attack_value = damage
	allow_rear_armor_bypass = false
	init_bullet({
		E_InitParasAttr.Position: local_origin,
		E_InitParasAttr.Direction: local_origin.direction_to(local_destination),
		E_InitParasAttr.BulletLane: target.lane,
		E_InitParasAttr.IsActivateLane: false,
		E_InitParasAttr.CanAttackZombieState: reflection_zombie_states,
		E_InitParasAttr.PlantHitScope: CombatHitScope.for_plant_attack(shooter),
	})
	return true

func is_attack_active() -> bool:
	return _lease != null and _lease.is_active(_ticket) and super()

## 定点来程保留原武器锁定语义；返程使用唯一的连续扫掠命中入口。
func _on_area_2d_attack_area_entered(_area: Area2D) -> void:
	pass

func translate_with_board(displacement: Vector2) -> void:
	super(displacement)
	_destination += displacement

## 不启用壳层重定向，保留原机枪选定的具体植物。
func get_first_be_hit_plant_in_cell(plant: Plant000Base) -> Plant000Base:
	return plant

func _physics_process(delta: float) -> void:
	if is_queued_for_deletion() or not is_attack_active():
		_finish_projectile(ExitCause.RANGE)
		return
	if phase_suspended or delta <= 0.0:
		return
	if umbrella_reflected:
		_advance_return(delta)
		return
	var start: Vector2 = global_position
	var finish: Vector2 = start.lerp(_destination, clampf(delta / _remaining, 0.0, 1.0))
	var game: MainGameManager = Global.main_game
	# 跨行扫射使用真实世界线段，不按发射行或落点行过滤。
	var endpoint: Vector2 = Routes.end_at(game, start, start.direction_to(finish),
		start.distance_to(finish), int(bullet_type), -1, false)
	var hit: Dictionary = Reflect.contact(game, start, endpoint, -1, _probe.radius) if combat_side() == FactionRules.Side.HOSTILE else {}
	if not hit.is_empty() and Reflect.reflect(self, hit.guard, hit.point):
		_target = null
		return
	if not endpoint.is_equal_approx(finish):
		finish_at_board_projectile_obstacle(endpoint)
		return
	global_position = finish
	_remaining = maxf(0.0, _remaining - delta)
	if _remaining > 0.0:
		return
	var target := _target.get_ref() as Character000Base
	# Release scope owns the side; an already launched shot does not change with its emitter.
	if is_instance_valid(target) and _can_attack_character(target, false) \
			and game.is_ancestor_of(target):
		attack_once(target)
	else:
		_finish_projectile(ExitCause.RANGE)

## 高速返程弹不能依赖离散 Area entered；以实际形状连续扫掠，地形先截断。
func _advance_return(delta: float) -> void:
	var game: MainGameManager = Global.main_game
	var start: Vector2 = global_position
	var finish: Vector2 = (get_parent() as Node2D).to_global(position + direction * speed * delta)
	var distance: float = start.distance_to(finish)
	var reach: float = minf(distance, maxf(0.0, max_distance - start.distance_to(start_world_position)))
	if reach <= 0.0:
		_finish_projectile(ExitCause.RANGE)
		return
	var endpoint: Vector2 = Routes.end_at(game, start, Vector2.RIGHT, reach, int(bullet_type), lane, false)
	var hit: Dictionary = Routes.first_lane_contact(game, start, endpoint, lane, can_attack_zombie_status, _probe)
	if not hit.is_empty() and _can_attack_character(hit.target):
		global_position = hit.point
		attack_once(hit.target)
		return
	global_position = endpoint
	if not endpoint.is_equal_approx(start + Vector2.RIGHT * reach):
		finish_at_board_projectile_obstacle(endpoint)
	elif reach < distance or global_position.distance_squared_to(start_world_position) >= max_distance * max_distance:
		_finish_projectile(ExitCause.RANGE)
