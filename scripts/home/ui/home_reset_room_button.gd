## 归位图标沿用房间主题和原生按钮，尺寸与关闭按钮一致。
extends Button
class_name HomeResetRoomButton

## 一次显示或隐藏动画可以从当前位置中途反向。
var _motion: Tween
## 最新允许操作的状态，避免重复触发补间。
var _available := false

## 连续绘制清晰的原生焦点和指针状态。
func _ready() -> void:
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	pivot_offset = size * .5
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)

## [param enabled] 有可见临时家具时才显示。[param overview] 下的归位范围是一楼总览。
func set_available(enabled: bool, overview: bool) -> void:
	tooltip_text = Global.localization.text("home.reset.overview", "恢复一楼家具布置") if overview else Global.localization.text("home.reset.room", "恢复当前房间布置")
	accessibility_name = tooltip_text
	if enabled == _available:
		return
	_available = enabled
	disabled = not enabled
	if is_instance_valid(_motion):
		_motion.kill()
	if enabled and not visible:
		self_modulate.a = 0.0
		scale = Vector2.ONE * .86
		show()
	_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(self, "self_modulate:a", 1.0 if enabled else 0.0, .17)
	_motion.tween_property(self, "scale", Vector2.ONE if enabled else Vector2.ONE * .91, .20)
	if not enabled:
		_motion.chain().tween_callback(hide)

## 金色回转箭头围住斜放的地坪。图标不依赖字体字形。
func _draw() -> void:
	var center := size * .5 # 对齐实际按钮触控面积的中心。
	var ink := Color("f2d39f") # 暖金反馈与海绿家园主题一致。
	if button_pressed:
		ink = get_theme_color("font_pressed_color")
	elif is_hovered() or has_focus():
		ink = get_theme_color("font_hover_color")
	var start := deg_to_rad(-139.0) # 圆弧在左上留出清楚的逆时针箭头。
	var radius := 9.1 # 与场景图标的占位比例一致。
	draw_arc(center, radius, start, deg_to_rad(157.0), 32, ink, 1.9, true)
	var tip := center + Vector2.from_angle(start) * radius # 左上方圆弧的切线起点。
	draw_polyline(PackedVector2Array([tip + Vector2(-.3, -4.5), tip, tip + Vector2(4.8, -.3)]), ink, 1.9, true)
	draw_polyline(PackedVector2Array([center + Vector2(-4, .25), center + Vector2(0, -2.1), center + Vector2(4, .25),
			center + Vector2(0, 2.65), center + Vector2(-4, .25)]), ink, 1.35, true)
