## 正式 HUD 的原始触屏落点路由。鼠标原生拖放及触点复用相同候选与业务提交。
extends RefCounted

static func _local(control: Control,point: Vector2) -> Vector2:
	return control.get_global_transform_with_canvas().affine_inverse()*point

static func _contains(control: Control,point: Vector2) -> bool:
	return is_instance_valid(control) and control.is_visible_in_tree() and Rect2(Vector2.ZERO,control.size).has_point(_local(control,point))

## [param commit] 仅在本次触点释放时为真；任何预览均不得修改构筑。
static func route(hud: RiftBattleHud,point: Vector2,payload: Dictionary,commit: bool) -> bool:
	var port: RiftBattleUiPort = hud._port
	if not is_instance_valid(hud) or port==null or port.finished() or port.modal_open() or not point.is_finite() or int(payload.get("rift_scope",-1))!=hud.get_instance_id():
		return false
	var quick: RiftBattleQuickEquip = hud._quick
	var kind: String = str(payload.get("kind",""))
	# 装配托盘在棋盘之上，任何不可用槽位都不得穿透到棋盘。
	if _contains(quick,point):
		if not port.can_edit_loadout() or quick._closing or quick._retired:
			return false
		if kind in ["ammo","slot"]:
			for slot: RiftBattleSlot in quick.slots:
				if not _contains(slot,point):
					continue
				var local: Vector2 = _local(slot,point)
				var allowed: bool = slot._can_drop_data(local,payload)
				if not commit or not allowed:
					return allowed
				var base: String = slot.base_uid
				var index: int = slot.socket
				slot._drop_data(local,payload)
				var sockets: Array[String] = port.build.sockets(base)
				return index>=0 and index<sockets.size() and sockets[index]==str(payload.uid)
			if _contains(quick._unload,point):
				var local: Vector2 = _local(quick._unload,point)
				var allowed: bool = quick._unload._can_drop_data(local,payload)
				if not commit or not allowed:
					return allowed
				var owner: String = str(payload.owner)
				var index: int = int(payload.slot)
				quick._unload._drop_data(local,payload)
				var sockets: Array[String] = port.build.sockets(owner)
				return index>=0 and index<sockets.size() and sockets[index].is_empty()
		if quick._quoted>=0:
			quick._restore_capacity()
		return false
	if quick._quoted>=0:
		quick._restore_capacity()
	var header: RiftBattleHeader = hud._header
	if header._has_point(_local(header,point)):
		if not header._can_drop_data(_local(header,point),payload):
			return false
		return port.recall(str(payload.uid)) if commit else true
	var pointer: RiftBattlePointer = hud._pointer
	if not pointer._has_point(_local(pointer,point)):
		return false
	return pointer.commit_drop(point,payload) if commit else pointer.preview_drop(point,payload)
