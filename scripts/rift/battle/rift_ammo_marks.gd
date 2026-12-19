## 单场唯一弹药/附魔附着账本。只保存实例弱引用、剩余时间和冻结来源，复用原生状态/生命接口。
extends RefCounted
class_name RiftAmmoMarks

## 同场独立的原生来源身份。
var _source_id: int
## 目标ID -> 活体弱引用及实际附着；秒数0表示持续至消费或死亡。
var entries: Dictionary[int,Dictionary]={}

## [param source_id] 当前战斗宿主节点身份。
func _init(source_id: int) -> void:
	_source_id=source_id

## [param target] 真实承伤者，[param spec] 附着定义，[param shot] 冻结来源，[param callbacks] 原生观察入口。
func apply(target: Character000Base,spec: Dictionary,shot: Dictionary,callbacks: Dictionary) -> bool:
	if not is_instance_valid(target) or not target is Zombie000Base or target.is_death or target.is_hypno or not target.is_inside_tree() or target.character_init_type!=Character000Base.E_CharacterInitType.IsNorm or not target.can_receive_negative_effects():
		return false
	var kind: String=spec.kind
	var id: int=target.get_instance_id()
	var existing: Dictionary=entries.get(id,{})
	if not existing.get("marks",{}).has(kind) and not RiftAmmoMarkBindings.eligible(target,kind):
		return false
	if not entries.has(id):
		var callback: Callable=callbacks.death.bind(id)
		target.hp_component.before_death.connect(callback)
		entries[id]={"target":weakref(target),"marks":{},"callback":callback}
	var record: Dictionary=entries[id]
	var states: Dictionary=record.marks
	var previous: Dictionary=states.get(kind,{})
	var state: Dictionary={"spec":spec.duplicate(true),"remaining":float(spec.get("seconds",0.0))}
	if kind in ["seed","parasite","conductor","fuse","infection","antiheal","backlash"]:
		state["shot"]=RiftAffixShot.clean(shot) # 仅延迟来源需要快照，不继承主弹执行权限。
	if not previous.is_empty():
		state.remaining=maxf(float(previous.remaining),float(state.remaining))
		if kind=="parasite" and int(previous.spec.generations)>int(spec.generations):
			state=previous.duplicate(true)
			state.remaining=maxf(float(previous.remaining),float(spec.seconds))
		elif kind=="slime":
			state.spec.move=minf(float(previous.spec.move),float(spec.move))
		elif kind=="sunder":
			state.spec.factor=maxf(float(previous.spec.factor),float(spec.factor))
	states[kind]=state
	RiftAmmoMarkBindings.install(record,target,kind,_source_id,callbacks)
	return true

## [param id] 目标；[param kind] 状态。一次性状态先消费再产生派生，避免重入。
func take(id: int,kind: String) -> Dictionary:
	if not entries.has(id) or not entries[id].marks.has(kind):
		return {}
	var record: Dictionary=entries[id]
	var result: Dictionary=record.marks[kind]
	record.marks.erase(kind)
	RiftAmmoMarkBindings.release(record,record.target.get_ref() as Zombie000Base,kind,_source_id)
	if record.marks.is_empty():
		_remove(id)
	return result

## [param id] 原生死亡时取走完整附着快照，所有倍率及监听当场撤销。
func take_death(id: int) -> Dictionary:
	if not entries.has(id):
		return {}
	var result: Dictionary=entries[id]
	_remove(id)
	return result

## [param delta] 现有物理步的战斗秒；只推进已实际附着的角色。
func advance(delta: float) -> void:
	for id: int in entries.keys():
		var record: Dictionary=entries[id]
		var target: Variant=record.target.get_ref()
		if not is_instance_valid(target) or target.is_death or target.is_hypno or target.is_queued_for_deletion() or not target.can_receive_negative_effects() or (not target.is_inside_tree() and not target.is_changing_lane):
			_remove(id)
			continue
		for kind: String in record.marks.keys():
			var state: Dictionary=record.marks[kind]
			if kind=="slime" and not target.can_receive_control_effects():
				take(id,kind)
				continue
			if float(state.spec.get("seconds",0.0))<=0.0:
				continue # 一次性标记没有虚构的冷却或时限。
			state.remaining=float(state.remaining)-delta
			if float(state.remaining)<=0.0:
				take(id,kind)

## [param id] 完整移除目标记录；解除本账本独立来源，不清其他负面效果。
func _remove(id: int) -> void:
	if not entries.has(id):
		return
	var record: Dictionary=entries[id]
	entries.erase(id)
	var target: Zombie000Base=record.target.get_ref() as Zombie000Base
	if not is_instance_valid(target) or not is_instance_valid(target.hp_component):
		return
	if target.hp_component.before_death.is_connected(record.callback):
		target.hp_component.before_death.disconnect(record.callback)
	RiftAmmoMarkBindings.disconnect_damage(record,target.hp_component as HpComponentZombie)
	for kind: String in record.marks:
		RiftAmmoMarkBindings.release(record,target,kind,_source_id)

## [param id] 净化单个真实目标的全部本账本负面附着，撤销各自独立来源。
func purge(id: int) -> void:
	_remove(id)

## 战斗退出清理全部附着及原生监听。
func clear() -> void:
	for id: int in entries.keys():
		_remove(id)
