## 轻量战果和HUD的场景内连接：只有成功保存的结构化回执才显示已获奖励。
extends RefCounted
class_name RiftBattleHudReceipt
## [param hud] 当前单场视图；继续仍进入原运行时返回事务。
static func mount(hud: RiftBattleHud) -> void:
	hud._result=RiftBattleResult.new()
	hud._surface.add_child(hud._result)
	hud._result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud._result.continue_requested.connect(hud.exit_requested.emit)
	hud._result.inspected.connect(_inspect.bind(hud))
	hud._result.inspection_ended.connect(hud._dismiss_tip)
## [param hud] 当前视图，[param receipt] 事务成功后的实际所得；不自动切走。
static func present(hud: RiftBattleHud,receipt: Dictionary) -> void:
	hud._cancel()
	hud._quick.dismiss()
	_retire_header(hud)
	if hud._pointer!=null: hud._pointer.cancel_gesture()
	hud._retry.hide()
	hud._result.set_meta(&"saved_receipt",true)
	hud._result.present(receipt,hud._build)
## [param hud] 当前视图，[param message] 权威恢复回执；不将未落盘结果当成已发放奖励。
static func recover(hud: RiftBattleHud,message: String) -> bool:
	if "未保存" in message or "保存失败" in message:
		_retire_header(hud)
		hud._result.set_meta(&"saved_receipt",false)
		hud._result.saving_failed(message)
		hud._retry.hide()
		return true
	if hud._result.visible and bool(hud._result.get_meta(&"saved_receipt",false)):
		hud._retry.hide()
		if "返回失败" in message or "重试" in message: hud._result.allow_retry(message)
		return true
	return false
## [param data] 真实奖励详情，[param rect] 物件位置，[param hud] 单一浮签宿主；终局只读查看单独放行。
static func _inspect(data: Dictionary,rect: Rect2,hud: RiftBattleHud) -> void:
	hud._tip.show_content(str(data.get("title","")),str(data.get("body","")),rect,data.get("detail",{}))
## [param hud] 战斗结束后收起失效操作栏，把视觉焦点交给实际战果。
static func _retire_header(hud: RiftBattleHud) -> void:
	if bool(hud._header.get_meta(&"receipt_retired",false)): return
	hud._header.set_meta(&"receipt_retired",true)
	var fade: Tween=hud._header.create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS) # 不受结算暂停阻断。
	fade.tween_property(hud._header,"modulate:a",0.0,0.16)
	fade.tween_callback(hud._header.release_receipt_contents)
