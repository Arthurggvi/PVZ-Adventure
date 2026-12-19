## 抓取的进度环及归位提示。只绘制有反馈的短暂时段，并完全穿透指针。
extends Control
class_name HomePlayCue

## 与输入位置一致的逻辑像素坐标。
var _point := Vector2.ZERO
## 抓取预备阶段的进度，负值代表隐藏。
var _progress := -1.0
## 物件已经进入牵引时点亮短线，以示当前不能环绕。
var _carrying := false
## 需要短暂标识的真实归位点。
var _restored: Array[Vector3] = []
## 完成反馈沿用显示中的真实相机变换。
var _camera: Camera3D
## 0 至 1 的归位反馈时间。
var _restore_phase := 1.0
## 快速连续整理多个房间时，只有最新阶段拥有绘制权。
var _restore_motion: Tween

## 更新 [param screen] 上的 [param amount] 及 [param carrying] 状态，按住不动时不会重复重绘。
func set_grab(screen: Vector2, amount: float, carrying: bool) -> void:
	if _point == screen and is_equal_approx(_progress, amount) and _carrying == carrying:
		return
	_point = screen
	_progress = amount
	_carrying = carrying
	queue_redraw()

## 在 [param camera] 的实际画面上标记 [param points] 中已复原的位置。
func show_restore(points: Array[Vector3], camera: Camera3D) -> void:
	if points.is_empty():
		return
	if is_instance_valid(_restore_motion):
		_restore_motion.kill()
	_restored = points
	_camera = camera
	_paint_restore(0.0)
	_restore_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_restore_motion.tween_method(_paint_restore, 0.0, 1.0, .48)
	_restore_motion.tween_callback(func(): _restored.clear())

## [param amount] 只推进提示图形，不移动实际物体。
func _paint_restore(amount: float) -> void:
	_restore_phase = amount
	queue_redraw()

## 指针附近的高对比小环留出手指和家具主体，归位只在原锚点出现短促描边。
func _draw() -> void:
	if _progress >= 0.0:
		var point := (_point + Vector2(18.0, -21.0)).clamp(Vector2(14, 14), size - Vector2(14, 14)) # 最小指针遮挡。
		var rim := Color("f3d6a6") if not _carrying else Color("bce7ce") # 识别和持有颜色相近且可区分。
		draw_circle(point, 10.6, Color(0.08, 0.16, 0.14, .82), true, -1.0, true)
		draw_arc(point, 8.6, 0.0, TAU, 28, Color(rim, .27), 1.2, true)
		draw_arc(point, 8.6, -PI * .5, -PI * .5 + TAU * _progress, 28, rim, 1.8, true)
		if _progress >= 1.0:
			draw_polyline(PackedVector2Array([point + Vector2(-3, 0), point + Vector2(-.7, 2.0), point + Vector2(3.4, -2.5)]),
					rim, 1.45, true)
	if is_instance_valid(_camera) and _restore_phase < 1.0:
		var ink := Color(0.75, 0.92, 0.80, (1.0 - _restore_phase) * .79) # 归位位置的柔和明边。
		for anchor: Vector3 in _restored: # 若当下机位看不到原落点，则跳过该提示。
			if not _camera.is_position_behind(anchor):
				var point := _camera.unproject_position(anchor) # 随室内真实镜头投影。
				draw_arc(point, 8.0 + 17.0 * _restore_phase, 0.0, TAU, 32, ink, 1.8, true)
