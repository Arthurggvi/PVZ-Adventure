## 为原生确认窗口提供手持版排版，按钮、返回键与业务回调仍归 AcceptDialog。
extends Node

## 与背包、设置和阅读页共用纸面与木框按钮。
const Art := preload("res://scripts/adventure/ui/inventory_skin.gd")
## 抬头在嵌入式 Window 的内容矩形上方，安全区必须留出这一段高度。
const TITLE := 56
## 由原界面持有，关闭或释放窗口不会留下独立的业务状态。
var _window: AcceptDialog
## 不含标题栏的推荐内容尺寸，按安全区收缩。
var _design: Vector2
## 输入框使用主视口中的原生键盘高度，失焦时恢复居中。
var _editor: LineEdit

## 接入已组装好的 [param dialog]，[param design] 为内容尺寸，[param destructive] 给不可撤销按钮使用警示色。
## 仅包含输入行的窗口传入 [param editor]，原有提交及取消信号无需改接。
func attach(dialog: AcceptDialog, design: Vector2, destructive: bool, editor: LineEdit) -> void:
	_window = dialog
	_design = design
	_editor = editor
	dialog.add_child(self)
	dialog.wrap_controls = false
	dialog.unresizable = true
	dialog.dialog_autowrap = true
	if dialog.title.is_empty() or dialog.title == "Alert!":
		dialog.title = Global.localization.text("mobile.notice", "提示")
	if dialog.ok_button_text in ["", "OK"]:
		dialog.ok_button_text = Global.localization.text("mobile.ok", "确定")
	var header := StyleBoxFlat.new() # 嵌入窗口的原生标题和关闭按钮绘制在上沿。
	header.bg_color = Color("432b1c")
	header.border_color = Color("c99d5b")
	header.set_border_width_all(2)
	header.set_corner_radius_all(13)
	header.expand_margin_top = TITLE
	header.shadow_size = 14
	header.shadow_color = Color("00000070")
	for style: String in ["embedded_border", "embedded_unfocused_border"]: # 下拉框打开时维持原有边框。
		dialog.add_theme_stylebox_override(style, header)
	dialog.add_theme_constant_override("title_height", TITLE)
	dialog.add_theme_constant_override("close_h_offset", 34)
	dialog.add_theme_constant_override("close_v_offset", TITLE / 2 + 8)
	dialog.add_theme_color_override("title_color", Color("ffedc6"))
	dialog.add_theme_font_override("title_font", load("res://assets/fonts/方正少儿_GBK.ttf"))
	dialog.add_theme_font_size_override("title_font_size", Global.mobile.font_size(18, 25, 32))
	var paper := StyleBoxFlat.new() # 长正文采用浅色无花纹纸面，避免纸张斑点与标点混淆。
	paper.bg_color = Color("faebcb")
	paper.border_color = Color("ad834c")
	paper.set_border_width_all(3)
	paper.set_content_margin_all(24)
	dialog.add_theme_stylebox_override("panel", paper)
	dialog.add_theme_constant_override("buttons_separation", 14)
	dialog.add_theme_constant_override("buttons_min_width", roundi(164.0 * Global.mobile.ui_scale))
	dialog.add_theme_constant_override("buttons_min_height", roundi(58.0 * Global.mobile.ui_scale))
	var copy := dialog.get_label() # 沿用原生标签，失败重试可直接更新原有 dialog_text。
	copy.add_theme_color_override("font_color", Color("382515"))
	copy.add_theme_font_override("font", ThemeDB.fallback_font)
	copy.add_theme_font_size_override("font_size", Global.mobile.font_size(16, 22, 32))
	copy.add_theme_constant_override("line_spacing", 5)
	copy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	copy.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(dialog.get_ok_button(), "action_danger" if destructive else "action_confirm")
	if dialog is ConfirmationDialog:
		if dialog.cancel_button_text in ["", "Cancel"]:
			dialog.cancel_button_text = Global.localization.text("mobile.cancel", "取消")
		_button(dialog.get_cancel_button(), "action_neutral")
	if is_instance_valid(_editor):
		_editor.add_theme_font_size_override("font_size", Global.mobile.font_size(16, 25, 32))
		_editor.custom_minimum_size.y = 56
		_editor.add_theme_stylebox_override("normal", Art.texture_style("controls/filter_field.png", 12))
		_editor.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		_editor.add_theme_color_override("font_color", Color("382719"))
		_editor.add_theme_color_override("font_placeholder_color", Color("785d42"))
		_editor.add_theme_color_override("caret_color", Color("382719"))
		Global.mobile.watch_keyboard(_editor, _fit)
	Global.mobile.shade_window(dialog)
	Global.mobile.layout_changed.connect(_fit)
	dialog.visibility_changed.connect(_fit)

## [param button] 是窗口已有操作，[param skin] 决定确认、取消或危险色。焦点框沿用贴图。
func _button(button: Button, skin: String) -> void:
	Art.style_action(button, "buttons/" + skin)
	button.add_theme_font_override("font", ThemeDB.fallback_font)
	button.add_theme_font_size_override("font_size", Global.mobile.font_size(16, 22, 29))

## 原生 popup 初次定位后，把含标题的整体放回安全区。极矮键盘优先保证输入行可见。
func _fit() -> void:
	if not _window.visible or not _window.is_inside_tree():
		return
	var area: Rect2 = Global.mobile.safe_rect(12) # 键盘和屏幕遮挡统一换回根视口坐标。
	if is_instance_valid(_editor) and _editor.has_focus():
		area.size.y = minf(area.size.y, Global.mobile.keyboard_top() - area.position.y)
	var extent := _design.min(area.size - Vector2(0, TITLE)) # 下拉列表与长篇情报各自负责滚动。
	if is_instance_valid(_editor):
		extent.y = maxf(extent.y, 166)
	elif not _window.dialog_text.is_empty():
		var copy := _window.get_label() # 考虑翻译、字号与两侧留白，保证短提示不与按钮重叠。
		if copy.get_parent() == _window:
			# 让原生内容区裁剪长错误。保留原有 Label，后续重试修改 dialog_text 仍会即时更新。
			var scroll := preload("res://scripts/ui/content_scroll.gd").new() # 直接复用已有的滚动手势与滑块。
			_window.add_child(scroll)
			copy.reparent(scroll, false)
			copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			copy.size_flags_vertical = Control.SIZE_EXPAND_FILL
			copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_window.about_to_popup.connect(scroll.set_v_scroll.bind(0))
		var font := copy.get_theme_font("font") # 使用实际渲染文字的字体度量。
		var px := copy.get_theme_font_size("font_size") # 原生 Label 的有效字号。
		var printed := font.get_multiline_string_size(copy.text, HORIZONTAL_ALIGNMENT_CENTER, extent.x - 52, px) # 避开纸边。
		extent.y = minf(area.size.y - TITLE, maxf(extent.y, 136 + printed.y * 1.18))
	_window.size = Vector2i(extent)
	var origin := area.get_center() - (Vector2(_window.size) - Vector2(0, TITLE)) * 0.5 # 内容原点不包含抬头。
	origin.y = maxf(area.position.y + TITLE, origin.y)
	_window.position = Vector2i(origin.round())
