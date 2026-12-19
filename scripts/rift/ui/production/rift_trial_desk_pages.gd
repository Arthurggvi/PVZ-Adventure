## 可翻的实物簿页；左页浏览，右页只读当前项。所有操作和滚动使用原生控件。
extends Control

## 契约状态及对应展示文案来自同一只读投影。
const Readout = preload("res://scripts/rift/ui/production/rift_trial_desk_model.gd")

## [signal closed] 返回同一张桌面。
signal closed
## [param related] 当前条目是否关联普通或精英战斗，[param glyph] 桌上印记的语义。
signal reading(related: bool, glyph: String)

## 实物图和两页内容共用的设计尺寸。
const EXTENT := Vector2(1080, 720)
## 契约册的摊开纸纹和书边。
const PAPER := "res://assets/rift/ui/trial_ledger.webp"
## 商店同一工艺的封皮只在翻开时掠过。
const COVER := "res://assets/rift/ui/commerce/v3/handheld/cotton_cover.webp"
## 与构筑背包共用墨色衬线体，并为未来条目保留回退。
const FACE := "res://assets/rift/ui/fonts/RiftSatchelSerif.otf"
## 高对比深橄榄用于纸上正读。
const INK := Color("282d23")
## 说明墨色较轻，仍然在浅纸上可读。
const MUTED := Color("555945")
## 封存采用褐红且有文字，灰阶也能辨认。
const SEALED := Color("754432")

## 两种只读记录，打开后不重取房间或事件分支。
var _sections: Array[Array]
## 当前左页类别。
var _section := 0
## 左页可选择的试炼或合同。
var _rows: VBoxContainer
## 左页滚动区保留键盘时的自动定位。
var _index: ScrollContainer
## 右页独立滚动，长条件不拉高整个实物。
var _detail: ScrollContainer
## 右页墨迹内容随切项短暂换页。
var _detail_text: VBoxContainer
## 两枚页签留在原位，换类后保持焦点。
var _tabs: Array[Button] = []
## 左页记录的同一组按钮。
var _entries: Array[Button] = []
## 右上返回，允许键盘直接落焦。
var close_button: Button
## 页签、条目和返回的墨迹层。
var ink: Control
## 纸张实物图，仅本次阅读期间持有。
var _paper: Texture2D
## 压纹封皮，随开合显示。
var _cover: Texture2D
## 原温室牌桌的同方向接触影。
var _shadow: Texture2D
## 当前开合比，零是闭册，一为完整摊开。
var _opening := 0.0
## 同一详情区域最多一个入页补间。
var _reading_motion: Tween

## 打开书册前可在当前桌面读取的小批资源。
static func paper_paths() -> PackedStringArray:
	return PackedStringArray([PAPER,COVER,FACE,RiftRouteConfig.texture_path("shadow"),RiftRouteConfig.ART+"RiftSerif.otf"])

## 准备共用的纸面、封皮和文字层；具体试炼或旅程内容可独立排版。
func prepare_paper() -> void:
	size = EXTENT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_paper = load(PAPER) as Texture2D
	_cover = load(COVER) as Texture2D
	_shadow = RiftRouteConfig.texture("shadow")
	ink = Control.new()
	ink.size = EXTENT
	ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := load(FACE).duplicate() as FontFile # 回退只属于本册，不改共享字体资源。
	face.fallbacks = [RiftRouteConfig.font()]
	ink.theme = Theme.new()
	ink.theme.default_font = face
	add_child(ink)

## [param sections] 两组由实际状态投影出的阅读内容。
func setup(sections: Array[Array]) -> void:
	_sections = sections
	prepare_paper()
	var tabs := HBoxContainer.new() # 两枚压在第一页上的页签。
	tabs.position = Vector2(67, 66)
	tabs.size = Vector2(436, 62)
	tabs.add_theme_constant_override("separation", 12)
	ink.add_child(tabs)
	for group: int in _sections.size(): # 两类计数只来自可浏览的实际条目。
		var title: String = ["试炼", "奇遇合同"][group] # 空册不显示多余的零项计数。
		var amount: int = _sections[group].size() # 当前类别实际记录数。
		var tab := _button(tabs, title if amount == 0 else "%s  %d" % [title, amount], 31) # 直接切换书页。
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.alignment = HORIZONTAL_ALIGNMENT_CENTER
		tab.pressed.connect(_show_section.bind(group))
		_tabs.append(tab)

	_index = _scroll(Rect2(68, 154, 430, 492))
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 7)
	_index.add_child(_rows)
	_detail = _scroll(Rect2(599, 115, 417, 531))
	_detail_text = VBoxContainer.new()
	_detail_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_text.add_theme_constant_override("separation", 13)
	_detail.add_child(_detail_text)
	close_button = _button(ink, "", 25)
	close_button.position = Vector2(924, 37) if Global.mobile.enabled else Vector2(946, 48)
	close_button.size = Vector2(94, 78) if Global.mobile.enabled else Vector2(71, 64)
	close_button.custom_minimum_size.y = 0
	close_button.icon = RiftRouteConfig.icon("back")
	close_button.expand_icon = true
	close_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_button.add_theme_constant_override("icon_max_width", 55 if Global.mobile.enabled else 42)
	close_button.add_theme_color_override("icon_normal_color", Color("424939"))
	close_button.add_theme_color_override("icon_hover_color", Color("293523"))
	close_button.accessibility_name = Global.localization.revision_text("ui.rift.ui.production.rift_trial_desk_pages.setup", "返回")
	close_button.pressed.connect(closed.emit)
	_show_section(0)

## [param fraction] 封皮跨过折脊后露出左页；静止时无动画更新。
func turn(fraction: float) -> void:
	_opening = fraction
	queue_redraw()

## 两面先有桌上影子，再翻过实物书脊。完整展开时只绘一次纸纹。
func _draw() -> void:
	if _paper == null or _cover == null:
		return
	var hinge: float = EXTENT.x * 0.5 # 页中心也是翻转的实际轴。
	var left: float = hinge * smoothstep(0.45, 0.99, _opening) # 已露出的左页宽度。
	draw_texture_rect(_shadow, Rect2(hinge - left - 44.0, 19.0, hinge + left + 96.0, EXTENT.y + 35.0),
		false, Color(1.0, 1.0, 1.0, 0.86))
	var light := Color(0.95, 0.95, 0.89) # 温室里偏灰绿的窗光。
	if left >= hinge:
		draw_texture_rect(_paper, Rect2(Vector2.ZERO, EXTENT), false, light)
		return
	var source: Vector2 = _paper.get_size() # 裁剪从脊柱外展开，纹理像素随纸面保形。
	var from_x: float = hinge - left # 右页总在书封下方。
	draw_texture_rect_region(_paper, Rect2(from_x, 0.0, EXTENT.x - from_x, EXTENT.y),
		Rect2(source.x * from_x / EXTENT.x, 0.0, source.x * (EXTENT.x - from_x) / EXTENT.x, source.y), light)
	if _opening < 0.5:
		var width: float = (hinge - 13.0) * cos(PI * _opening) # 与视线平行时变成一条书边。
		draw_texture_rect(_cover, Rect2(hinge + 2.0, 18.0, width, EXTENT.y - 38.0), false,
			Color(0.85, 0.89, 0.79).darkened(_opening * 0.34))

## [param area] 页内位置与尺寸，得到只能纵向滚动的阅读区。
func _scroll(area: Rect2) -> ScrollContainer:
	var scroll := ScrollContainer.new() # 超过一页时保留原生键盘、触摸和滚轮。
	scroll.position = area.position
	scroll.size = area.size
	scroll.follow_focus = true
	scroll.scroll_deadzone = 10
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	ink.add_child(scroll)
	var rail := scroll.get_v_scroll_bar() # 细窄的书页边缘标尺。
	var grab := RiftAssemblyTheme.flat(Color("#615c3993"), Color.TRANSPARENT, 3) # 与纸上深墨同色系。
	grab.content_margin_left = 3
	grab.content_margin_right = 3
	rail.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	for skin: StringName in [&"grabber", &"grabber_highlight", &"grabber_pressed"]: # 拖动时不拉亮整本册子。
		rail.add_theme_stylebox_override(skin, grab)
	return scroll

## [param group] 可读类别；重新打开时已签试炼在前。
func _show_section(group: int) -> void:
	_section = group
	for index: int in _tabs.size(): # 分组身份只改变页签的墨底。
		_tabs[index].add_theme_stylebox_override("normal", _rule(index == group))
		_tabs[index].add_theme_color_override("font_color", INK if index == group else MUTED)
	RiftUiStyle.clear(_rows)
	_entries.clear()
	var entries: Array = _sections[group] # 本页的全部真实记录。
	for index: int in entries.size(): # 可滚动，不压缩字号。
		var record: Dictionary = entries[index] # 名称和额外状态绑定同一点击区。
		var item := _button(_rows, "", 30) # 文本由不可点击的内容行排布。
		item.accessibility_name = str(record.name) + (" " + Readout.status_caption(record.status) if record.status == Readout.STATUS_SEALED else "")
		item.pressed.connect(_read.bind(index, true))
		var line := HBoxContainer.new() # 左图标、名称与右侧封存标记。
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_constant_override("separation", 13)
		item.add_child(line)
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 12.0
		line.offset_right = -12.0
		var symbol := RiftAssemblyGlyph.icon(line, str(record.ink), 31) # 与详情实际机制对应。
		symbol.tint = SEALED if record.status == Readout.STATUS_SEALED else MUTED
		var nameplate := _words(line, str(record.name), 31) # 过长卡名可在右页完整阅读。
		nameplate.autowrap_mode = TextServer.AUTOWRAP_OFF
		nameplate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nameplate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		nameplate.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if record.status == Readout.STATUS_SEALED:
			var state := _words(line, Readout.status_caption(record.status), 23, SEALED) # 与左侧图形共同表达停用状态。
			state.autowrap_mode = TextServer.AUTOWRAP_OFF
			state.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_entries.append(item)
	_index.set_deferred("scroll_vertical", 0)
	_read(0, true)

## [param index] 条目下标，[param animate] 点选时纸上的墨迹错开出现。
func _read(index: int, animate: bool) -> void:
	RiftUiStyle.clear(_detail_text)
	var entries: Array = _sections[_section] # 同一次页签状态。
	if entries.is_empty():
		_empty()
		reading.emit(false, "defense")
		return
	for row: int in _entries.size(): # 选中的纸行和原生焦点互不捆绑。
		_entries[row].add_theme_stylebox_override("normal", _rule(row == index))
	var record: Dictionary = entries[index] # 仍使用签署时的单份真实数值。
	_words(_detail_text, str(record.name), 48)
	_words(_detail_text, Readout.status_caption(record.status), 25, SEALED if record.status == Readout.STATUS_SEALED else MUTED)
	for metric: Dictionary in record.metrics: # 数字右侧对齐，逐行和含义对应。
		_measure(metric)
	if not str(record.note).is_empty():
		_words(_detail_text, str(record.note), 29, MUTED)
	if int(record.floor) > 0:
		_words(_detail_text, "%d 层签署" % int(record.floor), 23, MUTED)
	_detail.set_deferred("scroll_vertical", 0)
	reading.emit(bool(record.related), str(record.ink))
	if animate:
		_ink_arrival()

## 未签署时空出来的纸面只保留一枚淡印和短状态。
func _empty() -> void:
	var air := Control.new() # 将单一状态放进右页中央。
	air.custom_minimum_size.y = 135
	_detail_text.add_child(air)
	var emblem := TextureRect.new() # 沿用路线的试炼图案。
	emblem.texture = RiftRouteConfig.icon("trial")
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.custom_minimum_size = Vector2(116, 116)
	emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	emblem.modulate = Color("#4c533855")
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_text.add_child(emblem)
	var text := _words(_detail_text, "暂无试炼" if _section == 0 else "暂无合同", 35, MUTED) # 无需读整段才能确认状态。
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ink_arrival()

## [param metric] 读数与机制；允许长名称在自己的区域换行。
func _measure(metric: Dictionary) -> void:
	var row := HBoxContainer.new() # 每行的大数字、短标题与语义图形。
	row.custom_minimum_size.y = 61
	row.add_theme_constant_override("separation", 13)
	_detail_text.add_child(row)
	var glyph := RiftAssemblyGlyph.icon(row, str(metric.glyph), 37) # 深色线稿印在纸上。
	glyph.tint = MUTED
	var nameplate := _words(row, str(metric.label), 29) # 数额旁边的真正机制名称。
	nameplate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nameplate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var figure := _words(row, str(metric.value), 38, INK) # 成组数字在同一列，不拆开符号、数字与单位。
	figure.autowrap_mode = TextServer.AUTOWRAP_OFF
	figure.custom_minimum_size.x = 92
	figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	figure.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var line := ColorRect.new() # 薄薄一行墨线，避免长清单黏成一段。
	line.color = Color("#69614143")
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_text.add_child(line)

## 单次翻看墨迹的淡接从当前进度接住连续快速点击。
func _ink_arrival() -> void:
	if _reading_motion != null and _reading_motion.is_valid():
		_reading_motion.kill()
	_reading_motion = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_detail_text.modulate.a = 0.61
	_reading_motion.tween_property(_detail_text, "modulate:a", 1.0, 0.19)

## [param host] 纸面行，[param text] 可读文本，[param px] 设计字号，[param tint] 墨色。
func _words(host: Control, text: String, px: int, tint: Color = INK) -> Label:
	var label := RiftUiStyle.label(host, text, Global.mobile.font_size(px, maxi(px, 26), maxi(px, 35)), tint) # 与原页相同的字级及输入透传。
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing", 6)
	return label

## [param host] 页内宿主，[param text] 原生按钮文本，[param px] 设计字号。
func _button(host: Control, text: String, px: int) -> Button:
	var button := Button.new() # 鼠标、触屏和键盘共用一个落点。
	button.text = text
	button.custom_minimum_size.y = 76.0 if Global.mobile.enabled else 67.0
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", Global.mobile.font_size(px, px, 35))
	for state: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]: # 同一种墨色。
		button.add_theme_color_override(state, INK)
	button.add_theme_stylebox_override("normal", _rule(false))
	button.add_theme_stylebox_override("hover", _rule(true))
	button.add_theme_stylebox_override("pressed", _rule(true))
	button.add_theme_stylebox_override("focus", _rule(false, true))
	host.add_child(button)
	return button

## [param selected] 浅墨压痕，[param focus] 保留可见的键盘焦点。
func _rule(selected: bool, focus: bool = false) -> StyleBoxFlat:
	var style := RiftAssemblyTheme.flat(Color("#72754a24") if selected else Color.TRANSPARENT,
		Color("#596342") if focus or selected else Color("#6c624638"), 5) # 空白行只留细下划线。
	style.set_border_width_all(1 if focus else 0)
	style.border_width_bottom = 2 if selected or focus else 1
	return style
