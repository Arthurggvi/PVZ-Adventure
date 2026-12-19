## 试炼情报格的原生提示。点击或确认键的行为由有焦点的按钮统一派发。
extends Button

## 用同一张深棕提示皮肤显示 [param for_text]，支持长名称和情报换行。
func _make_custom_tooltip(for_text: String) -> Object:
	return make_tip(for_text, get_theme_default_font())

## 用 [param for_text] 和 [param font] 构造原生悬停及触屏点按共用的提示。
static func make_tip(for_text: String, font: Font) -> PanelContainer:
	var tip: PanelContainer = preload("res://scripts/adventure/ui/hover_tip_skin.gd").panel(10.0) # 与冒险悬停提示同色。
	var caption := Label.new() # 固定最大阅读宽度，保持可用的局部提示区域。
	caption.text = for_text
	caption.add_theme_font_override("font", font)
	var pixels: int = Global.mobile.font_size(17, 22, 28) # 原生提示宽度跟随正文选项。
	caption.add_theme_font_size_override("font_size", pixels)
	caption.add_theme_color_override("font_color", Color("f5e1b6"))
	caption.custom_minimum_size.x = clampf(font.get_string_size(for_text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x + 3.0, 75.0, 440.0 if Global.mobile.enabled else 296.0)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_child(caption)
	return tip
