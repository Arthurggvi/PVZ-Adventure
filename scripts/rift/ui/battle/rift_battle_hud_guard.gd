## 原生模态与新工具层的场景内交接，不接管原生暂停或场景加载。
extends RefCounted
class_name RiftBattleHudGuard
## [param hud] 当前HUD；模态出现立即清掉在途手势，关闭后原位恢复。
static func synchronize(hud: RiftBattleHud) -> bool:
	var blocked: bool=hud._port.modal_open() # 原生模态与暂停原因共同确认。
	if blocked and hud._surface.visible:
		hud._cancel_touch()
		hud._cancel()
		hud._header.lock_input(false)
		hud._quick.dismiss()
		if hud._pointer!=null: hud._pointer.cancel_gesture()
		hud._surface.hide()
	elif not blocked and not hud._surface.visible:
		hud._surface.show()
	return blocked
## [param hud] 当前工具，[param message] 权威回执，[param finished] 是否已结束；终局清手势，文字只决定恢复图形。
static func receipt(hud: RiftBattleHud,message: String,finished: bool) -> void:
	if finished and hud._pointer!=null: hud._pointer.cancel_gesture()
	if finished and RiftBattleHudReceipt.recover(hud,message): return
	var retrying: bool="保存失败" in message or "返回失败" in message or "未保存" in message or "重试" in message # 与正常战败的生命损失区分。
	hud._retry.visible=finished
	hud._retry.glyph="retry" if retrying else "back"
	hud._retry.ink=RiftBattleSkin.NEGATIVE if retrying else RiftBattleSkin.TEXT
	hud._retry.set_hint("重试" if retrying else "继续前进",message)
	hud._retry.queue_redraw()
