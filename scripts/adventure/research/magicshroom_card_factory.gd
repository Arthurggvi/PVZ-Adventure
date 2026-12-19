## 牌与飞刀复用原生弹体工厂；入树、相位与派生轨道共享同一离手快照。
extends RefCounted

const Rules = preload("res://scripts/adventure/research/magicshroom_rules.gd")
const Param = Bullet000NormBase.E_InitParasAttr
## 牌场景延迟解析，避免场景脚本与工厂预载环。
const CARD_PATH: String = "res://scenes/bullet/magicshroom_card_round.tscn"
## 散射半角；单枚扑克始终沿中央轨道。
const FAN_HALF_ANGLE: float = PI / 12.0

## [param shot] 已冻结出战来源，[param origin] 和 [param heading] 是离手世界坐标。
## [param cards] 每枚具有独立牌面，三枚散射不共享碰撞计数。
static func volley(shot: RepeaterShotContext, origin: Vector2, heading: Vector2, cards: Array[Rules.SuitPayload], entry_y: float) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	for index: int in cards.size():
		var angle: float = lerpf(-FAN_HALF_ANGLE, FAN_HALF_ANGLE, float(index) / float(cards.size()-1)) if cards.size() > 1 else 0.0
		var direction: Vector2 = heading.rotated(angle)
		spawn(shot, origin, direction, cards[index], cards.size() == 1, entry_y if cards.size() == 1 else INF)

## [param shot] 原母弹的战局与伤害快照；[param card] 已冻结子弹的半效及轨道。
static func spawn(shot: RepeaterShotContext, origin: Vector2, heading: Vector2,
		card: Rules.SuitPayload, lane_only: bool, entry_y: float = INF) -> void:
	if shot == null or not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var layer: Node2D = shot.game.bullets
	if not is_instance_valid(layer) or layer.is_queued_for_deletion():
		return
	var scene: PackedScene = load(CARD_PATH)
	var projectile: BulletLinear000Base = scene.instantiate() as BulletLinear000Base
	projectile.call(&"configure_magic_card",card)
	var start: Vector2 = layer.to_local(origin)
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = {
		Param.IsActivateLane: lane_only,
		Param.BulletLane: shot.lane,
		Param.Position: start,
		Param.Direction: (layer.to_local(origin + heading) - start).normalized(),
		Param.CanAttackZombieState: Zombie000Base.E_BeAttackStatusZombie.IsNorm,
		Param.DamageMultiplier: shot.damage_multiplier * card.volley_damage_factor * (Rules.SPLIT_DAMAGE_FACTOR if card.child else 1.0),
		Param.AttackContext: shot.attack_context,
		Param.AttackSource: shot
	}
	projectile.init_bullet(params)
	ProjectileRuntime.attach(layer, projectile)
	if is_instance_valid(projectile) and not projectile.is_queued_for_deletion() and is_finite(entry_y):
		projectile.change_y(entry_y)

## [param parent] 是原始牌面载荷而非母弹实体；母弹退场不影响已承诺的分裂。
static func split(shot: RepeaterShotContext, parent: Rules.SuitPayload, origin: Vector2,
		lane: int, contact_id: int, recipient_id: int) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var count: int = parent.split_count()
	if count == 0:
		return
	var pitch: Vector2 = shot.pitch_at(origin, lane)
	for index: int in count:
		var angle: float = TAU * float(index) / float(count)
		var card: Rules.SuitPayload = parent.split(angle, origin, pitch, contact_id, recipient_id)
		var point: Vector2 = origin + Vector2.from_angle(angle) * pitch * 0.24
		spawn(shot, point, Vector2.from_angle(angle), card, false)
