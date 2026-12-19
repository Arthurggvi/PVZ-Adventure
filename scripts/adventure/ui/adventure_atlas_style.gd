## 航海图的颜色、字体和控件样式。
extends RefCounted

## 全屏深色底衬。
const SHELL := Color("0c181b")
## 情报栏底色。
const PANEL := Color("142226")
## 主文字的暖白色。
const PAPER := Color("f3ecdc")
## 情报、页脚及非主选项的文字色。
const MUTED := Color("b7c7c1")
## 描边、分隔线和低对比边界。
const LINE := Color("314440")
## 选中地标、航线与主操作共用的暖金色。
const BRASS := Color("e4c489")
## 当前位置的薄荷色。
const MINT := Color("87dfc4")
## 缺少系统中文字形时仍可使用的项目字体。
const FALLBACK_FONT := preload("res://assets/fonts/方正少儿_GBK.ttf")

## 返回航海图和图内玩法共用的正文，缺字时回退到项目资源。
static func body_font() -> Font:
	var body := SystemFont.new() # 正文选用系统无衬线中文。
	body.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans CJK SC", "PingFang SC", "sans-serif"])
	body.fallbacks = [FALLBACK_FONT]
	return body

## 返回每张地图局部使用的主题，字体缺字时回退到项目资源。
static func make_theme() -> Theme:
	var result := Theme.new() # 限制样式影响范围为当前海图。
	result.default_font = body_font()
	result.default_font_size = 20
	result.set_color("font_color", "Label", PAPER)
	result.set_color("font_color", "Button", PAPER)
	result.set_color("font_hover_color", "Button", PAPER)
	result.set_color("font_pressed_color", "Button", PAPER)
	result.set_color("font_disabled_color", "Button", MUTED)
	result.set_stylebox("normal", "Button", frame(Color("182a2c"), Color("61706a")))
	result.set_stylebox("hover", "Button", frame(Color("29433e"), Color("a39167")))
	result.set_stylebox("pressed", "Button", frame(Color("102526"), BRASS))
	result.set_stylebox("disabled", "Button", frame(Color("1a292a"), LINE))
	result.set_stylebox("focus", "Button", frame(Color.TRANSPARENT, BRASS, 5, 2))
	return result

## 返回地图标题用的衬线字族；[param fallback] 为主题正文的中文字形后备。
static func title_font(fallback: Font) -> Font:
	var face := SystemFont.new() # 同预览的宋体方向，随平台匹配可用字族。
	face.font_names = PackedStringArray(["Noto Serif CJK SC", "Songti SC", "SimSun", "serif"])
	face.font_weight = 700
	face.fallbacks = [fallback]
	var weight := FontVariation.new() # 宋体字族在只有常规字重的平台上也保留预览的标题层级。
	weight.base_font = face
	weight.variation_embolden = 0.35
	return weight

## 创建 [param fill] 与 [param stroke] 指定的背景；[param radius] 与 [param width] 为设计像素。
static func frame(fill: Color, stroke: Color, radius: int = 6, width: int = 1) -> StyleBoxFlat:
	var result := StyleBoxFlat.new() # 调整某一控件不影响其他地图。
	result.bg_color = fill
	result.border_color = stroke
	result.set_border_width_all(width)
	result.set_corner_radius_all(radius)
	result.content_margin_left = 13
	result.content_margin_right = 13
	return result

## 使用 [param bounds] 给 [param control] 设置位置和尺寸。
static func place(control: Control, bounds: Rect2) -> void:
	control.position = bounds.position
	control.size = bounds.size

## 在 [param parent] 内创建 [param bounds] 中的标签；[param caption]、[param points]、[param color] 是文字样式。
static func text(parent: Control, bounds: Rect2, caption: String, points: int, color: Color = PAPER) -> Label:
	var result := Label.new() # 装饰和正文均不捕获地图手势。
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.text = caption
	result.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result.add_theme_font_size_override("font_size", points)
	result.add_theme_color_override("font_color", color)
	place(result, bounds)
	parent.add_child(result)
	return result

## 在 [param parent] 内创建 [param bounds] 中名为 [param caption] 的操作；[param primary] 选用金色底。
static func button(parent: Control, bounds: Rect2, caption: String, primary: bool = false) -> Button:
	var result := Button.new() # 控件保留 Godot 的键盘、触摸及焦点行为。
	result.text = caption
	result.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	result.add_theme_font_size_override("font_size", 21)
	if primary:
		result.alignment = HORIZONTAL_ALIGNMENT_LEFT
		result.add_theme_stylebox_override("normal", frame(BRASS, Color("f0d9a2")))
		result.add_theme_stylebox_override("hover", frame(Color("f4d9a2"), BRASS))
		result.add_theme_stylebox_override("pressed", frame(Color("caa771"), BRASS))
		result.add_theme_stylebox_override("focus", frame(Color.TRANSPARENT, Color("fae9b6"), 5, 2))
		result.add_theme_color_override("font_color", Color("211b11"))
		result.add_theme_color_override("font_hover_color", Color("211b11"))
		result.add_theme_color_override("font_pressed_color", Color("211b11"))
	place(result, bounds)
	parent.add_child(result)
	return result
