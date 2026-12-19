## 装配候选：只复制真实账本，确保弹药唯一归属，不触碰部署及存档。
extends RefCounted
class_name RiftEquipmentCandidate

static func create(sockets: Dictionary,inventory: RiftCardInventory,uid: String,slot: int,projectile: String) -> Dictionary:
	if not sockets.has(uid) or slot<0 or slot>=sockets[uid].size() or (not projectile.is_empty() and not inventory.has_card(projectile,"projectile")):
		return {}
	var candidate: Dictionary=sockets.duplicate(true)
	if not projectile.is_empty():
		for other: String in candidate:
			var previous: int=candidate[other].find(projectile)
			if previous>=0: candidate[other][previous]=""
	candidate[uid][slot]=projectile
	return candidate
