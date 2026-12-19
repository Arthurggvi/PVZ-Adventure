## 火箭僵尸的啃咬由闭颌帧驱动，使用原生索敌、伤害修正和命中回调。
extends AttackComponentZombieNorm


## 初始化原生攻击组件并停用普通僵尸的持续扣血时钟。
func _ready() -> void:
	super()
	set_physics_process(false)


## [param _speed_product] 由动画时钟应用到出手间隔，每口伤害基数保持不变。
func owner_update_speed(_speed_product: float) -> void:
	pass


## 在闭颌帧对当前有效目标结算一口。[param cycle_seconds] 为一倍速的完整啃咬周期。
func bite_on_contact(cycle_seconds: float) -> void:
	if not is_attack_res or owner.is_death or owner.is_queued_for_deletion() or owner.is_action_suspended():
		return

	var target: Character000Base = detect_component.enemy_can_be_attacked # 本口的受击者，伤害回调可同步修改索敌结果。
	if not is_instance_valid(target):
		var brain: BrainOnZombieMode = detect_component.brain # 我是僵尸模式保留原生食脑结算。
		if is_instance_valid(brain) and not brain.is_death and not brain.is_queued_for_deletion():
			attack_once()
		return
	if target.is_death or target.is_queued_for_deletion():
		return

	var base_damage: int = roundi(curr_attack_value_per_min * cycle_seconds) # 将每秒啃咬值换算成一整轮的伤害。
	var damage: int = owner.hp_component.outgoing_damage(base_damage) # 保留等阶及生命组件的出伤修正。
	# 接触先触发魅惑和大蒜等原生反应，避免最后一口扣血吞掉反应。
	attack_once()
	if not is_instance_valid(target) or target.is_death or target.is_queued_for_deletion():
		return

	_apply_bite(target, damage)
