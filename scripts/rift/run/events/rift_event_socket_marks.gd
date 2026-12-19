## 已揭晓数量的槽位刻印：每次选择一个真实空刻印槽；不消费永久弹药卡。
extends RefCounted
class_name RiftEventSocketMarks

static func options(build: RiftBuildState) -> Array[String]:
	var result: Array[String]=[]
	for uid: String in build.base_ids():
		if RiftEventMirrors.locked(build.inventory,uid):
			continue
		var card: Dictionary=build.inventory.card(uid)
		if int(card.slot_count)<1:
			continue
		var marks: Dictionary=card.get("event_mods",{}).get("socket_affixes",{})
		for index: int in int(card.slot_count):
			if not marks.has(str(index)):
				result.append("%s:%d"%[uid,index])
	return result

static func apply(state: RiftRunState,args: Dictionary) -> bool:
	var pending: Dictionary=state.data.event.pending
	var key: String=str(args.get("socket",""))
	if key not in options(state.build):
		return false
	var uid: String=key.get_slice(":",0)
	var index: String=key.get_slice(":",1)
	var marks: Dictionary=state.build.inventory.card(uid).get("event_mods",{}).get("socket_affixes",{}).duplicate(true)
	marks[index]=pending.book.duplicate(true)
	if not state.build.inventory.apply_event_mods(uid,{"socket_affixes":marks}):
		return false
	state.data.event.receipt.append("%s 第%d槽已刻印。"%[uid,int(index)+1])
	pending.left=int(pending.left)-1
	if int(pending.left)==0:
		state.data.event.pending={}
	return true

static func valid(state: RiftRunState,pending: Dictionary,effect: Dictionary) -> bool:
	if pending.size()!=3 or not PlantCardInstance.is_positive_integer(pending.get("left")) or int(pending.left)>int(effect.count) or not state.valid_book(pending.get("book")) or state.rules.build_catalog.affix_catalog.resolve([pending.book],"projectile")==null or options(state.build).size()<int(pending.left):
		return false
	pending.left=int(pending.left)
	pending.book={"id":str(pending.book.id),"quality":int(pending.book.quality)}
	return true
