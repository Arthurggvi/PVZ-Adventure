## 可传播状态的只读采集与原生恢复。仅采集真实存在的公共控制、周期伤害及已登记弹药附着。
extends RefCounted
class_name RiftAffixStatus

## [param target] 真实受击者，[param marks] 当前附着记录。读取原时钟，不另造状态计时。
static func capture(target: Character000Base,marks: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var types: Dictionary={Character000Base.E_TimerType.IceDecelerate:"slow",Character000Base.E_TimerType.IceFreeze:"freeze",Character000Base.E_TimerType.Butter:"butter",Character000Base.E_TimerType.Stun:"stun"}
	for kind: int in types:
		var timer: Timer=target.all_timer.get(kind) as Timer
		if is_instance_valid(timer) and timer.time_left>0.0:
			result.append({"kind":types[kind],"seconds":timer.time_left})
	for kind: String in ["burn","poison"]:
		var node_name: StringName=AdventureBurnEffect.NODE_NAME if kind=="burn" else AdventurePoisonEffect.NODE_NAME
		var status: AdventurePeriodicDamageEffect=target.get_node_or_null(NodePath(node_name)) as AdventurePeriodicDamageEffect
		if status!=null and status.remaining_seconds()>0.0:
			result.append({"kind":kind,"seconds":status.remaining_seconds()})
	var charge: float=AdventureFreezeChargeEffect.active_points(target)
	if charge>0.0:
		result.append({"kind":"freeze_charge","amount":charge})
	for kind: String in ["slime","sunder","seed","parasite"]: # 不传播附魔触发器本身，防止递归感染标记。
		if not marks.has(kind):
			continue
		var state: Dictionary=marks[kind]
		var spec: Dictionary=state.spec.duplicate(true)
		spec.seconds=maxf(0.0,float(state.remaining))
		if spec.seconds<=0.0:
			continue
		if state.has("shot"):
			spec["source_shot"]=state.shot
		result.append(spec)
	return result

## [param target] 新承伤者，[param spec] 已冻结真实状态，[param shot] 当前来源，[param ammo] 原弹药门面。
static func apply(target: Character000Base,spec: Dictionary,shot: Dictionary,ammo: RiftAmmoRuntime) -> bool:
	if not is_instance_valid(target) or target.is_death or target.is_hypno or not target.can_receive_negative_effects():
		return false
	var seconds: float=float(spec.get("seconds",0.0))
	match str(spec.kind):
		"slow":
			return AdventurePlantNegativeEffects.apply(target,AdventurePlantNegativeEffects.Kind.ICE_SLOW,0,seconds)
		"freeze":
			return target.apply_ice_freeze_control(seconds, 0.0) > 0.0
		"butter":
			return target is Zombie000Base and target.be_butter(seconds) > 0.0
		"stun":
			return AdventurePlantNegativeEffects.apply(target,AdventurePlantNegativeEffects.Kind.STUN,0,seconds)
		"burn":
			return AdventurePlantNegativeEffects.apply(target,AdventurePlantNegativeEffects.Kind.BURN,0,seconds)
		"poison":
			return AdventurePlantNegativeEffects.apply(target,AdventurePlantNegativeEffects.Kind.POISON,0,seconds)
		"freeze_charge":
			return AdventurePlantNegativeEffects.apply(target,AdventurePlantNegativeEffects.Kind.FREEZE_CHARGE,0,float(spec.amount))
		"slime","sunder","seed","parasite":
			var payload: Dictionary=spec.duplicate(true)
			var source: Dictionary=payload.get("source_shot",shot)
			payload.erase("source_shot")
			return ammo.mark(target,payload,source)
	return false
