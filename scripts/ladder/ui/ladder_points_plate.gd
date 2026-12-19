## 天梯积分牌。天梯顶栏与商店余额共用青铜塔徽，入口仍由原生按钮处理。
extends Control

## 沿用天梯通用颜色、积分符号和标签。
const Chrome = preload("res://scripts/ladder/ui/ladder_panel_skin.gd")
## 数值的最大字号，长余额按实际字宽收缩。
const VALUE_SIZE := 25
## 留给原生商店按钮右侧文字和箭头的宽度。
const ENTRY_WIDTH := 73.0

## 购买入口所在的按钮，商店余额模式为空。
var _entry: Button
## 当前余额的纯数字标牌。
var _value: Label
## 保留和其他天梯数值相同的数字字体。
var _digits: Font

## 用 [param digits] 建立余额牌；提供 [param entry] 时同步商店按钮的焦点和悬停。
func build(digits: Font, entry: Button = null) -> void:
	_digits = digits
	_entry = entry
	mouse_filter = Control.MOUSE_FILTER_PASS if entry == null else Control.MOUSE_FILTER_IGNORE
	Chrome.label(self, Rect2(57, 0, 96, 24) if Global.mobile.enabled else Rect2(57, 5, 84, 17), Global.localization.revision_text("ui.ladder.ladder_points_plate.build", "天梯积分"), Global.mobile.font_size(13, 16, 18), Color("dfc99d"))
	var value_width := size.x - 69.0 # 右侧留出斜切边安全区。
	if entry != null:
		value_width -= _entry_width()
		Chrome.custom_button(entry)
		entry.draw.connect(queue_redraw)
		Chrome.label(self, Rect2(size.x - _entry_width() + 8.0, 0, 47, size.y) if Global.mobile.enabled else Rect2(size.x - ENTRY_WIDTH + 13.0, 0, 37, size.y), Global.localization.revision_text("ui.ladder.ladder_points_plate.build", "商店"), Global.mobile.font_size(16, 19, 21), Chrome.CREAM)
	_value = Chrome.label(self, Rect2(57, 21, value_width, 28), "", VALUE_SIZE, Chrome.CREAM, digits)
	_value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

## [param text] 提供完整余额或档案未就绪的破折号，悬停与读屏使用原值。
func set_points(text: String) -> void:
	var natural_width := _digits.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, VALUE_SIZE).x # 量出当前字形的设计像素。
	var fit := minf(1.0, _value.size.x / maxf(natural_width + 2.0, 1.0)) # 给加粗字的边缘留一点横向余量。
	_value.add_theme_font_size_override(&"font_size", maxi(13, floori(VALUE_SIZE * fit)))
	_value.text = text
	var host: Control = self if _entry == null else _entry # 只有实际接收指针的控件暴露完整读数。
	host.accessibility_name = (Global.localization.revision_text("ui.ladder.ladder_points_plate.set_points", "天梯积分 %s") if _entry == null else Global.localization.revision_text("ui.ladder.ladder_points_plate.set_points", "进入晶石商店，天梯积分 %s")) % text
	host.tooltip_text = host.accessibility_name

## 用深青釉色、拉丝金边和塔徽组成余额牌，交互时提亮商店入口。
func _draw() -> void:
	var rim := PackedVector2Array([Vector2(0.75, 10), Vector2(10, 0.75), Vector2(size.x - 10, 0.75),
		Vector2(size.x - 0.75, 10), Vector2(size.x - 0.75, size.y - 10), Vector2(size.x - 10, size.y - 0.75),
		Vector2(10, size.y - 0.75), Vector2(0.75, size.y - 10)]) # 两端切角对应八边塔徽。
	var lit := _entry != null and not _entry.disabled and (_entry.is_hovered() or _entry.has_focus()) # 原生按钮提供指针和键盘反馈。
	var enamel := Color("3b5146") if lit else Color("30423d") # 上沿釉色有一点暖光。
	var cut := size.x - _entry_width() # 入口内侧的竖向接缝。
	draw_set_transform(Vector2(0, 2))
	draw_colored_polygon(rim, Color(Chrome.INK, 0.65))
	draw_set_transform(Vector2.ZERO)
	draw_polygon(rim, PackedColorArray([enamel, enamel, Color("233234"), Color("192b2d"),
		Color("0b171a"), Color("0a171a"), Color("122124"), Color("17292b")]))
	if _entry != null:
		draw_colored_polygon(PackedVector2Array([Vector2(cut, 1), rim[2], rim[3], rim[4], rim[5], Vector2(cut, size.y - 1)]),
			Color(Chrome.GOLD, 0.16 if lit else 0.065))
		draw_line(Vector2(cut, 8), Vector2(cut, size.y - 8), Color("73654b"), 1.0, true)
		draw_polyline(PackedVector2Array([Vector2(size.x - 23, 21), Vector2(size.x - 17, 27), Vector2(size.x - 23, 33)]),
			Chrome.CREAM if lit else Chrome.GOLD, 1.6, true)
	rim.append(rim[0])
	draw_polyline(rim, Color("f2d5a1") if lit else Color("94805c"), 1.12, true)
	draw_line(Vector2(12, 3), Vector2(size.x - 12, 3), Color(Chrome.GOLD, 0.27), 1.0, true)
	draw_line(Vector2(52, 12), Vector2(52, size.y - 12), Color(Chrome.GOLD, 0.18), 1.0, true)
	Chrome.icon(self, &"gem", Vector2(9, (size.y - 39) * 0.5), 39, Chrome.GOLD)

## 右侧保留独立箭头宽度，避免与放大的入口文字重叠。
func _entry_width() -> float:
	return 85.0 if Global.mobile.enabled else ENTRY_WIDTH
