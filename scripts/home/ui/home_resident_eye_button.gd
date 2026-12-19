## 家园顶栏的园丁显隐按钮，眼睛图标直接沿用原生按钮的主题状态。
extends Button

## 上下眼睑共用的圆弧半径，单位为逻辑像素。
const LID_RADIUS := 12.0
## 上下两条圆弧的圆心偏移量，等于半个半径。
const LID_OFFSET := 6.0
## 眼睑与斜杠的线宽，单位为逻辑像素。
const STROKE := 1.8

## 保留原生指针和键盘交互，切换后及时重绘图标。
func _ready() -> void:
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	toggled.connect(func(_hidden: bool) -> void: queue_redraw())

## 显示时画睁开的眼睛，隐藏时在相同位置加斜杠。
func _draw() -> void:
	var center := size * .5 # 图标和点击区使用同一中心。
	var mode := get_draw_mode() # 跟随原生按钮的按压和悬停状态。
	var ink := get_theme_color("font_color") # 未按下时沿用家园主题的暖白色。
	if mode in [DRAW_PRESSED, DRAW_HOVER_PRESSED]:
		ink = get_theme_color("font_pressed_color")
	elif mode == DRAW_HOVER:
		ink = get_theme_color("font_hover_color")
	var lid := Vector2(0.0, LID_OFFSET) # 两圆弧的端点对齐，勾出眼睛轮廓。
	draw_arc(center + lid, LID_RADIUS, PI * 7.0 / 6.0, PI * 11.0 / 6.0, 20, ink, STROKE, true)
	draw_arc(center - lid, LID_RADIUS, PI / 6.0, PI * 5.0 / 6.0, 20, ink, STROKE, true)
	draw_circle(center, 2.5, ink, true, -1.0, true)
	if button_pressed:
		var slash := Vector2(10.0, 9.0) # 从左上到右下跨过眼睑。
		var background := get_theme_stylebox("pressed") as StyleBoxFlat # 缝隙沿用原生选中底色。
		draw_line(center - slash, center + slash, background.bg_color, 4.8, true)
		draw_line(center - slash, center + slash, ink, STROKE, true)
