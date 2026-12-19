## 蒲公英的真实种子离手与相位执行共用一个工厂，目标在执行窗口才读取。
extends RefCounted

const Rules = preload("res://scripts/adventure/research/dandelion_promotion_rules.gd")
const SeedScene = preload("res://scenes/bullet/dandelion_seed.tscn")

## [param shot] 的来源、[param origin]、[param source_lane] 和 [param target_lane] 已冻结。
## [param target_id] 为当前合法目标身份，0表示原生漂移。
static func emit(shot: RepeaterShotContext, rules: Rules, origin: Vector2, source_lane: int,
		target_lane: int, facing: float, damage: int, wind: bool, target_id: int) -> void:
	if not shot.is_active() or not shot.game.zombie_manager.is_lane_open(source_lane) or not shot.game.zombie_manager.is_lane_open(target_lane):
		return
	var container: Node2D = shot.game.bullets # 已离手的种子由原战场持有。
	var seed := SeedScene.instantiate() as DandelionSeed
	seed.init_bullet({
		Bullet000NormBase.E_InitParasAttr.BulletLane: target_lane,
		Bullet000NormBase.E_InitParasAttr.Position: container.to_local(origin),
		Bullet000NormBase.E_InitParasAttr.Direction: Vector2(facing, 0.0),
		Bullet000NormBase.E_InitParasAttr.AttackContext: shot.attack_context,
		Bullet000NormBase.E_InitParasAttr.CanAttackZombieState: rules.states(),
	})
	seed.configure(shot, damage, wind, rules, target_id, false, source_lane)
	ProjectileRuntime.attach(container, seed)

## [param front] 是离手时种植格真实前向边缘；仅实际胶片执行时按冻结规则选行和敌人。
static func execute(shot: RepeaterShotContext, rules: Rules, origin: Vector2,
		source_lane: int, front: float, facing: float, damage: int) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var targets: Array[Dictionary] = rules.select_at(shot.game, source_lane, front, facing)
	for target: Dictionary in targets:
		emit(shot, rules, origin, source_lane, int(target.row), facing, damage, false, int(target.id))

## 三叶草已吹散的种子不需要锁定对象；只在执行窗口生成真实实体。
static func execute_wind(shot: RepeaterShotContext, rules: Rules, origin: Vector2,
		source_lane: int, target_lane: int, facing: float, damage: int) -> void:
	if BattlePhasePolicy.execution_open(shot.game):
		emit(shot, rules, origin, source_lane, target_lane, facing, damage, true, 0)
