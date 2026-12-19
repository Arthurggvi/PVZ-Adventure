## 镜像组约束及培养同步；镜像不是可消耗材料。库存是唯一持久化权威。
extends RefCounted
class_name RiftEventMirrors

static func root(inventory: RiftCardInventory,uid: String) -> String:
	return str(inventory.card(uid).get("event_mods",{}).get("mirror_root",uid))

static func members(inventory: RiftCardInventory,uid: String) -> Array[String]:
	var result: Array[String]=[]
	var main: String=root(inventory,uid)
	for other: String in inventory.ids("base")+inventory.ids("projectile"):
		if root(inventory,other)==main:
			result.append(other)
	return result

static func locked(inventory: RiftCardInventory,uid: String) -> bool:
	return root(inventory,uid)!=uid or members(inventory,uid).size()>1

## 读档必须证明根卡存在、没有环、培养状态一致。
static func valid(inventory: RiftCardInventory) -> bool:
	for uid: String in inventory.ids("base")+inventory.ids("projectile"):
		var card: Dictionary=inventory.card(uid)
		var main: String=root(inventory,uid)
		if uid==main:
			if card.get("event_mods",{}).has("mirror_root"):
				return false
			continue
		var original: Dictionary=inventory.card(main)
		if original.is_empty() or root(inventory,main)!=main or card.kind!=original.kind or card.definition!=original.definition or card.stars!=original.stars or card.affixes!=original.affixes or card.affix_limit!=original.affix_limit or card.get("slot_count",0)!=original.get("slot_count",0):
			return false
	return true

## 镜像保留基础属性和当前培养，但自身不携带再次复制资格。
static func create(build: RiftBuildState,uid: String,count: int) -> bool:
	if count<1 or count>3 or locked(build.inventory,uid):
		return false
	var card: Dictionary=build.inventory.card(uid)
	if card.is_empty():
		return false
	for index: int in count:
		var copy: Dictionary=card.duplicate(true)
		var mods: Dictionary=copy.get("event_mods",{})
		mods["mirror_root"]=uid
		copy["event_mods"]=mods
		copy.progress={}
		if RiftCommerceInventory.grant(build,copy).is_empty():
			return false
	return true
