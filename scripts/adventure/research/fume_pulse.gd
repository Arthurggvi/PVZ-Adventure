## 海神持续喷射的单次冻结命中事务；与正常持续攻击共享相同扣血入口。
extends RefCounted
const Query = preload("res://scripts/battle/plant_target_query.gd")
const Path = preload("res://scripts/adventure/research/fume_path.gd")

## [param targets] 是当前执行时点的候选；[param effects] 已冻结本轮异变和去重。
static func resolve(effects: AdventureFumeHitEffects, context: PlantAttackContext, damage: int,
		states: int, targets: Array[Character000Base]) -> bool:
	var attacked: bool = false # 仅合法实际命中才算一次涌潮。
	for reference: Variant in targets:
		if not effects.is_active() or (context != null and not context.is_active()):
			break
		if not is_instance_valid(reference) or not Query.eligible(reference, states):
			continue
		var target: Character000Base = reference # 受击回调之前固定本次对象。
		attacked = true
		var position: Vector2 = target.hurt_box_component.global_position # 致死后仍保留命中点。
		var amount: int = context.modify_damage(damage, target) if context != null else damage
		var casualty: Character000Base = null # 击杀归属与附带效果分别取本次生命结算结果。
		var receipt: Dictionary = {} # 每个目标使用当前脉冲的独立命中回执。
		if target is Zombie000Base:
			casualty = (target.hp_component as HpComponentZombie).apply_hit(
				amount, BulletRegistry.AttackMode.Penetration, true, true, true,
				context.armor_multiplier if context != null else 1.0, 0, -1, receipt)
			if is_instance_valid(target) and is_instance_valid(target.body):
				target.body.body_light()
		else:
			target.be_attacked_bullet(amount, BulletRegistry.AttackMode.Penetration, true, true, 0, -1, receipt)
			if is_instance_valid(target) and target is ZB000Base and target.is_death:
				casualty = target
		if context != null:
			context.resolve_kill(casualty)
		effects.apply(HpComponent.hit_recipient(receipt), position)
	return attacked

## [param origin]、[param reach] 为原生检测器冻结的炮口宽相；[param observer] 仅反馈存活原株。
static func execute(shot: RepeaterShotContext, effects: AdventureFumeHitEffects, context: PlantAttackContext,
		damage: int, states: int, origin: Vector2, facing: float, reach: float, radius: float, observer: WeakRef) -> void:
	if not shot.is_active() or not effects.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var targets: Array[Character000Base] = Path.targets(shot.game, shot.lane, origin, facing, reach, radius, states)
	var hit: bool = resolve(effects, context, damage, states, targets)
	var controller: Node = observer.get_ref() as Node # 已离手攻击不依赖源株；层数只反馈真实原株。
	if is_instance_valid(controller) and not controller.is_queued_for_deletion() and shot.source_plant() != null:
		controller.call("accept_pulse_result", hit)
