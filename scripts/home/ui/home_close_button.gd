## 家园面板通用的关闭按钮，图标尺寸与主题字体无关。
extends Button
class_name HomeCloseButton

## 点击区和交叉线分别使用逻辑像素，窗口缩放时一起变化。
const EDGE := 42.0
const ARM := 6.5
const STROKE := 2.2

## 保留原生按钮的鼠标、触控和键盘行为，收起标题行的多余伸展。
func _ready() -> void:
	custom_minimum_size = Vector2(52, 52) if Global.mobile.enabled else Vector2(EDGE, EDGE)
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	accessibility_name = tooltip_text if not tooltip_text.is_empty() else Global.localization.text("home.navigation.close", "关闭")
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

## 用主题状态色绘制两条居中的等长笔画。
func _draw() -> void:
	var ink := get_theme_color("font_color") # 沿用面板的实际文字色。
	if button_pressed:
		ink = get_theme_color("font_pressed_color")
	elif is_hovered():
		ink = get_theme_color("font_hover_color")
	var center := size * .5 # 与实际方形触控区使用同一中心。
	var slash := Vector2(ARM, -ARM) # 保持两个方向长度一致。
	var backslash := Vector2(ARM, ARM)
	draw_line(center - slash, center + slash, ink, STROKE, true)
	draw_line(center - backslash, center + backslash, ink, STROKE, true)
