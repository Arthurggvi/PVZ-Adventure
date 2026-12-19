## 家园房间图形，按逻辑像素绘制便于不同分辨率下辨认。
extends Button
class_name HomeRoomIcon

## 房间图案身份由导航条注入。
var room_id: StringName
## 颜色与轻抬动效共用的当前位置及目标。
var _weight := 0.0
## 当前房间是否被导航底板选中。
var _selected := false
## 可中途反向的图案动效。
var _motion: Tween
## 单独标记扩建状态，不改变原有物件形状。
var _area_state: StringName = &"ready"
## 施工徽记当前描出的进度比例。
var _progress := 0.0

## 保留标准按钮焦点、触摸和提示，底色由导航条统一绘制。
func _ready() -> void:
	var blank := StyleBoxEmpty.new() # 选中底板可在图案间连续滑动。
	for style: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: # 背板与图案各自绘制。
		add_theme_stylebox_override(style, blank)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_update_caption()

## [param state] 指定扩建状态，[param progress] 为 0 至 1 的施工进度。
func set_area_state(state: StringName, progress: float) -> void:
	if _area_state != state:
		_area_state = state
		_update_caption()
	var next_progress := clampf(progress, 0.0, 1.0) # 只有施工中的徽记使用这一比例。
	if not is_equal_approx(_progress, next_progress):
		_progress = next_progress
	queue_redraw()

## 设备端的悬停与键盘读屏共用相同的房间状态。
func _update_caption() -> void:
	var title: String = HomeDisplayText.room_name(room_id, "总览") # 空身份没有建设状态。
	var description := "" # 保留完整状态和点按后的行为。
	if not room_id.is_empty():
		match _area_state:
			&"locked":
				description = Global.localization.revision_text("ui.home.home_room_icon._update_caption", "待扩建 · 查看扩建条件")
			&"building":
				description = Global.localization.revision_text("ui.home.home_room_icon._update_caption", "施工中 · 查看剩余时间")
			&"opening":
				description = Global.localization.revision_text("ui.home.home_room_icon._update_caption", "正在开放 · 查看施工进度")
			_:
				description = Global.localization.revision_text("ui.home.home_room_icon._update_caption", "已开放 · 进入房间")
	accessibility_name = title
	accessibility_description = description
	tooltip_text = title if description.is_empty() else "%s\n%s" % [title, description]

## [param selected] 指明当前房间。[param immediate] 用于首屏，不播放初始动效。
func set_selected(selected: bool, immediate: bool) -> void:
	if selected == _selected and not immediate:
		return
	_selected = selected
	if _motion != null:
		_motion.kill()
	var endpoint := 1.0 if selected else 0.0 # 重选时不从端点跳回。
	if immediate:
		_animate(endpoint)
	else:
		_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_motion.tween_method(_animate, _weight, endpoint, .19)

## [param weight] 用于图案色彩和位置的一致过渡。
func _animate(weight: float) -> void:
	_weight = weight
	queue_redraw()

## 绘制所选房间的物件轮廓。坐标归一到 24 像素网格。
func _draw() -> void:
	var ink := Color("#c4d6cf") # 暖海蓝底上的明亮笔画。
	if is_hovered() or has_focus():
		ink = Color("#fbe4b9")
	elif _area_state == &"locked":
		ink = Color("#a0b1ad")
	if disabled:
		ink.a = .32
	else:
		ink = ink.lerp(Color("#243938"), _weight)
	var unit := minf(size.x, size.y) * (.558 + .042 * _weight) / 24.0 # 抬起时轻微放大。
	var origin := size * .5 - Vector2(12.0, 12.0) * unit + Vector2(0.0, -1.35 * _weight) # 原图相对按钮中心的位置。
	var width := maxf(1.55, 1.87 * unit) # 小窗口仍能看清描边。
	match room_id:
		&"":
			_line([3,4,21,4,21,20,3,20,3,4], origin, unit, ink, width)
			_line([11,4,11,11,21,11], origin, unit, ink, width)
			_line([11,15,11,20], origin, unit, ink, width)
			_line([3,12,7,12], origin, unit, ink, width)
		&"living_room":
			_line([5,3,13,3,14,5,14,12,5,12,4,10,4,5,5,3], origin, unit, ink, width)
			_line([3,12,2,14,4,16,15,16,16,13,14,12], origin, unit, ink, width)
			_line([9,16,9,21,5,21,13,21], origin, unit, ink, width)
			_line([17,8,18.7,3.7,21.3,3.7,23,8,17,8], origin, unit, ink, width)
			_line([20,8,20,21,22,21], origin, unit, ink, width)
		&"living_wing":
			_line([3,12,3,8,5,6,19,6,21,8,21,12], origin, unit, ink, width)
			_line([2,11,5,12,5,15,19,15,19,12,22,11,23,12,23,18,1,18,1,12,2,11], origin, unit, ink, width)
			_line([4,18,4,21], origin, unit, ink, width)
			_line([20,18,20,21], origin, unit, ink, width)
			_line([12,7,12,12], origin, unit, ink, width)
		&"kitchen_dining":
			_line([4,10,20,10,19,18,17,20,7,20,5,18,4,10], origin, unit, ink, width)
			_line([2,12,4,12], origin, unit, ink, width)
			_line([20,12,22,12], origin, unit, ink, width)
			_line([4,8,8,6,16,6,20,8], origin, unit, ink, width)
			_line([10,6,10,4,14,4,14,6], origin, unit, ink, width)
		&"bedroom":
			_line([2,20,2,6,4,4,20,4,22,6,22,20], origin, unit, ink, width)
			_line([2,16,22,16], origin, unit, ink, width)
			_line([2,11,6,10,18,10,22,11], origin, unit, ink, width)
			_line([5,10,5,7,10,7,10,10], origin, unit, ink, width)
			_line([14,10,14,7,19,7,19,10], origin, unit, ink, width)
		&"bathroom":
			_line([2,12,22,12,21,17,18,19,6,19,3,17,2,12], origin, unit, ink, width)
			_line([5,19,4,21], origin, unit, ink, width)
			_line([19,19,20,21], origin, unit, ink, width)
			_line([18,12,18,6,17,4,14,4,13,6], origin, unit, ink, width)
			_line([11,6,15,6], origin, unit, ink, width)
		&"attic":
			_line([2,12,12,3,22,12], origin, unit, ink, width)
			_line([5,10,5,21,19,21,19,10], origin, unit, ink, width)
			_line([8,19,8,16,11,16,11,13,14,13,14,10,17,10], origin, unit, ink, width)
	if not room_id.is_empty() and not disabled:
		_draw_badge()

## 在按钮上角用锁、钟、亮点或勾形标识扩建状态，保持主图案独立。
func _draw_badge() -> void:
	var center := Vector2(size.x - 8.5, 7.7) # 右上角与实际图案之间留有空隙。
	var fill := Color("#2b4547") # 默认使用低调的海绿圆底。
	var ink := Color("#b4c5be") # 锁扣使用对比清晰的浅灰描边。
	match _area_state:
		&"building":
			fill = Color("#594329")
			ink = Color("#ffd28b")
		&"opening":
			fill = Color("#c3f0d7")
			ink = Color("#22564a")
		&"ready":
			fill = Color("#28554a")
			ink = Color("#a6dec2")
	draw_circle(center, 6.4, fill, true, -1.0, true)
	match _area_state:
		&"locked":
			draw_arc(center + Vector2(0, -1.1), 1.9, PI, TAU, 8, ink, 1.15, true)
			draw_rect(Rect2(center + Vector2(-2.7, -0.6), Vector2(5.4, 3.7)), ink, false, 1.1)
		&"building":
			if _progress > 0.0:
				draw_arc(center, 5.2, -PI * .5, -PI * .5 + TAU * _progress, 24, ink, 1.05, true)
			draw_polyline(PackedVector2Array([center + Vector2(0, -2.6), center, center + Vector2(2.2, 1.2)]), ink, 1.3, true)
		&"opening":
			draw_colored_polygon(PackedVector2Array([center + Vector2(0, -4), center + Vector2(1.1, -1.1),
				center + Vector2(4, 0), center + Vector2(1.1, 1.1), center + Vector2(0, 4),
				center + Vector2(-1.1, 1.1), center + Vector2(-4, 0), center + Vector2(-1.1, -1.1)]), ink)
		&"ready":
			draw_polyline(PackedVector2Array([center + Vector2(-2.5, 0), center + Vector2(-.6, 1.8),
				center + Vector2(2.8, -2.0)]), ink, 1.35, true)

## 把 [param coordinates] 中每对坐标按 [param origin]、[param unit] 转换并以 [param ink]、[param width] 描边。
func _line(coordinates: Array, origin: Vector2, unit: float, ink: Color, width: float) -> void:
	var points := PackedVector2Array() # 描边使用统一的像素尺度。
	for index: int in range(0, coordinates.size(), 2): # 横纵坐标成对读取。
		points.append(origin + Vector2(coordinates[index], coordinates[index+1]) * unit)
	draw_polyline(points, ink, width, true)
