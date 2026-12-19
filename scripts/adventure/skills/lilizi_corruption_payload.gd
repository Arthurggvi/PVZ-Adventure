## 兼容的原生弹药池与逐弹参数扰动。禁止篡改共享 PackedScene 或特殊 Boss 弹。
extends RefCounted

## 同一固定射向协议的原生弹种；抛射和追踪不互相伪造目标参数。
const TYPES: Array[int] = [1, 2, 3, 5, 6, 7, 8]

## [param attack] 是否允许替换固定射向弹药，不覆盖已有词条接管的发射协议。
static func compatible(attack: AttackComponentBulletBase) -> bool:
	return is_instance_valid(attack) and not attack.shoot_override.is_valid() \
		and attack.phase_payload_aim() == PhaseAttackPayload.Aim.FIXED \
		and TYPES.has(int(attack.attack_bullet_type))

## [param rng] 独立战场随机流；返回合法的固定弹药枚举。
static func roll(rng: RandomNumberGenerator) -> BulletRegistry.BulletType:
	return TYPES[rng.randi_range(0, TYPES.size() - 1)] as BulletRegistry.BulletType

## [param bullet] 仅改变实例数据；已发射弹不重建节点或碰撞树。
## 返回是否实际写入本发的伤害与染色；专属敌方弹和无伤实体维持原状。
static func mutate(bullet: Bullet000Base, rng: RandomNumberGenerator, before_launch: bool) -> bool:
	var shot := bullet as Bullet000NormBase # 仅标准生命、伤害和退场协议。
	if shot == null or shot.bullet_camp != CharacterRegistry.CharacterType.Plant or shot.attack_value <= 0:
		return false
	shot.attack_value = clampi(roundi(shot.attack_value * rng.randf_range(0.15, 5.0)), 1, 3000)
	if TYPES.has(int(shot.bullet_type)):
		if before_launch:
			shot.speed *= rng.randf_range(0.35, 2.5)
		if shot is BulletLinear000Base and shot.max_attack_num == 1 and shot.curr_attack_num == 0 and shot.promotion_hit_factors.is_empty() and rng.randf() < 0.27:
			shot.promotion_hit_factors = PackedFloat32Array([1.0, 0.65, 0.40] if rng.randf() < 0.5 else [1.0, 0.65]) # 原生连续命中特效按该数组复制而非反复脱离。
			shot.max_attack_num = shot.promotion_hit_factors.size()
			shot.unique_target_hits = true
	shot.modulate = Color(0.65, 1.0, 0.93) if rng.randf() < 0.5 else Color(1.0, 0.70, 0.90)
	return true

## [param context] 合法战场，[param plant] 真实出战植株，[param rng] 本场随机源。
## 原生弹口与发射参数创建一次额外固定弹；不调用原生射击动画或递归触发射击信号。
static func bonus_shot(context: CharacterSkillContext, plant: Plant000Base, rng: RandomNumberGenerator) -> bool:
	if not CharacterSkillTargetQuery.is_valid_unit(context, plant, false) or not plant.phase_allows_attack():
		return false
	var attack: AttackComponentBulletBase = plant.get_node_or_null("AttackComponent") as AttackComponentBulletBase
	if not compatible(attack) or attack.markers_2d_bullet.is_empty() or not is_instance_valid(attack.bullets):
		return false
	var scene: PackedScene = Global.bullet_registry.get_bullet_scenes(roll(rng))
	if scene == null:
		return false
	var shot: Bullet000NormBase = scene.instantiate() as Bullet000NormBase
	if shot == null:
		return false
	var marker: Marker2D = attack.markers_2d_bullet[0]
	var direction: Vector2 = Vector2.RIGHT.rotated(rng.randf_range(-PI, PI)) # 错误方向仍使用原生直线弹参数。
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = attack.get_bullet_paras(marker.global_position, direction)
	shot.attack_value = clampi(shot.attack_value, 1, 200)
	shot.modulate = Color(0.65, 1.0, 0.88)
	shot.init_bullet(params)
	ProjectileRuntime.attach(attack.bullets, shot)
	return true
