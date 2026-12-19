## 附着账本的原生来源与信号适配；无独立状态时钟或战斗结算。
extends RefCounted
class_name RiftAmmoMarkBindings

## 只有这些一次性标记需要观察原生实际伤害类型。
const DAMAGE_MARKS: Array[String] = ["seed","conductor","fuse"]

## [param target] 真实僵尸，[param kind] 新附着机制。拒绝不存在的原生行为或已有外部治疗转移。
static func eligible(target: Zombie000Base,kind: String) -> bool:
	if kind=="slime":
		return target.can_receive_control_effects() and is_instance_valid(target.move_component)
	if kind=="backlash":
		return target.attack_component is AttackComponentZombieNorm
	if kind=="antiheal":
		return not target.hp_component.healing_redirect.is_valid()
	return true

## [param record] 已安装账本记录，[param target] 承伤者，[param kind] 本次状态，[param source_id] 独立来源，[param callbacks] 原生事件入口。
static func install(record: Dictionary,target: Zombie000Base,kind: String,source_id: int,callbacks: Dictionary) -> void:
	var spec: Dictionary=record.marks[kind].spec
	var hp: HpComponentZombie=target.hp_component as HpComponentZombie
	var identity: int=target.get_instance_id()
	if kind in DAMAGE_MARKS and not record.has("damage_callback"):
		record["damage_callback"]=callbacks.damage.bind(identity)
		hp.combat_damage_resolved.connect(record.damage_callback)
	match kind:
		"slime":
			target.move_component.set_move_rate_source(source_id,float(spec.move),true)
		"sunder":
			hp.set_temporary_vulnerability_source(source_id,float(spec.factor)-1.0)
		"backlash":
			if not record.has("bite_callback"):
				record["bite_callback"]=callbacks.bite.bind(identity)
				(target.attack_component as AttackComponentZombieNorm).bite_landed.connect(record.bite_callback)
		"antiheal":
			if not record.has("heal_callback"):
				record["heal_callback"]=callbacks.heal.bind(identity)
				hp.healing_redirect=record.heal_callback

## [param record] 当前目标账本，[param target] 目标，[param kind] 要撤销的状态，[param source_id] 本账本来源。
static func release(record: Dictionary,target: Zombie000Base,kind: String,source_id: int) -> void:
	if not is_instance_valid(target) or not is_instance_valid(target.hp_component):
		return
	var hp: HpComponentZombie=target.hp_component as HpComponentZombie
	match kind:
		"slime":
			if is_instance_valid(target.move_component):
				target.move_component.set_move_rate_source(source_id,1.0)
		"sunder":
			hp.set_temporary_vulnerability_source(source_id,0.0)
		"backlash":
			var callback: Callable=record.get("bite_callback",Callable())
			record.erase("bite_callback")
			var attack: AttackComponentZombieNorm=target.attack_component as AttackComponentZombieNorm
			if is_instance_valid(attack) and callback.is_valid() and attack.bite_landed.is_connected(callback):
				attack.bite_landed.disconnect(callback)
		"antiheal":
			if hp.healing_redirect==record.get("heal_callback",Callable()):
				hp.healing_redirect=Callable()
			record.erase("heal_callback")
	# 同一目标多个需要伤害类型的标记共享一条监听；最后一个移除时断开。
	for observed: String in DAMAGE_MARKS:
		if record.marks.has(observed):
			return
	disconnect_damage(record,hp)

## [param record] 账本记录；[param hp] 实际生命组件。
static func disconnect_damage(record: Dictionary,hp: HpComponentZombie) -> void:
	var callback: Callable=record.get("damage_callback",Callable())
	record.erase("damage_callback")
	if is_instance_valid(hp) and callback.is_valid() and hp.combat_damage_resolved.is_connected(callback):
		hp.combat_damage_resolved.disconnect(callback)
