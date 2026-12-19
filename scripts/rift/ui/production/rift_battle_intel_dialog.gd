## 备战敌军情报对话框，只持有当前冻结情报字符串。
extends RefCounted
class_name RiftBattleIntelDialog

## [param host] 当前HUD，[param detail] 真实敌军计划，[param close] 关闭回调。
static func open(host: Node,detail: String,close: Callable) -> AcceptDialog:
	var dialog:=AcceptDialog.new()
	dialog.title="敌军情报"
	host.add_child(dialog)
	var scroll:=ScrollContainer.new() # 原生滚动区只容纳敌军情报，关闭按钮始终在外部。
	scroll.custom_minimum_size=Vector2(520,215) if Global.mobile.enabled else Vector2(620,370)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	dialog.add_child(scroll)
	var label:=RiftUiStyle.label(scroll,detail,Global.mobile.font_size(23,23)) # 保留敌军计划原本的先后次序。
	if Global.mobile.enabled:
		dialog.ok_button_text = Global.localization.text("mobile.close", "关闭")
		Global.mobile.style_dialog(dialog, Vector2(846, 458))
		label.add_theme_color_override("font_color", Color("392518"))
		label.add_theme_constant_override("line_spacing", 6)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		label.custom_minimum_size.x=580
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	dialog.confirmed.connect(close)
	dialog.canceled.connect(close)
	dialog.popup_centered_ratio(0.85)
	RiftUiFeedback.reveal(scroll,0.14)
	RiftUiFeedback.cue(host,"page")
	return dialog
