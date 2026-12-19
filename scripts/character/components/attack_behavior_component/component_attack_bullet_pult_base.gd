extends AttackComponentBulletBase
class_name AttackComponentBulletPultBase
## 投手类子弹攻击组件

## 最后一个目标敌人位置
var last_target_enemy_global_pos :Vector2
## 起手锁定的敌方进攻线；蓄力期间浮台可能已经带着投手进入另一行。
var _aimed_lane: int = -1
var last_target_enemy:Character000Base
## 可选的物种索敌策略，无覆盖时使用原生检测。
var target_override: Callable
## 可选外部装填表现；原生投手不启用，由独立模式维护实际弹药视觉。
var external_payload_visual: bool = false
## 普通投手的载荷不绑定真实目标；自定义转职瞄准先不接入。
func supports_native_unbound_payload() -> bool:
	return not target_override.is_valid() and not signal_bullet_instantiated.has_connections()

func phase_payload_aim() -> PhaseAttackPayload.Aim:
	return PhaseAttackPayload.Aim.LOB

## 每次攻击时,先更新最前面敌人
## 攻击间隔后触发执行攻击
func _on_bullet_attack_cd_timer_timeout() -> void:
	if cadence != null:
		super() # 模式使用共享单株时钟；原版及转职保持原瞄准时机。
	else:
		request_attack_animation()

## 瞄准和请求动画是同一原生入口，计时策略不需要复制索敌。
func request_attack_animation() -> void:
	if owner is Character000Base and not owner.phase_allows_attack():
		return
	if phase_charges_unbound():
		last_target_enemy = null
		last_target_enemy_global_pos = owner.global_position
		_aimed_lane = owner.lane
		super()
		return
	last_target_enemy = _choose_pult_target()
	if not is_instance_valid(last_target_enemy):
		if cadence != null:
			cadence.cancel_request()
		return
	last_target_enemy_global_pos = last_target_enemy.hurt_box_component.global_position
	_aimed_lane = last_target_enemy.lane if last_target_enemy.lane >= 0 else owner.lane
	super()


## 返回物种策略选中的目标，未设置策略时使用原生检测。
func _choose_pult_target() -> Character000Base:
	var target: Character000Base
	if target_override.is_valid():
		target = target_override.call() as Character000Base
	else:
		target = choose_detected_pult_target()
	if owner is Zombie000Base and not FactionRules.can_target(owner, target):
		return null
	return target

## 返回原生检测区内最靠左的有效目标。仅无主要目标时才选墓碑等次要目标。
func choose_detected_pult_target() -> Character000Base:
	var best: Character000Base
	var best_rank: int = 99
	var local_targets: Array[Character000Base] = []
	if detect_component.uses_active_scope():
		local_targets.assign(detect_component.active_lane_targets(owner.lane))
	for target: Character000Base in detect_component.get_all_enemy_can_be_attacked():
		var local: bool = target.lane == owner.lane or target is ZB000Base \
			or (target is Zombie000Base and target.covers_attack_lane(owner.lane))
		if detect_component.uses_active_scope():
			local = local_targets.has(target)
		var rank: int = (0 if local else 1) + (2 if target.is_in_group(&"lobber_secondary_targets") else 0)
		if best == null or rank < best_rank or (rank == best_rank \
				and (target.hurt_box_component.global_position.x - best.hurt_box_component.global_position.x) \
				* (owner.direction_x_root if owner is Zombie000Base else 1) < 0.0):
			best = target
			best_rank = rank
	return best

func get_bullet_paras(marker_2d_bullet_glo_pos:Vector2, ray_direction:Vector2) -> Dictionary[Bullet000NormBase.E_InitParasAttr,Variant]:
	var bullet_paras = super(marker_2d_bullet_glo_pos, ray_direction)
	if is_instance_valid(last_target_enemy):
		bullet_paras[Bullet000NormBase.E_InitParasAttr.Enemy] = last_target_enemy
	if owner is Plant000Base and _aimed_lane >= 0:
		# 抛物线飞向锁定目标，炮口仍取发射帧的真实坐标；目标消失时飞向最后一次瞄准点。
		bullet_paras[Bullet000NormBase.E_InitParasAttr.BulletLane] = last_target_enemy.lane \
			if is_instance_valid(last_target_enemy) and last_target_enemy.lane >= 0 else _aimed_lane
	bullet_paras[Bullet000NormBase.E_InitParasAttr.EnemyGloPos] = last_target_enemy_global_pos
	return bullet_paras

## The queued throw cannot retain a hostile target across conversion.
func apply_owner_faction() -> void:
	last_target_enemy = null
	last_target_enemy_global_pos = Vector2.ZERO
	_aimed_lane = -1
	super()

func _shoot_bullet() -> void:
	if owner is Zombie000Base:
		if not _allows_faction_release() or not FactionRules.can_target(owner, last_target_enemy):
			return
	super()
