## 当前页的真实教学目标；不拥有库存，也不读取控制器的私有字段。
extends RefCounted

static func refresh(stage: RiftAssemblyStage, collection: RiftAssemblyCollection,
		build: RiftBuildState, uid: String, kind: String, can_equip: Callable,
		visible: Callable, projectile_visible: Callable) -> void:
	if not is_instance_valid(stage) or not stage.is_inside_tree():
		return
	if kind == "projectile":
		RiftTutorialCue.complete(stage, "rift_inventory")
		var equipped: Array[String] = build.sockets(uid)
		for index: int in mini(equipped.size(), stage._slots.size()):
			var accepts := func(ammo: String): return ammo != equipped[index] and can_equip.call(index, ammo)
			var source: RiftAssemblyDrag = collection.visible_projectile_for(accepts)
			if source != null:
				RiftTutorialCue.offer(stage, "rift_equip", "拖入弹槽", [source, stage._slots[index]], true, projectile_visible)
				return
	elif kind == "base":
		RiftTutorialCue.offer(stage, "rift_inventory", "点选弹药", [collection._tabs.get("projectile")], false, visible)
		return
	RiftTutorialCue.clear(stage)
