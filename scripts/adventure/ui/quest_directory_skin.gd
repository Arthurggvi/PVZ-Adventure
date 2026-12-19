## 任务目录的字体、纹章和共享样式。
extends VBoxContainer

const INK := Color("48321e")
const MUTED := Color("795d3e")
const ARCHIVE := Color("8a785d")
const CLAIM := Color("3e6339")
const ACCENT := Color("a47437")
const RULE := Color(0.46, 0.32, 0.16, 0.24)
const GROUP_HEIGHT := 36
const ROW_HEIGHT := 43

## 行样式在目录内复用。
var _styles: Dictionary = {}

## 使用原生 Button 的焦点和触摸语义，文字由无鼠标拦截的子布局绘制。
static func _button(caption: String, height: int) -> Button:
	var button := Button.new()
	button.text = caption
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.custom_minimum_size.y = height
	if Global.mobile.enabled:
		button.custom_minimum_size.y = 61 if height == GROUP_HEIGHT else 69
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 20)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Color.TRANSPARENT)
	button.add_theme_constant_override("outline_size", 0)
	return button

static func _content(button: Button, left: int, right: int) -> HBoxContainer:
	var content := HBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 7)
	button.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = left
	content.offset_right = -right
	return content

static func _label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", Global.mobile.font_size(font_size, font_size + 3, font_size + 8))
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	return label

## 小纹章为原生矢量线条，无贴图、系统图标字体或每帧更新。
static func _glyph(kind: String, color: Color) -> Control:
	var node := Control.new()
	node.custom_minimum_size = Vector2(18, 18)
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.draw.connect(func():
		match kind:
			"arrow":
				var points := [Vector2(4, 7), Vector2(9, 12), Vector2(14, 7)] if node.get_meta("expanded", false) else [Vector2(7, 4), Vector2(12, 9), Vector2(7, 14)]
				node.draw_polyline(PackedVector2Array(points), color, 1.7, true)
			"gift":
				node.draw_rect(Rect2(3, 7, 12, 9), color, false, 1.4)
				node.draw_line(Vector2(9, 5), Vector2(9, 16), color, 1.4, true)
				node.draw_polyline(PackedVector2Array([Vector2(9, 7), Vector2(4, 3), Vector2(4, 6), Vector2(9, 7), Vector2(14, 3), Vector2(14, 6), Vector2(9, 7)]), color, 1.3, true)
			"check": node.draw_polyline(PackedVector2Array([Vector2(3, 9), Vector2(7, 13), Vector2(15, 5)]), color, 1.8, true)
			"main":
				node.draw_line(Vector2(5, 2), Vector2(5, 16), color, 1.6, true)
				node.draw_colored_polygon(PackedVector2Array([Vector2(6, 3), Vector2(15, 3), Vector2(12, 7), Vector2(15, 10), Vector2(6, 10)]), color)
			"side":
				node.draw_arc(Vector2(9, 9), 6, 0, TAU, 18, color, 1.3, true)
				node.draw_colored_polygon(PackedVector2Array([Vector2(12, 5), Vector2(9, 11), Vector2(6, 13), Vector2(9, 7)]), color)
			"daily":
				node.draw_polyline(PackedVector2Array([Vector2(4, 3), Vector2(14, 3), Vector2(9, 9), Vector2(14, 15), Vector2(4, 15), Vector2(9, 9), Vector2(4, 3)]), color, 1.4, true)
			"event":
				node.draw_colored_polygon(PackedVector2Array([Vector2(9, 1), Vector2(11, 7), Vector2(17, 9), Vector2(11, 11), Vector2(9, 17), Vector2(7, 11), Vector2(1, 9), Vector2(7, 7)]), color)
			_:
				node.draw_polyline(PackedVector2Array([Vector2(3, 9), Vector2(7, 13), Vector2(15, 5)]), color, 1.8, true)
	)
	return node

## 同一批 StyleBox 在所有行间共享；正常行不绘制色块，焦点轮廓独立。
func _prepare_styles() -> void:
	if not _styles.is_empty():
		return
	var focus := _flat(Color.TRANSPARENT)
	focus.border_color = ACCENT
	focus.set_border_width_all(1)
	_styles["row"] = {"normal": _flat(Color.TRANSPARENT), "hover": _flat(Color(0.47, 0.31, 0.14, 0.09)), "pressed": _flat(Color(0.47, 0.31, 0.14, 0.16)), "focus": focus}
	_styles.row["hover_pressed"] = _styles.row.pressed
	_styles["header"] = _styles.row.merged({"disabled": _flat(Color.TRANSPARENT)}, true)
	_styles["selected"] = {"normal": _selection(Color("f4e1b9")), "hover": _selection(Color("f8e7c3")), "pressed": _selection(Color("edcf9b")), "focus": focus}
	_styles.selected["hover_pressed"] = _styles.selected.pressed

static func _flat(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(5)
	style.set_content_margin_all(0)
	return style

static func _selection(fill: Color) -> StyleBoxFlat:
	var style := _flat(fill)
	style.border_color = ACCENT
	style.border_width_left = 3
	return style
