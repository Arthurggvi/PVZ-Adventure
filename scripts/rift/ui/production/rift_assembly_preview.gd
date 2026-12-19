## 候选装配展示：仅消费构筑事务生成的真实候选，不另造容量规则。
extends RefCounted
class_name RiftAssemblyPreview

static func describe(build: RiftBuildState,base: String,slot: int,ammo: String,owners: Dictionary,combat: bool) -> Dictionary:
	if ammo.is_empty() or base.is_empty() or slot<0: return {}
	var q: Dictionary=build.preview_equip(base,slot,ammo)
	if q.is_empty(): return {}
	var before: Array[String]=build.sockets(base)
	var after: Array[String]=[]
	after.assign(q.slots)
	var old: String=before[slot]
	var first: Dictionary=RiftAssemblyModel.capacity(build,base,before)
	var second: Dictionary=RiftAssemblyModel.capacity(build,base,after)
	var record: Dictionary=build.inventory.card(ammo)
	var owner: Dictionary=owners.get(ammo,{})
	return {"slot":slot,"uid":ammo,"name":RiftCardText.display_name_for(build,record),"allowed":q.allowed,"same":old==ammo,"replace":not old.is_empty() and old!=ammo,"old_name":"空置" if old.is_empty() else RiftCardText.display_name_for(build,build.inventory.card(old)),"old_damage":-1 if old.is_empty() else int(build.projectile_definition(old).damage),"new_damage":int(build.projectile_definition(ammo).damage),"before":first,"after":second,"from":"" if owner.is_empty() or (owner.base==base and int(owner.slot)==slot) else RiftAssemblyModel.owner_name(build,owner),"used_before":q.used_before,"used_after":q.used_after,"limit":q.limit,"combat":combat}
