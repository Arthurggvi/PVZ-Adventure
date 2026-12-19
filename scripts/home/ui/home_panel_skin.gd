## 种植与制作侧栏共用的文字、按钮及圆角底板。
extends RefCounted

## 家园通用暖白文字。
const INK := Color("#fff1d6")
## 次要信息的低亮度灰绿。
const MUTED := Color("#b7cbc0")
## 可操作、生长进展与成功反馈的强调色。
const MINT := Color("#b4e7c7")
## 确认动作和成熟收益的暖金色。
const AMBER := Color("#f0ca90")
## 保存失败等明确阻止操作的反馈色。
const ALERT := Color("#ffc3a5")

## 创建字号 [param font_size]、颜色 [param color] 的非交互文字 [param text]。
static func label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new() # 字体沿用家园宿主主题。
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", Global.mobile.font_size(font_size, maxi(17, font_size), maxi(21, font_size)))
	label.add_theme_color_override("font_color", color)
	return label

## 创建原生操作按钮。[param primary] 为暖金填色，次操作沿用深绿。
static func button(primary: bool) -> Button:
	var button := Button.new() # 继承家园主题的键盘焦点描边。
	var fill := AMBER if primary else Color("#244039") # 主操作是卡片中唯一的暖色按钮。
	var ink := Color("#213630") if primary else INK # 亮底上的文字使用深色以保持对比。
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size.y = 52.0 if Global.mobile.enabled else 44.0
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	button.add_theme_font_size_override("font_size", Global.mobile.font_size(17, 19, 22))
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]: # 任何活动状态都维持前景可读。
		button.add_theme_color_override(state, ink)
	button.add_theme_color_override("font_disabled_color", Color("#a6bbb0"))
	button.add_theme_stylebox_override("normal", surface(fill, fill.lightened(.16), 8))
	button.add_theme_stylebox_override("hover", surface(fill.lightened(.12), fill.lightened(.28), 8))
	button.add_theme_stylebox_override("pressed", surface(fill.darkened(.13), fill.lightened(.10), 8))
	button.add_theme_stylebox_override("hover_pressed", button.get_theme_stylebox("pressed"))
	button.add_theme_stylebox_override("disabled", surface(Color("#263c35"), Color("#4f695e"), 8))
	return button

## 按 [param fill]、[param border]、[param radius] 和 [param padding] 生成圆角面板样式。
static func surface(fill: Color, border: Color, radius: int, padding := 0.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new() # 每个状态独立配置，避免修改宿主主题。
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style
