## 原生工具热区。短名与泊位刻线标认实际机头，悬停的主要反馈由机件承担。
extends Button

## [param lit] 鼠标瞄准或键盘聚焦的状态。
signal aimed(lit: bool)

## 与图标和主操作共用的暖铜、亮纸和闲置墨色。
const GOLD := Color("edc77d")
const TEXT := Color("ac9d81")
const HOVER := Color("fff0cd")

## 位于工具正上方的两字工序。
var _name: Label
## 记住原生鼠标或键盘是否在本泊位。
var _aimed: bool = false
## 所属机头是否已经选中，独立于悬停。
var _active: bool = false
## 轻压扣的视觉位置，单位为设计像素。
var _depth: float = 0.0
## 短名与刻线的短程位置补间。
var _press: Tween

## [param caption] 玩家见到的工序短名。只绘制轨道刻线，不使用原生按钮面板。
func build(caption: String) -> void:
	accessibility_name = caption
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var flat := StyleBoxEmpty.new() # 同一资源清掉所有会遮住模型的方框状态。
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]: # 保留原生按下、键盘和触屏事件。
		add_theme_stylebox_override(state, flat)
	_name = RiftForgeSkin.label(self, caption, 21, TEXT)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	RiftForgeSkin.place(_name, Vector2.ZERO, Vector2(size.x, 29))
	mouse_entered.connect(_aim.bind(true))
	mouse_exited.connect(_aim.bind(false))
	focus_entered.connect(_aim.bind(true))
	focus_exited.connect(_unfocus)
	button_down.connect(_move.bind(2.0, .048))
	button_up.connect(_move.bind(0.0, .12))
	_repaint()

## [param active] 已装工具的泊位留亮铜标记。
func set_active(active: bool) -> void:
	if _active == active: return
	_active = active
	_repaint()

## [param available] 工序空闲时可点。正在加工和等候纸样决定时保留原位。
func set_available(available: bool) -> void:
	if disabled == (not available): return
	disabled = not available
	if disabled:
		_aim(false)
		_move(0.0, .075)
	_repaint()

## [param lit] 瞄准哪个机头。离开后常亮状态仍只表示已选。
func _aim(lit: bool) -> void:
	lit = lit and not disabled
	if _aimed == lit: return
	_aimed = lit
	_repaint()
	aimed.emit(lit)

## 键盘离开时，鼠标依然可以停在机头上。
func _unfocus() -> void:
	if not is_hovered(): _aim(false)

## [param depth] 位置偏移，[param seconds] 按下或机械回弹的时长。
func _move(depth: float, seconds: float) -> void:
	if _press != null and _press.is_valid(): _press.kill()
	if is_equal_approx(_depth, depth): return
	_press = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_press.tween_method(_set_depth, _depth, depth, seconds)

## [param depth] 当前按键行程。热区始终固定，不会被自身动画甩出指针位置。
func _set_depth(depth: float) -> void:
	_depth = depth
	_name.position.y = _depth
	queue_redraw()

## 短名随泊位状态调色。
func _repaint() -> void:
	var ink: Color = HOVER if _aimed else (GOLD if _active else Color("e3d0a7") if Global.mobile.enabled else TEXT) # 当前装上的工具有独立颜色。
	_name.add_theme_font_size_override("font_size",Global.mobile.font_size(21,26,30) if _aimed or _active else Global.mobile.font_size(18,23,26))
	_name.add_theme_color_override("font_color", ink * Color(1.0, 1.0, 1.0, .56 if disabled else 1.0))
	queue_redraw()

## 和真实铆钉纵向对齐的短刻线。焦点只描亮小切面，避免覆盖机件。
func _draw() -> void:
	var at := Vector2(size.x * .5, 49.0 + _depth) # 刻名与实物之间留一线暗缝，刻痕对着铜轴。
	var ink := Color(GOLD if _active else TEXT, .76 if _active else .38) # 空泊位比黄铜实体略暗。
	if _aimed: ink = HOVER
	if disabled: ink.a *= .56
	var points := PackedVector2Array([at + Vector2(-3, 0), at + Vector2(0, -2.4), at + Vector2(3, 0), at + Vector2(0, 2.4)]) # 小铆印保留形状区分焦点。
	if _active or _aimed: draw_colored_polygon(points, ink)
	else: draw_line(points[0], points[2], ink, 1.0, true)
	draw_line(at + Vector2(-20 if _active else -13, 0), at + Vector2(-7, 0), ink, 1.0, true)
	draw_line(at + Vector2(7, 0), at + Vector2(20 if _active else 13, 0), ink, 1.0, true)
