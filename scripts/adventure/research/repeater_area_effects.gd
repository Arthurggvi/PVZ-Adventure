## 双发命中后的独立区域效果；只调用既有爆炸、负面登记与同一持续场时钟。
extends RefCounted
class_name RepeaterAreaEffects

## 引爆值满十点后的基础伤害，固定伤害，不再接受星级倍率。
const DETONATION_DAMAGE: int = 180
## 沿用原生爆炸美术，射击快照负责一格几何和引爆专用混音分组。
const EXPLOSION_PROFILE: String = "res://resources/combat/jackbox_explosion_profile.tres"

## 将 [param kind] 的区域效果延后到碰撞回调之外；[param position]、[param lane] 为实际命中坐标。
## [param shot] 必须仍属于原战局；不重新读取植物或当前卡牌。
static func impact(kind: StringName, position: Vector2, lane: int, shot: RepeaterShotContext) -> void:
	if shot != null and shot.is_active():
		_resolve_impact.call_deferred(kind, position, lane, shot)

## 引爆值回调接收 [param position] 与 [param lane]；[param shot] 由授予时的来源绑定。
## [param on_kill] 为可选的真实击杀观察者，[param chain] 将触发本次引爆的传播记录带过延迟边界。
static func detonate(position: Vector2, lane: int, shot: RepeaterShotContext, on_kill: Callable = Callable(),
		chain: CombatHitScope.Propagation = null) -> void:
	if shot != null and shot.is_active():
		_detonate.call_deferred(position, lane, shot, on_kill, chain)

## 在安全阶段处理 [param kind]、[param position]、[param lane] 与冻结 [param shot]。
static func _resolve_impact(kind: StringName, position: Vector2, lane: int, shot: RepeaterShotContext) -> void:
	if not shot.is_active():
		return
	match kind:
		&"hell", &"kaguya":
			RepeaterFieldRuntime.spawn_field(kind, position, lane, shot)
		&"hades":
			var areas: Array[Area2D] = RepeaterFieldQueries.area(shot, position, lane, 3.0) # 周围三格边长，共享真实受击区域。
			for target: Character000Base in CombatExplosion.plant_blast_targets(areas, lane, 1, 31): # 每个实体只登记一次状态。
				if not shot.is_active():
					break
				AdventurePlantNegativeEffects.apply(target, AdventurePlantNegativeEffects.Kind.RESENTMENT,
					shot.source_id, 0.0, 0.0, {"on_kill": _effect_kill.bind(shot)})

## [param casualty] 是持续效果的实际死者；绑定的 [param shot] 强持有来源，母弹销毁不丢失回调。
static func _effect_kill(casualty: Character000Base, shot: RepeaterShotContext) -> void:
	shot.on_kill(casualty)

## [param position] 不吸附格心；[param lane] 限制单行；[param shot] 保留真实击杀上下文。
## [param on_kill] 只接收本次的实际死者，[param chain] 非空时共用传播限制，独立计算本次伤害。
static func _detonate(position: Vector2, lane: int, shot: RepeaterShotContext, on_kill: Callable,
		chain: CombatHitScope.Propagation) -> void:
	if not shot.is_active():
		return
	var template: CombatExplosionProfile = load(EXPLOSION_PROFILE) as CombatExplosionProfile # 延迟加载避免注册表场景循环。
	if template == null:
		return
	var profile: CombatExplosionProfile = shot.detonation_profile(shot.pitch_at(position, lane), template, RepeaterFieldQueries.ENEMY_HURT_MASK) # 真实格距不变时复用冻结配置。
	var areas: Array[Area2D] = CombatExplosion.query_areas(shot.game.get_world_2d().direct_space_state, profile, position) # 沿用统一全量查询及实体去重。
	var scope: CombatHitScope = null # 只有附着状态的传播需要关联到上游事务。
	if chain != null:
		scope = CombatHitScope.new()
		scope.attacker_id = shot.source_id
		scope.propagation = chain
	var casualties: Array[Character000Base] = CombatExplosion.resolve_plant_blast(areas, lane, 0, 31,
		DETONATION_DAMAGE, true, shot.attack_context, -1, false, Callable(), true, null, Vector2.ZERO, scope) # 引爆仍走原生爆炸。
	if on_kill.is_valid():
		for casualty: Character000Base in casualties: # 只传播本次真实引爆的死者。
			on_kill.call(casualty)
	if not shot.is_same_battle():
		return
	CombatExplosion.emit_visuals(shot.game.bombs, profile, position)
	RepeaterImpactVisual.spawn(shot.game.bombs, &"detonation", position)
