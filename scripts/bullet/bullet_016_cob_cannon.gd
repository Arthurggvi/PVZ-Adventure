## 加农炮的实际升空、空中转移和落地使用统一地形几何；原生抛射不再接受过火。
extends Bullet000Base
class_name Bullet016CobCannon

## 保留原版升空、转移、预警和下降的总时长及高度。
const ASCEND_TIME: float = 0.8
const TRANSIT_TIME: float = 1.0
const WAIT_TIME: float = 1.0
const DESCEND_TIME: float = 1.0
const FLIGHT_HEIGHT: float = 1000.0
enum Flight { ASCEND, TRANSIT, WAIT, DESCEND, IMPACT }

## 手动或洛基冻结的落点、原战局与原攻击上下文。
var target_global_pos: Vector2
## 单炮弹独享的执行阶段、时间和发射世界锚点。
var _game: MainGameManager
var _flight: Flight = Flight.ASCEND
var _elapsed: float = 0.0
var _origin: Vector2
@onready var bomb_component: BombComponentNorm = %BombComponent
@onready var area_2d_bomb: Area2D = $BombComponent/Area2DBomb
var _bomb_origin: Vector2
var _shadow_alpha: float
var _shadow_scale: Vector2

## [param curr_target_global_pos] 为实际落点，[param damage_factor] 为已冻结的原出战倍率。
func init_cannon(curr_target_global_pos: Vector2, damage_factor: float = 1.0) -> void:
	target_global_pos = curr_target_global_pos
	morph_source_multiplier = damage_factor # 炮弹原生爆炸数值不从普通弹攻值推导。
	var bomb: BombComponentBase = get_node_or_null(^"BombComponent") as BombComponentBase
	if bomb != null:
		bomb.projectile_damage_multiplier = damage_factor
	z_index = 4000

## 原生发射冻结同一战斗身份，不延长来源植物生命周期。
func configure_source(source: RepeaterShotContext) -> void:
	if source != null:
		attack_validity = source.is_active
		attack_context = source.attack_context
		lane = source.lane

func _ready() -> void:
	_game = Global.main_game
	if not is_instance_valid(_game) or not _game.is_ancestor_of(self):
		queue_free()
		return
	_origin = global_position
	_bomb_origin = area_2d_bomb.position
	_shadow_alpha = bullet_shadow.modulate.a
	_shadow_scale = bullet_shadow.scale
	bullet_shadow.visible = false
	if torchwood_infusion != null:
		show_torchwood_infusion()
	elif torchwood_base_boosted:
		body.modulate *= Color(1.2, 0.85, 0.58)
	request_torchwood_heat()

## 只有实际战斗执行秒数推进炮弹；冻结不等于失效。
func _physics_process(delta: float) -> void:
	if is_queued_for_deletion() or not is_instance_valid(_game) or _game != Global.main_game \
			or not _game.is_ancestor_of(self) or not is_attack_active():
		queue_free()
		return
	if not BattlePhasePolicy.execution_open(_game):
		return
	if _flight == Flight.IMPACT:
		body.hide()
		bomb_component.bomb_once() # 落点已经经过一次物理同步。
		projectile_exited.emit(ExitCause.IMPACT, global_position)
		queue_free()
		return
	var duration: float = [ASCEND_TIME, TRANSIT_TIME, WAIT_TIME, DESCEND_TIME][_flight]
	_elapsed = minf(duration, _elapsed + delta)
	var progress: float = _elapsed / duration
	match _flight:
		Flight.ASCEND:
			if _advance_body(_origin.lerp(_origin + Vector2(0.0, -FLIGHT_HEIGHT), progress)):
				return
		Flight.TRANSIT:
			if _advance_body(_origin.lerp(target_global_pos, progress) + Vector2(0.0, -FLIGHT_HEIGHT)):
				return
		Flight.WAIT:
			pass
		Flight.DESCEND:
			if _advance_body(target_global_pos + Vector2(0.0, -FLIGHT_HEIGHT * (1.0 - progress))):
				return
			bullet_shadow.modulate.a = lerpf(_shadow_alpha, 1.5, minf(1.0, _elapsed / 0.8))
			bullet_shadow.scale = _shadow_scale.lerp(Vector2(3.5, 3.0), progress)
	if _elapsed < duration:
		return
	_elapsed = 0.0
	match _flight:
		Flight.ASCEND:
			_flight = Flight.TRANSIT
		Flight.TRANSIT:
			global_position = target_global_pos
			body.position = Vector2(0.0, -FLIGHT_HEIGHT)
			bullet_shadow.visible = true
			_flight = Flight.WAIT
		Flight.WAIT:
			body.rotation_degrees = 90
			_flight = Flight.DESCEND
		Flight.DESCEND:
			_prepare_impact(target_global_pos, false)

## 炮弹飞行属于投掷载荷；洛基已冻结的过火倍率不被撤销。
func can_receive_native_torchwood() -> bool:
	return false

## [param finish] 为真实炮弹世界终点；环境和落点均以同一轨迹为准。
func _advance_body(finish: Vector2) -> bool:
	var start: Vector2 = body.global_position
	var obstacle: Vector2 = AttackPath.first_contact(_game, start, finish, -1, obstacle_mask())
	var end: Vector2 = obstacle if obstacle.is_finite() else finish
	if obstacle.is_finite():
		body.global_position = obstacle
		var fixed: Vector2 = _game.board.first_attack_obstacle(start, end, obstacle_mask())
		if _flight == Flight.DESCEND and not fixed.is_finite():
			_prepare_impact(obstacle, true) # 实体坡面成为新的真实落点，不穿透地形。
		else:
			_game.board.notify_projectile_obstacle_contact(obstacle, obstacle_mask())
			queue_free()
		return true
	body.global_position = end
	return false

## [param point] 为实际落点；[param terrain_hit] 的落点本身已包含真实坡面高度。
func _prepare_impact(point: Vector2, terrain_hit: bool) -> void:
	global_position = point
	body.position = Vector2.ZERO
	area_2d_bomb.position = _bomb_origin
	if not terrain_hit and is_instance_valid(_game.main_game_slope):
		area_2d_bomb.position.y -= _game.main_game_slope.get_all_slope_y(point.x)
	_flight = Flight.IMPACT
