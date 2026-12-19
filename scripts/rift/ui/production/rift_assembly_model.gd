## 只读展示模型：身份、实际容量、装备归属与词条来自权威实例。
extends RefCounted
class_name RiftAssemblyModel

static func owner_map(build: RiftBuildState) -> Dictionary:
	var result: Dictionary={}
	for uid: String in build.base_ids():
		var sockets: Array[String]=build.sockets(uid)
		for i: int in sockets.size():
			if not sockets[i].is_empty(): result[sockets[i]]={"base":uid,"slot":i}
	return result

static func base_name(build: RiftBuildState,uid: String) -> String:
	var record: Dictionary=build.inventory.card(uid)
	return "" if record.is_empty() else RiftCardText.display_name_for(build,record)+" #%02d"%(build.base_ids().find(uid)+1)

static func owner_name(build: RiftBuildState,owner: Dictionary) -> String:
	return "未装配" if owner.is_empty() else base_name(build,str(owner.base))+" · %02d 槽"%(int(owner.slot)+1)

static func capacity(build: RiftBuildState,uid: String,sockets: Array[String]) -> Dictionary:
	return build.inventory.loadout_capacity(uid,sockets)

## [param build] 当前装配状态，[param uid] 卡牌实例键，[param owners] 实际弹药归属。供装配页只读使用。
static func card(build: RiftBuildState,uid: String,owners: Dictionary) -> Dictionary:
	var record: Dictionary=build.inventory.card(uid)
	if record.is_empty(): return {}
	var kind: String=str(record.kind)
	var score: int=int(record.score)
	var definition: Dictionary=build.base_definition(uid) if kind=="base" else build.projectile_definition(uid)
	var result: Dictionary={"uid":uid,"kind":kind,"name":RiftCardText.display_name_for(build,record),"score":score,"rarity":RiftAssemblyTheme.rarity(score),"color":RiftAssemblyTheme.tier(score),"art":RiftUiArt.card_key(build,record),"cost":build.inventory.capacity(uid),"stars":int(record.get("stars",0)),"affix_limit":int(record.affix_limit),"affixes":[],"mechanics":RiftAssemblyMechanics.rows(kind,definition)}
	result["definition_id"]=str(record.definition)
	result["definition"]=definition
	for item: Dictionary in record.affixes:
		result.affixes.append(RiftAssemblyAffix.describe(build.catalog.affix_catalog,item,kind))
	if kind=="base":
		var sockets: Array[String]=build.sockets(uid)
		result["ordinal"]=build.base_ids().find(uid)+1
		result["sockets"]=sockets
		result["capacity"]=capacity(build,uid,sockets)
		result["strategy"]=str(record.fire_strategy) if not sockets.is_empty() else ""
		result["magazine"]=RiftAffixCatalog.effect_map(build.affixes(uid))
		var colors: Array=[]
		for ammo: String in sockets:
			colors.append(Color("685846") if ammo.is_empty() else RiftAssemblyTheme.tier(int(build.inventory.card(ammo).score)))
		result["slot_colors"]=colors
	else:
		result["damage"]=int(definition.damage)
		var owner: Dictionary=owners.get(uid,{}) # 以真实槽位决定归属，独立弹药不显示装配图案。
		result["owner"]=owner_name(build,owner)
		result["equipped"]=not owner.is_empty()
		if not owner.is_empty():
			var base_uid: String=str(owner.base) # 同物种实例可用编号区分。
			result["mount"]={
				"art":RiftUiArt.card_key(build,build.inventory.card(base_uid)),
				"name":base_name(build,base_uid),
				"slot":int(owner.slot)+1,
			}
	return result

static func book(state: RiftRunState,index: int) -> Dictionary:
	if state==null or index<0 or index>=state.data.books.size(): return {}
	var item: Dictionary=state.data.books[index]
	var catalog: RiftAffixCatalog=state.rules.build_catalog.affix_catalog
	var affix: Dictionary=RiftAssemblyAffix.describe(catalog,item,"book")
	affix["kind"]="book"
	affix["art"]="book"
	affix["index"]=index
	return affix
