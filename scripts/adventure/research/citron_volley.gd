## 整轮发射与相位延迟执行使用同一冻结任务；三枚弹各自独立结算。
extends RefCounted

const Deferred = preload("res://scripts/battle/phase_deferred_call.gd")
const Effects = preload("res://scripts/adventure/research/citron_battle_effects.gd")
const Param = Bullet000NormBase.E_InitParasAttr
const STATES: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm | Zombie000Base.E_BeAttackStatusZombie.IsJump | Zombie000Base.E_BeAttackStatusZombie.IsSky


static func capture(battle: RepeaterShotContext, origin: Vector2, forward: Vector2, entry_y: float, scene: PackedScene, rules: Dictionary) -> PhaseCombatTask:
	var rule: Dictionary = rules.get("citron_triple_volley", {})
	return Deferred.capture(launch.bind(battle, origin, forward, entry_y, scene, rules), int(rule.get("count", 1)))


static func launch(battle: RepeaterShotContext, origin: Vector2, forward: Vector2, entry_y: float, scene: PackedScene, rules: Dictionary) -> void:
	if not battle.is_active() or not BattlePhasePolicy.execution_open(battle.game):
		return
	var layer: Node2D = battle.game.bullets
	if not is_instance_valid(layer) or layer.is_queued_for_deletion():
		return
	var source := Effects.Source.new()
	source.battle = battle
	source.rules = rules
	source.runtime = Effects.obtain(battle)
	var fan: Dictionary = rules.get("citron_triple_volley", {})
	var count: int = int(fan.get("count", 1))
	source.runtime.present_release(source,origin,forward,count)
	var half_angle: float = deg_to_rad(float(fan.get("half_angle", 0.0)))
	for index: int in range(count):
		var angle: float = 0.0 if count == 1 else lerpf(-half_angle, half_angle, float(index) / (count - 1))
		var heading: Vector2 = forward.rotated(angle)
		var start: Vector2 = layer.to_local(origin)
		var projectile: BulletLinear000Base = scene.instantiate() as BulletLinear000Base
		var primary := Effects.Primary.new()
		primary.source = source
		primary.forward = forward
		projectile.call(&"configure_citron", primary)
		projectile.init_bullet({
			Param.BulletLane: battle.lane,
			Param.Position: start,
			Param.Direction: (layer.to_local(origin + heading) - start).normalized(),
			Param.CanAttackZombieState: STATES,
			Param.DamageMultiplier: battle.damage_multiplier,
			Param.AttackContext: battle.attack_context,
			Param.AttackSource: battle,
		})
		projectile.is_activate_lane = is_zero_approx(angle)
		ProjectileRuntime.attach(layer, projectile)
		if is_zero_approx(angle) and is_instance_valid(projectile) and not projectile.is_queued_for_deletion() and is_finite(entry_y):
			projectile.change_y(entry_y)
