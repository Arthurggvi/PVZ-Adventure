## 保留原选卡板和拖放逻辑，只调整模板的格数、间距及原按钮的热区。
extends RefCounted

## 卡片本身使用 50 × 70 的原有局部坐标，候选页等比显示。
const COLUMNS := 6
## 预留上下操作栏。每一页与最后一页仍使用填满的 GridContainer。
const ROWS := 4

## 缩减 [param grid] 的空占位，后续所有页面的容量与可见格数都来自此模板。
## [param imitate] 标识模仿者子窗口，沿用独立页眉和页脚。
static func prepare_grid(grid: GridContainer, imitate: bool) -> void:
	while grid.get_child_count() > COLUMNS * ROWS:
		var extra := grid.get_child(-1) # 只清理模板中多余的空格，不接触已实例化的卡。
		grid.remove_child(extra)
		extra.queue_free()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size = Vector2(330, 298)
	grid.scale = Vector2.ONE * 1.29
	grid.position = Vector2(44, 49) if imitate else Vector2(20, 59)

## [param tray] 的容量已确定。单页省去翻页按钮，把空位留给长按提示。
static func arrange(tray: Control) -> void:
	_button(tray.get_node("CancalCardButton"), Rect2(11, 5, 145, 48))
	_button(tray.get_node("LastPageButton"), Rect2(241, 5, 102, 48))
	_button(tray.get_node("NextPageButton"), Rect2(351, 5, 103, 48))
	_button(tray.get_node("TextureButton"), Rect2(53, 449, 201, 54))
	_button(tray.get_node("ReCardButton"), Rect2(276, 449, 161, 54))
	tray.get_node("CancalCardButton/Label").text = Global.localization.text("mobile.card_clear", "清空已选")
	tray.get_node("ReCardButton/Label").text = Global.localization.text("mobile.card_previous", "上次阵容")
	var page: Label = tray.get_node("LabelPage") # 计数始终与原脚本的实际页码一致。
	page.label_settings = null
	page.add_theme_color_override("font_color", Color("fff1c5"))
	_badge(page)
	page.position = Vector2(160, 9)
	page.size = Vector2(77, 40)
	page.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_theme_font_size_override("font_size", Global.mobile.font_size(16, 18, 20))
	if tray.all_show_page.size() <= 1:
		tray.get_node("LastPageButton").hide()
		tray.get_node("NextPageButton").hide()
		if not tray.adventure_candidates.is_empty():
			var hint := Label.new() # 仅在有真实背包记录的卡面提示完整阅读手势。
			hint.text = Global.localization.text("mobile.card_hold", "长按卡片看详情")
			_badge(hint)
			hint.position = Vector2(245, 9)
			hint.size = Vector2(206, 40)
			hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			hint.add_theme_color_override("font_color", Color("ffebbb"))
			hint.add_theme_font_size_override("font_size", Global.mobile.font_size(16, 18, 21))
			tray.add_child(hint)
	if tray.card_imitater.visible:
		var panel: Control = tray.get_node("AllImitaterCard/Panel") # 避开顶部标题和最后一排。
		_button(panel.get_node("ImitaterLastPageButton"), Rect2(115, 457, 132, 58))
		_button(panel.get_node("ImitaterNextPageButton"), Rect2(269, 457, 132, 58))
	else:
		tray.get_node("ImitaterBG").hide()

## 用深色底板隔开 [param label] 和托盘原画的横接缝。
static func _badge(label: Label) -> void:
	var backing := StyleBoxFlat.new() # 保留旧木色调，弱化手势说明的对比度。
	backing.bg_color = Color("45200ff5")
	backing.set_corner_radius_all(8)
	label.add_theme_stylebox_override("normal", backing)
	label.add_theme_font_override("font", ThemeDB.fallback_font)

## 让原有 [param button] 的显示与输入共用 [param bounds]，移除为桌面小图生成的像素遮罩。
static func _button(button: TextureButton, bounds: Rect2) -> void:
	button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_SCALE
	button.texture_click_mask = null
	button.position = bounds.position
	button.size = bounds.size
	var caption := button.get_node_or_null("Label") as Label # 开战按钮的题字已包含在原画中。
	if caption != null:
		caption.add_theme_font_override("font", ThemeDB.fallback_font)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.add_theme_font_size_override("font_size", Global.mobile.font_size(15, 18, 21))
		caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

## [param price] 仍读取原卡片的实时费用，在原标签范围加高底板，留出最多四位数字。
static func fit_cost(price: Label) -> void:
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	price.offset_top = -22
	price.offset_bottom = -2
	price.offset_left = 2
	price.offset_right = -2
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 特殊关卡会在装饰卡框时换上浅色文字。用原生 LabelSettings 把移动端费用固定为深字浅底。
	var face := LabelSettings.new() # 只改变这张费用标签，不影响卡牌遮罩或关卡字体。
	face.font = ThemeDB.fallback_font
	face.font_size = Global.mobile.font_size(10, 14, 16)
	face.font_color = Color("352610")
	price.label_settings = face
	var plaque := StyleBoxFlat.new() # 与出战卡槽底部的阳光总数对应。
	plaque.bg_color = Color("fff0b7")
	plaque.border_color = Color("977740")
	plaque.set_border_width_all(1)
	plaque.set_corner_radius_all(3)
	price.add_theme_stylebox_override("normal", plaque)
	price.move_to_front()
