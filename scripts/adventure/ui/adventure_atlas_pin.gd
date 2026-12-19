## 航海图的可聚焦小标记。圆点、名称和点击区域共享同一目的地锚点。
extends BaseButton

## 可点击状态与字体的共享外观。
const Style = preload("res://scripts/adventure/ui/adventure_atlas_style.gd")
## 标记圆心在交互矩形内的垂直偏移，单位为设计像素。
const MARKER_Y := 11.0
## 地标的颜色或形状角色，和业务许可独立。
var _kind := ""
## 图钉文字。
var _label: Label
## 名称底条在图钉局部坐标中的矩形。
var _chip := Rect2()
## 当前在屏幕上的金色选中强度，命中矩形不随动效变化。
var _selection := 0.0
## 名称和底条的就位程度，圆点始终保留实际地标位置。
var _caption_presence := 1.0
## 名称底板样式，每个图钉创建一次。
var _label_style: StyleBoxFlat
## 文案向边缘收拢后，点击矩形内仍与实际目的地对齐的圆心横坐标。
var _marker_x := 0.0

## 配置图钉的 [param caption] 与 [param kind]，保留相同的触屏和键盘命中区域。
func setup(caption: String, kind: String) -> void:
	_kind = kind
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	focus_mode = FOCUS_ALL
	tooltip_text = caption
	_label_style = Style.frame(Color("0d2529ee"), Color("8f866d"), 5)
	_label = Style.text(self, Rect2(), caption, mini(35, roundi(25 * Global.mobile.text_scale)) if Global.mobile.enabled else 20)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	accessibility_name = caption
	for change: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]: # 点击状态由地图选择统一更新。
		change.connect(_refresh)

## 把 [param point] 对准圆心，沿 [param width] 内侧收住长标签并保留命中区域。
func project_to(point: Vector2, width: float) -> void:
	var label_size: Vector2 = _label.get_minimum_size() # 含当前中文字体实际字宽。
	var extent := Vector2(maxf(52.0, label_size.x + 18.0), 52.0) # 有效手指命中宽度独立于圆点。
	if Global.mobile.enabled:
		extent.x = maxf(108.0 * Global.mobile.ui_scale, label_size.x + 32.0)
		extent.y = maxf(78.0 * Global.mobile.ui_scale, label_size.y + 32.0)
	var center: float = clampf(point.x, extent.x * 0.5 + 2.0, width - extent.x * 0.5 - 2.0) # 标签始终在安全区。
	position = Vector2(center - extent.x * 0.5, point.y - MARKER_Y)
	size = extent
	_chip = Rect2(0.0, 22.0, extent.x, maxf(25.0, label_size.y + 5.0))
	if Global.mobile.enabled:
		_chip.size.y = extent.y - _chip.position.y
	Style.place(_label, _chip)
	# 边缘标签允许水平避让；图钉仍指向原坐标。
	_marker_x = point.x - position.x
	queue_redraw()

## [param amount] 由航路和情报共用的过渡权重驱动，连点时保留当前颜色。
func set_selection_amount(amount: float) -> void:
	if is_equal_approx(_selection, amount):
		return
	_selection = amount
	_refresh()

## [param amount] 用于原生圆点接住港湾时，让文字与自己的底条一同就位。
func set_caption_presence(amount: float) -> void:
	if is_equal_approx(_caption_presence, amount):
		return
	_caption_presence = amount
	_label.modulate.a = amount
	queue_redraw()

## 底板过渡期间选择对比度更高的文字色，避免文字随金色一起淡掉。
func _refresh() -> void:
	if _label != null:
		var light: float = _chip_color().srgb_to_linear().get_luminance() # 在亮度中点切换文字色。
		var ink := Color("261d10") if light >= 0.19 else Style.PAPER # 文案始终使用清楚的明暗对比。
		if _label.get_theme_color("font_color") != ink:
			_label.add_theme_color_override("font_color", ink)
	queue_redraw()

## 名称底板沿原配色从海蓝过渡到暖金。
func _chip_color() -> Color:
	return Color("0d2529ee").lerp(Color("efd095"), _selection)

## 绘制圆点或裂隙菱形及名称底条。
func _draw() -> void:
	if _label == null:
		return
	var rim := Color("f1dcad") # 通用地标轮廓。
	var back := Color("143235") # 圆点深色填充。
	if _kind == "current":
		rim = Style.MINT
	elif _kind == "rift":
		rim = Color("e2b7ff")
	back = back.lerp(Style.BRASS, _selection)
	rim = rim.lerp(Color("ffedc4"), _selection)
	if _caption_presence > 0.0:
		var active: bool = has_focus() or is_hovered() # 键盘和指针保持既有确认反馈。
		var fill := _chip_color() # 保留选中态原有的底色与透明度。
		var border := rim if active else rim.darkened(0.38) # 和静置标签使用同一个边框配色。
		_label_style.bg_color = Color(fill, fill.a * _caption_presence)
		_label_style.border_color = Color(border, border.a * _caption_presence)
		_label_style.set_border_width_all(2 if active else 1)
		draw_style_box(_label_style, _chip)
	var center := Vector2(_marker_x, MARKER_Y) # 始终对齐目的地锚点。
	var radius := 9.0 # 海图中小圆点的设计半径。
	if _selection > 0.001:
		draw_arc(center, radius + 3.0 + _selection, 0.0, TAU, 24, Color(0.97, 0.84, 0.58, 0.5 * _selection), 2.0, true)
	if _kind == "rift":
		var corners := PackedVector2Array([center - Vector2(0, radius), center + Vector2(radius, 0), center + Vector2(0, radius), center - Vector2(radius, 0)]) # 四边配合右上角裂隙。
		draw_colored_polygon(corners, back)
		corners.append(corners[0])
		draw_polyline(corners, rim, 1.5, true)
		draw_circle(center, 2.1, rim, true, -1.0, true)
	else:
		draw_circle(center, radius, back, true, -1.0, true)
		draw_arc(center, radius, 0, TAU, 24, rim, 1.4, true)
		draw_circle(center, 2.5, rim.lerp(Color("382713"), _selection), true, -1.0, true)
