## 角色页的整景图册。只读取时装原画，关闭后仍回到原先选中的背包格。
extends CanvasLayer

## 由角色窗口统一恢复焦点和引导。
signal closed
## 与试穿、研究所使用完全相同的原画调色和局部动效。
const PortraitArt := preload("res://scripts/adventure/ui/player_portrait_art.gd")
## 图册中的横向滑动和控件按相同的安全区比例缩放。
const DESIGN := Vector2(1440, 810)
## 四个矢量按钮只在原画上方显示，不参与时装的任何业务操作。
enum Icon { PREVIOUS, NEXT, HIDE, CLOSE }
## 完整遮住工具栏，超宽屏或竖屏额外区域使用墨色。
var _stage := ColorRect.new()
## 两张画交叠的时间内持有上一页，切换完成即释放旧图。
var _picture := TextureRect.new()
## 供叠化使用的底层。没有切换时不引用图像。
var _under := TextureRect.new()
## 可一并隐去的所有文字与按键。
var _controls := Control.new()
## 原画标题直接取装备名。
var _title := Label.new()
## 当前页码与总页数。
var _counter := Label.new()
## 当前时装在系列中的顺序。
var _index := -1
## 滑动和点按共用一对按下、抬起事件，避免抬起误翻页。
var _start := Vector2.INF
## 重复翻页会先结束当前叠化，防止旧动画清掉新页。
var _fade: Tween

## 随角色窗口一起释放。层级只高于该窗口，切场和系统提示仍能正常覆盖。
func _ready() -> void:
	var parent_layer := (get_parent() as CanvasItem).get_canvas_layer_node() # 角色窗口随地图工具栏所在画布移动。
	layer = parent_layer.layer + 1 if parent_layer != null else 1
	_stage.color = Color("0e1017")
	add_child(_stage)
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.gui_input.connect(_gesture)
	for picture: TextureRect in [_under, _picture]: # 原画等比完整显示，输入交还底板。
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_stage.add_child(picture)
		picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls.size = DESIGN
	_stage.add_child(_controls)
	_controls.draw.connect(_draw_caption)
	var series := Label.new() # 系列名固定在左上方。
	_label(series, Rect2(54, 30, 230, 34), 24, Color("ffe1a6"))
	series.text = "都市人生"
	_label(_title, Rect2(52, 61, 514, 57), 34, Color("fff9e9"))
	_label(_counter, Rect2(188, 28, 165, 40), 21, Color("fff5dc"))
	_button(Icon.HIDE, "隐藏界面，轻触画面恢复", Vector2(1237, 32), _toggle)
	_button(Icon.CLOSE, "返回角色", Vector2(1332, 32), closed.emit)
	_button(Icon.PREVIOUS, "上一张", Vector2(1237, 702), turn.bind(-1))
	_button(Icon.NEXT, "下一张", Vector2(1332, 702), turn.bind(1))
	_stage.resized.connect(_fit)
	Global.mobile.bind_modal(_stage, _fit)
	_fit()

## 显示 [param outfit]，未知时装从系列第一张开始。不会改变拥有或装配状态。
func open(outfit: StringName) -> void:
	_show(maxi(0, EquipmentCatalog.CITY_LIFE.find(outfit)))

## 按 [param step] 的方向翻页，首尾相接，在纯画模式下仍可滑动。
func turn(step: int) -> void:
	_show(posmod(_index + step, EquipmentCatalog.CITY_LIFE.size()))

## 读取 [param page] 需要的资源，按新图盖住旧图的顺序淡入，避免中途发黑或混用动作。
func _show(page: int) -> void:
	if page == _index:
		return
	var item := EquipmentCatalog.definition(EquipmentCatalog.CITY_LIFE[page]) # 只按目录里的 ID 请求插画。
	if item == null:
		return
	if _fade != null:
		_fade.kill()
	var last := _picture # 复用两个材质，确保上一幅保持自己的取景和动效。
	_picture = _under
	_under = last
	_under.modulate.a = 1.0
	_stage.move_child(_picture, 1)
	PortraitArt.show_city(_picture, item, PortraitArt.View.ALBUM)
	_index = page
	_title.text = item.display_name
	_counter.text = "%02d   /   %02d" % [page + 1, EquipmentCatalog.CITY_LIFE.size()]
	_picture.modulate.a = 0.0
	_fade = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_fade.tween_property(_picture, "modulate:a", 1.0, 0.24)
	_fade.tween_callback(func() -> void:
		_under.texture = null)

## 留出刘海和手势区，原画仍占整个可见视口。
func _fit() -> void:
	Global.mobile.fit(_controls, DESIGN, 0.0)

## 只隐藏图册操作栏，轻触画面可恢复。
func _toggle() -> void:
	_controls.visible = not _controls.visible

## [param event] 来自未被按钮占用的画面，触屏和鼠标沿用引擎统一的主指针。
func _gesture(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_start = event.position
	elif _start.is_finite():
		var delta: Vector2 = (event.position - _start) / _controls.scale # 使用设计像素判定，避免轻微手抖导致翻页。
		_start = Vector2.INF
		if absf(delta.x) > 58.0 and absf(delta.x) > absf(delta.y):
			turn(-1 if delta.x > 0.0 else 1)
		elif delta.length() < 20.0:
			_toggle()

## 图册打开时由 [param event] 处理翻页、显隐和返回，避免同时关闭角色窗口。
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		closed.emit()
	elif event.is_action_pressed(&"ui_left"):
		turn(-1)
	elif event.is_action_pressed(&"ui_right"):
		turn(1)
	elif event.is_action_pressed(&"ui_accept"):
		_toggle()
	else:
		return
	get_viewport().set_input_as_handled()

## 标题区的暗调只在左上角起作用，隐藏界面时一并消失。
func _draw_caption() -> void:
	var ink := Color("10101ac9") # 仅覆盖文字背后，向画心渐隐。
	_controls.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(665, 0), Vector2(0, 265)]),
		PackedColorArray([ink, Color(ink, 0.0), Color(ink, 0.0)]))
	_controls.draw_line(Vector2(167, 39), Vector2(167, 55), Color("f7d9a6dc"), 2.0, true)

## 把 [param label] 放在 [param box]，使用 [param points] 字号和 [param ink] 墨色。
func _label(label: Label, box: Rect2, points: int, ink: Color) -> void:
	label.position = box.position
	label.size = box.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_color_override("font_shadow_color", Color("0b0813bc"))
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("shadow_outline_size", 2)
	_controls.add_child(label)

## 在 [param at] 创建 [param icon] 对应的触控按钮。以 [param tip] 提供无障碍说明，按下执行 [param action]。
func _button(icon: Icon, tip: String, at: Vector2, action: Callable) -> void:
	var button := Button.new() # 原生控件接管触屏取消、悬停和按下反馈。
	button.position = at
	button.size = Vector2(76, 76)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.accessibility_name = tip
	button.tooltip_text = tip
	button.pressed.connect(action)
	var clear := StyleBoxEmpty.new() # 圆底和图标一同绘制，避免圆角拼缝在透明色中重复叠加。
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]: # 交互状态变化自动触发重绘。
		button.add_theme_stylebox_override(state, clear)
	button.draw.connect(_draw_icon.bind(button, icon))
	_controls.add_child(button)

## [param button] 的 [param icon] 直接按设计坐标绘制，无字体替换和图片依赖。
func _draw_icon(button: Button, icon: Icon) -> void:
	var ink := Color("fff3dd") # 与上方页码共用暖色。
	var center := button.size * 0.5 # 图标绕热区中心排版。
	var idle := button.get_draw_mode() == BaseButton.DRAW_NORMAL # 触控按下或鼠标悬停时提亮。
	button.draw_circle(center, 37.0, Color("14141d97" if idle else "42332de3"), true, -1.0, true)
	button.draw_arc(center, 37.0, 0.0, TAU, 92, Color("ffe2b18c" if idle else "fff4cd"), 1.6, true)
	match icon:
		Icon.CLOSE:
			button.draw_line(center - Vector2(12, 12), center + Vector2(12, 12), ink, 3.0, true)
			button.draw_line(center - Vector2(-12, 12), center + Vector2(-12, 12), ink, 3.0, true)
		Icon.HIDE:
			button.draw_arc(center + Vector2(0, 10), 22.0, -2.68, -0.46, 28, ink, 2.8, true)
			button.draw_arc(center - Vector2(0, 10), 22.0, 0.46, 2.68, 28, ink, 2.8, true)
			button.draw_circle(center, 6.0, ink, true, -1.0, true)
		_:
			var wing := 7.0 if icon == Icon.PREVIOUS else -7.0 # 翻页箭头左右对称。
			button.draw_polyline(PackedVector2Array([center + Vector2(wing, -14), center - Vector2(wing, 0),
				center + Vector2(wing, 14)]), ink, 3.6, true)
