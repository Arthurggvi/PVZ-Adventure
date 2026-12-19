## 仙人掌转职针组的共用发射器；每组参数仅冻结一次，逐针不重复索敌。
extends RefCounted
const BattleEffects = preload("res://scripts/adventure/research/cactus_battle_effects.gd")
const Marks = preload("res://scripts/adventure/research/cactus_volley_marks.gd")
const Query = preload("res://scripts/battle/plant_target_query.gd")
const Power = BulletLinear007Cactus.Power
const HALF_ANGLE: float = PI / 6.0

## [param shot] 的 [param paras] 已冻结原生伤害与出射几何；[param marks] 同轮共享。
## [param observer] 仅正常即时发射时存在，胶片执行不得重新读取源株。
static func emit(shot: RepeaterShotContext, scene: PackedScene, powers: int, marks: Marks,
		mouth: Vector2, paras: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant],
		count: int, target: Zombie000Base, observer: Callable = Callable()) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var container: Node2D = shot.game.bullets # 原弹道容器。
	var runtime := container.get_node_or_null(NodePath(BattleEffects.NODE_NAME)) as BattleEffects
	if runtime == null and powers != 0:
		runtime = BattleEffects.new(shot.game)
		container.add_child(runtime)
	var forward: Vector2 = paras[Bullet000NormBase.E_InitParasAttr.Direction] # 整组共用中心轴。
	for index: int in count:
		var angle: float = lerpf(-HALF_ANGLE, HALF_ANGLE, float(index) / float(count - 1)) if count > 1 else 0.0
		var bullet := scene.instantiate() as BulletLinear007Cactus
		paras[Bullet000NormBase.E_InitParasAttr.Direction] = forward.rotated(angle)
		if observer.is_valid():
			observer.call(bullet)
		if powers != 0:
			bullet.configure_promotion(runtime, shot, powers, target, 0.21 if count > 1 else 0.0, -1, marks)
		bullet.init_bullet(paras)
		ProjectileRuntime.attach(container, bullet)
	if is_instance_valid(runtime) and powers != 0:
		runtime.muzzle(mouth, forward, powers, count > 1)

## [param low_mouth]、[param high_mouth] 来自原生两种射击动画；
## 胶片根据实际合法空中目标选择原形态，非制导保持同行直线与原伤害。
static func execute_deferred(shot: RepeaterShotContext, scene: PackedScene, powers: int, marks: Marks,
		low_mouth: Vector2, high_mouth: Vector2, paras: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant], count: int) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var sky: int = Zombie000Base.E_BeAttackStatusZombie.IsSky # 原高位针状态。
	var ground: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm # 原低位针状态。
	var guided: bool = (powers & Power.GUIDED) != 0
	var target: Zombie000Base # 空中优先，与原版升降选择一致。
	if guided:
		target = shot.game.detect_component_global.find_homing_target(sky, high_mouth) as Zombie000Base
	else:
		var heading: Vector2 = paras[Bullet000NormBase.E_InitParasAttr.Direction]
		var candidates: Array[Character000Base] = shot.game.plant_target_query.lane_targets(shot.game, shot.lane,
			high_mouth.x, signf(heading.x), sky, -1.0, true)
		if not candidates.is_empty():
			target = candidates[0] as Zombie000Base
	var mouth: Vector2 = high_mouth if is_instance_valid(target) else low_mouth
	paras[Bullet000NormBase.E_InitParasAttr.Position] = shot.game.bullets.to_local(mouth)
	paras[Bullet000NormBase.E_InitParasAttr.CanAttackZombieState] = sky if is_instance_valid(target) else ground
	var lock: Zombie000Base = target if guided else null # 原生高位针不获得制导能力。
	if is_instance_valid(lock):
		paras[Bullet000NormBase.E_InitParasAttr.IsActivateLane] = false
		var heading: Vector2 = paras[Bullet000NormBase.E_InitParasAttr.Direction]
		var point: Node2D = DetectComponent.homing_target_point(lock)
		var toward: Vector2 = (shot.game.bullets.to_local(point.global_position) - shot.game.bullets.to_local(mouth)).normalized()
		if toward != Vector2.ZERO and toward.dot(heading) <= 0.0:
			paras[Bullet000NormBase.E_InitParasAttr.Direction] = toward
	emit(shot, scene, powers, marks, mouth, paras, count, lock)
