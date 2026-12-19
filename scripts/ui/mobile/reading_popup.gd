## 手机上的长文查看器。使用 Godot 的弹出窗口、焦点和原生触摸滚动；关闭时释放全文。
extends PopupPanel

## 游戏通用触摸滚动条样式。
const Scroll = preload("res://scripts/ui/content_scroll.gd")
## 标题与正文之间的列布局，长度不影响下方的滚动区。
var _body := VBoxContainer.new()
## 正文使用实际字体的换行宽度，短条目不保留一整页空白。
var _copy: Label

## [param caption] 为玩家看到的标题，[param content] 只展示业务界面已解析完毕的纯文本。
func present(caption: String, content: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "MobileReading"
	transient = true
	unresizable = true
	# 仅展开全文时取得纸面资源，启动和仅装配长按监听时都不加载。
	const Art := preload("res://scripts/adventure/ui/inventory_skin.gd") # 标题与关闭键沿用现有美术。
	var paper := Art.texture_style("panels/parchment_ninepatch.png", 31.0) # 固定四边，长文只滚动正文。
	paper.set_content_margin_all(17)
	add_theme_stylebox_override("panel", paper)
	var backing := PanelContainer.new() # 纸张斑点只在边框处显现，保持长段正文的对比度。
	var wash := StyleBoxFlat.new() # 留足关闭键和滚动条的点击空间。
	wash.bg_color = Color("fceecdc5")
	wash.set_content_margin_all(15)
	wash.set_corner_radius_all(10)
	backing.add_theme_stylebox_override("panel", wash)
	add_child(backing)
	_body.add_theme_constant_override("separation", 14)
	backing.add_child(_body)
	var tools := HBoxContainer.new() # 固定标题和关闭按钮，不随正文滚走。
	tools.add_theme_constant_override("separation", 20)
	_body.add_child(tools)
	var heading := _label(caption, roundi(25.0 * Global.mobile.text_scale)) # 长名称最多占两行。
	heading.add_theme_font_override("font", load("res://assets/fonts/方正少儿_GBK.ttf"))
	heading.add_theme_color_override("font_color", Color("3b2817"))
	heading.max_lines_visible = 2
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(heading)
	var done := Button.new() # 支持返回键、点击外部及显式关闭。
	done.text = Global.localization.text("mobile.close", "关闭")
	done.custom_minimum_size = Vector2(142, 64) * Global.mobile.ui_scale
	Art.style_action(done, "buttons/action_neutral")
	done.add_theme_font_override("font", ThemeDB.fallback_font)
	done.add_theme_font_size_override("font_size", roundi(21.0 * Global.mobile.text_scale))
	done.pressed.connect(hide)
	tools.add_child(done)
	var rule := HSeparator.new() # 纸面内部使用细棕线，和木牌按钮的外框分开。
	var ink := StyleBoxLine.new() # 沿用引擎分隔条，避免对齐小数像素时闪动。
	ink.color = Color("ab8350")
	ink.thickness = 2
	rule.add_theme_stylebox_override("separator", ink)
	_body.add_child(rule)
	var scroll := Scroll.new() # 原文可随屏幕换行并继续向下滚动。
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(scroll)
	_copy = _label(content, roundi(24.0 * Global.mobile.text_scale)) # 只接受纯文本，物品名中的方括号不解释为 BBCode。
	_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy.add_theme_constant_override("line_spacing", 9)
	scroll.add_child(_copy)
	Global.mobile.shade_window(self)
	popup_hide.connect(queue_free)
	Global.mobile.input_interrupted.connect(hide)
	Global.mobile.layout_changed.connect(_fit)
	var area := _bounds() # 嵌入式窗口使用游戏逻辑坐标。
	popup(area)
	done.grab_focus()

## 创建 [param value] 的 [param pixels] 字号标签，长词按字折行且允许手势传给滚动区。
func _label(value: String, pixels: int) -> Label:
	var label := Label.new() # 字体优先沿用当前界面或系统中文字体。
	label.text = value
	label.add_theme_font_override("font", ThemeDB.fallback_font)
	label.add_theme_constant_override("outline_size", 0)
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", Color("392817"))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

## 阅读窗口不超过安全区，长内容通过滚动保持完整。
func _bounds() -> Rect2i:
	var area: Rect2 = Global.mobile.safe_rect(22.0) # 四周保留可触摸的关闭区域。
	var extent: Vector2 = area.size.min(Vector2(860, 476) * Global.mobile.ui_scale) # 文字阅读宽度与控件密度关联。
	var face := _copy.get_theme_font("font") # 使用当前语言已解析的字体和自动断行策略。
	var text_size := _copy.get_theme_font_size("font_size") # 字体设置与测量共用。
	var paragraph := face.get_multiline_string_size(_copy.text, HORIZONTAL_ALIGNMENT_LEFT, extent.x - 86, text_size) # 扣除左右纸边和竖向滚动条。
	var lines := ceili(paragraph.y / maxf(1.0, face.get_height(text_size))) # 大字下额外留出行距。
	var base: float = 180.0 + 64.0 * (Global.mobile.ui_scale - 1.0) # 标题、关闭按钮及分隔线。
	extent.y = minf(extent.y, maxf(240.0, base + paragraph.y + lines * 9.0))
	return Rect2i((area.get_center() - extent * 0.5).round(), extent.floor())

## 系统栏变化后原位重排，保持当前滚动位置。
func _fit() -> void:
	if visible:
		var bounds := _bounds() # 同时应用尺寸与可用区中心。
		size = bounds.size
		position = bounds.position
