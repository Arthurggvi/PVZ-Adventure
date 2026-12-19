## 留在实物表面附近的短操作。原生输入区可宽于字面，焦点只沿字下刻痕出现。
extends Button

## 字面使用沉铜和米白，当前打开的夹具使用金色刻线。
const REST := Color("c5b697")
## 手指与手柄的选中状态共用一条短线。
const LIGHT := Color("f3d094")

## 报价和详情有自己的图形，浅亮量一起施加在字面与图形上。
var _face: Control
## 相对控件中心的刻线水平偏移，可给实体压柄留侧边空位。
var line_shift: float = 0.0
## 当前打开的匣位在鼠标离开后仍留刻线，普通点按不会关闭它。
var lined: bool = false
## 图形和字相隔时允许两个实际热区，避免点中他们之间的桌面空位。
var hit_areas: Array[Rect2] = []

## [param px] 正文字号，[param top] 实体热区高出刻字的距离，单位为设计像素。
func build(px: int,top: float=0.0) -> void:
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	flat=true
	add_theme_font_size_override("font_size",px)
	add_theme_constant_override("outline_size",4)
	add_theme_color_override("font_outline_color",Color("211811"))
	add_theme_color_override("font_color",REST)
	add_theme_color_override("font_hover_color",Color("fff0cc"))
	add_theme_color_override("font_pressed_color",LIGHT)
	add_theme_color_override("font_focus_color",Color("fff0cc"))
	add_theme_color_override("font_disabled_color",Color("a39885"))
	var empty:=StyleBoxEmpty.new() # 实体和背景能完整透过所有原生交互状态。
	empty.content_margin_top=top
	for state: String in ["normal","disabled","hover","pressed","hover_pressed","focus"]: # 键盘由字下短线标记。
		add_theme_stylebox_override(state,empty)
	for change: Signal in [mouse_entered,mouse_exited,focus_entered,focus_exited,button_down,button_up]: # 静置时不重绘。
		change.connect(relight)

## [param face] 具有自己的数值、图案或颜色的内容组。
func light_face(face: Control) -> void:
	_face=face
	relight()

## 原生禁用、聚焦或选择变化时刷新字面和焦点铜线。
func relight() -> void:
	if is_instance_valid(_face):
		_face.modulate=Color(.78,.74,.67) if disabled else (Color(1.13,1.10,1.06) if is_hovered() or has_focus() else Color.WHITE)
	queue_redraw()

## [param point] 本地指针。普通文字使用整个按钮，压柄只认报价字面和实际五金。
func _has_point(point: Vector2) -> bool:
	if hit_areas.is_empty(): return Rect2(Vector2.ZERO,size).has_point(point)
	for area: Rect2 in hit_areas: # 不需要重绘、透明遮罩或每帧的坐标同步。
		if area.has_point(point): return true
	return false

## 不画外壳。活动状态和键盘焦点只用刻字下方的局部刻线表达。
func _draw() -> void:
	if disabled or not (lined or button_pressed or is_hovered() or has_focus()): return
	var center:=Vector2(size.x*.5+line_shift,size.y-6.0) # 短线落在字下而非贴着整个热区。
	draw_line(center-Vector2(12,1),center+Vector2(12,-1),Color("2c2117"),2.0,true)
	draw_line(center-Vector2(11,1),center+Vector2(11,-1),Color(LIGHT,.92),1.2,true)
