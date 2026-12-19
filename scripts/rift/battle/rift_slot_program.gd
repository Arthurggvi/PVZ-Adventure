## 战斗物理槽投影：不改库存、装备或容量；复制只能读取原槽。
extends RefCounted

## [param loadouts] 本场配方，[param uid] 基座。返回实际取弹序列及各槽独立倍率。
static func project(loadouts: RiftBattleLoadouts,uid: String) -> Dictionary:
	var raw: Array[String]=loadouts.sockets(uid)
	var slots: Array[String]=raw.duplicate()
	var types: Array[String]=[]
	for ammo: String in raw:
		types.append(loadouts.ammo_type(ammo))
	var values: Dictionary=RiftAffixCatalog.effect_map(loadouts.records(uid))
	var overridden: bool=RiftAffixCatalog.Magazine.overrides_slots(values)
	var factors: Array[float]=[]
	factors.resize(raw.size())
	factors.fill(1.0)
	var origins: Array[int]=[]
	for index: int in raw.size():
		origins.append(index if not raw[index].is_empty() else -1)
	for index: int in range(raw.size()-1):
		if not overridden and not raw[index].is_empty() and RiftAffixCatalog.sum_effect(loadouts.records_at(uid,index,raw[index]),"slot_rewrite")>0.0:
			slots[index+1]=raw[index]
			origins[index+1]=index
	var blank: float=RiftAffixCatalog.sum_effect(loadouts.records(uid),"blank_fill")
	if blank>0.0 and not slots.is_empty():
		if slots.count("")==0:
			factors.fill(1.15)
		elif not overridden:
			var seed: String=""
			var source_slot: int=-1
			for index: int in range(slots.size()-1,-1,-1):
				if not slots[index].is_empty():
					seed=slots[index]
					source_slot=origins[index]
					break
			for index: int in slots.size():
				if slots[index].is_empty() and not seed.is_empty():
					slots[index]=seed
					origins[index]=source_slot
					factors[index]=blank
				elif not slots[index].is_empty():
					seed=slots[index]
					source_slot=origins[index]
	# 齿轮事件扩展发射序列，但物理槽保持原编号，容量与后继触发仍按物理槽。
	var sequence: Array[String]=[]
	var physical: Array[int]=[]
	var repeat: Dictionary=loadouts.snapshot(uid).get("event_mods",{}).get("repeat_slot",{})
	for index: int in slots.size():
		sequence.append(slots[index])
		physical.append(index)
		if not overridden and int(repeat.get("slot",-1))==index:
			for count: int in int(repeat.count):
				sequence.append(slots[index])
				physical.append(index)
	return {"slots":slots,"factors":factors,"sequence":sequence,"physical":physical,"raw":raw,"types":types,"origins":origins,"magazine":values}

## [param values] 该物理槽弹药规则；主动触发仅主弹执行，槽位被动数值可随派生载荷继承。
static func rate(values: Dictionary,slot: int,projection: Dictionary,source_slot: int=-1) -> float:
	# 旧槽位效果读取发射序列；多弹仓计数读取实际供弹槽，两者不可混用。
	var slots: Array=projection.slots
	var factor: float=float(projection.factors[slot])
	factor*=1.0+float(values.get("slot_position",0.0))*float(slot+1)
	var has_next: bool=slot+1<slots.size()
	if values.has("slot_rewrite") and not has_next:
		factor*=1.2
	if values.has("slot_trigger") and (not has_next or str(slots[slot+1]).is_empty()):
		factor*=1.25
	var types: Array=projection.get("types",[])
	if not types.is_empty():
		var origin: int=source_slot if source_slot>=0 else int(projection.origins[slot])
		factor*=RiftAffixCatalog.Magazine.damage(projection.get("magazine",values),types,origin)
	return factor
## [param shot] 当前主弹，[param rate] 独立伤害倍率；主伤、溅射及分裂统一缩放。
static func scale(shot: Dictionary,rate: float) -> void:
	shot.factor=float(shot.factor)*rate
	shot.regular_factor=float(shot.regular_factor)*rate

## [param shot] 已冻结主弹几何，[param ammo] 新弹药定义，[param base] 基座。
## 派生保留固有载荷，不执行附魔主弹计数与生成指令。
static func payload(shot: Dictionary,ammo: Dictionary,base: Dictionary) -> Dictionary:
	var result: Dictionary=RiftShotEmitter.capture(shot.parameters,ammo,float(shot.pitch),base,1.0,RiftShotEmitter.Source.ROOT)
	result.source=RiftShotEmitter.Source.AFFIX
	result.source_plant=shot.source_plant
	RiftShotGeometry.copy_release(result,shot)
	# 使用当前真实基座增益，不继承旧弹药的槽倍率、首发或暴击。
	var source_factor: float=maxf(0.00001,float(shot.get("unmodified_regular",shot.regular_factor)))
	scale(result,float(shot.get("base_regular",shot.regular_factor))/source_factor)
	return result
