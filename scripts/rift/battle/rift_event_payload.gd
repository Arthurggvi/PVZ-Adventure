## 改造后弹药的发射时投影。每次主弹使用独立种子；不会改永久库存或物理槽。
extends RefCounted

static func project(loadouts: RiftBattleLoadouts,base: String,ammo_uid: String,slot: int,ordinal: int) -> Dictionary:
	var result: Dictionary=loadouts.projectile_at(base,slot,ammo_uid)
	if result.is_empty():
		return result
	var mods: Dictionary=result.get("event_mods",{})
	var catalog: RiftBuildCatalog=loadouts.build.catalog
	if mods.has("chaos"):
		var pool: Array=RiftEventCardMods.CHAOS[int(mods.chaos)]
		var rng: RandomNumberGenerator=RiftRandom.stream(loadouts.build.combat_seed,"chaos:%s:%s:%d"%[base,ammo_uid,ordinal])
		var id: String=pool[rng.randi_range(0,pool.size()-1)]
		var copy: Dictionary=catalog.projectiles[id].duplicate(true)
		copy.uid=ammo_uid
		copy.affixes=result.affixes
		copy.definition_id=id
		copy["effects"]=RiftEventCardMods.effects(catalog,id,mods)
		copy["event_mods"]=mods
		result=copy
	return result
