## 靶场小型面板共用的家园配色和控件布局。以项目基准视口内的逻辑像素为单位。
extends RefCounted

## 沿用家园面板的字体色、按键手感和圆角样式。
const PanelTheme = preload("res://scripts/home/ui/home_panel_skin.gd")
## 靶心徽记及实体上的木靶。
const Mark = preload("res://scripts/home/range/range_mark.gd")
## 卡片下方的深色底板。
const PINE := Color("#112d29")
## 候选项之间的细分隔线。
const LINE := Color("#416359")

## 在 [param parent] 的 [param rect] 放入 [param widget]，不改变宿主的自动布局。
static func put(parent: Control, widget: Control, rect: Rect2) -> void:
	parent.add_child(widget)
	widget.position = rect.position
	widget.size = rect.size

## 在 [param parent] 内加入不可穿透的 [param rect] 面板；[param fill] 和 [param border] 可指定层次。
static func panel(parent: Control, rect: Rect2, fill := PINE, border := LINE) -> Panel:
	var surface := Panel.new() # 靶场页面只使用一层圆角外框。
	surface.add_theme_stylebox_override("panel", PanelTheme.surface(fill, border, 14))
	put(parent, surface, rect)
	return surface

## 在 [param parent] 内的 [param rect] 放置 [param text]，采用 [param points] 字号与 [param color]；[param centered] 为真时居中。
static func caption(parent: Control, rect: Rect2, text: String, points := 16, color := PanelTheme.INK, centered := false) -> Label:
	var line := PanelTheme.label(text, points, color) # 标签不拦截下层按钮。
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if centered:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	put(parent, line, rect)
	return line

## 在 [param parent] 的 [param rect] 加入 [param text] 按键，触发 [param action]，可用 [param primary] 与 [param points] 指定主次和字号。
static func button(parent: Control, rect: Rect2, text: String, action: Callable, primary := false, points := 16) -> Button:
	var key := PanelTheme.button(primary) # 在固定尺寸的按钮内给键盘焦点和触摸各留间距。
	key.custom_minimum_size = Vector2.ZERO
	key.add_theme_font_size_override("font_size", Global.mobile.font_size(points, maxi(18, points), maxi(21, points)))
	key.text = text
	if action.is_valid():
		key.pressed.connect(action)
	put(parent, key, rect)
	return key

## [param key] 标识一个可选项，[param chosen] 表示是否选中；状态改变不改变按钮尺寸。
static func select(key: Button, chosen: bool) -> void:
	var base := Color("#28624c") if chosen else Color("#213f38") # 明暗之外还使用金色描边。
	var edge := PanelTheme.AMBER if chosen else LINE # 也用于悬停时保留选择状态。
	key.add_theme_stylebox_override("normal", PanelTheme.surface(base, edge, 8))
	key.add_theme_stylebox_override("hover", PanelTheme.surface(base.lightened(.1), edge.lightened(.15), 8))
	key.add_theme_color_override("font_color", PanelTheme.AMBER if chosen else PanelTheme.INK)

## 将 [param control] 在父视口中居中，支持更宽的设备。
static func center(control: Control) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
