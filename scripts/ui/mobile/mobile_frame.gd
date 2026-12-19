## 固定构图的场景仍由 Window 的 keep 负责投影、输入和 GUI 布局。
## 仅向原生窗口两侧扩展绘制区域，原内容的屏幕位置由引擎的拉伸矩阵决定。
extends CanvasLayer

## 两边只画非交互装饰，不把棋盘之外的敌人或掉落物提前暴露给玩家。
const Edge = preload("res://scripts/ui/mobile/leaf_margin.gd")
## 左右或上下共用一对边饰，窗口改变时更新几何。
var _edges: Array[Control] = []
## 原生窗口尺寸，只有留边变化时逻辑视口可能没有 size_changed。
var _last_window_size := Vector2i.ZERO
## 已扩展的底层输出。切到地图时引擎重新接管主视口。
var _extended := false
## 特殊演出会临时推进整幅画面，绘制前同步它在 Window 上设置的变换。
var _last_canvas := Transform2D.IDENTITY

## 低于系统窗口，高于固定场景的普通画布，背景手势不应穿过边饰。
func _ready() -> void:
	name = "MobileMargins"
	layer = 127
	for side: int in 2: # 一条贴在左上，一条贴在右下。
		var panel := Edge.new() # 只在固定场景的可见余量中绘制。
		panel.trailing = side == 1
		panel.hide()
		add_child(panel)
		_edges.append(panel)
	RenderingServer.frame_pre_draw.connect(_sync_frame)

## [param wide] 为真时完全交回引擎；否则在 Window 已完成布局后扩展绘制区域。
func present(wide: bool) -> void:
	var window := get_window() # 主窗口的逻辑尺寸始终沿用项目设置。
	_last_window_size = window.size
	for edge: Control in _edges: # 屏幕方向变化时先移走上次的边界。
		edge.hide()
	if wide or DisplayServer.get_name() == "headless":
		RenderingServer.global_shader_parameter_set(&"pvza_game_frame", Vector4(0, 0, 1, 1))
		transform = Transform2D.IDENTITY
		_extended = false
		return
	var pixels := Vector2(window.size) # 原生分辨率，不能拿逻辑宽高计算系统留边。
	var view := window.get_visible_rect() # 原有 1066×600 的交互空间。
	var stretch := window.get_stretch_transform() # 保留 Godot 实际像素取整和横纵轴倍率。
	if not view.has_area() or pixels.x < 2.0 or pixels.y < 2.0 or is_zero_approx(stretch.determinant()):
		return
	var content := (stretch * view).size.round() # keep 下占用的真实屏幕区域。
	var offset := ((pixels - content) * 0.5).round() # 与 Window 的原生边距一致。
	# 屏幕纹理包含边饰，主画布归一坐标只覆盖原战场。相机抖动不改变窗口边距。
	RenderingServer.global_shader_parameter_set(&"pvza_game_frame", Vector4(
		offset.x / pixels.x, offset.y / pixels.y, content.x / pixels.x, content.y / pixels.y))
	if content == pixels:
		if _extended:
			_project(pixels)
		_extended = false
		return
	_project(pixels)
	_extended = true
	var to_logical := stretch.affine_inverse() # 装饰坐标换回旧 UI 的同一逻辑空间。
	var before := to_logical * -offset # 首个显示像素的逻辑位置。
	var after := to_logical * (pixels - offset) # 最后一条显示边界。
	if content.x < pixels.x:
		_edges[0].place(Rect2(before, Vector2(-before.x, after.y - before.y)), false)
		_edges[1].place(Rect2(Vector2(view.end.x, before.y), Vector2(after.x - view.end.x, after.y - before.y)), false)
	else:
		_edges[0].place(Rect2(before, Vector2(after.x - before.x, -before.y)), true)
		_edges[1].place(Rect2(Vector2(before.x, view.end.y), Vector2(after.x - before.x, after.y - view.end.y)), true)

## [param pixels] 为渲染目标像素数。Window 的最终变换已经包含输入换算所用的物理起点。
## 仅改变主视口输出矩形和 GPU 绘制矩阵，避免复制场景、重投输入或再建一套摄像机。
func _project(pixels: Vector2) -> void:
	var window := get_window() # 不能修改场景内部的离屏画布。
	var rid := window.get_viewport_rid() # 由 Window 持有，切场不创建额外渲染目标。
	RenderingServer.viewport_set_size(rid, int(pixels.x), int(pixels.y))
	_last_canvas = window.global_canvas_transform
	transform = _last_canvas.affine_inverse() if not is_zero_approx(_last_canvas.determinant()) else Transform2D.IDENTITY
	RenderingServer.viewport_set_global_canvas_transform(rid, window.get_final_transform())
	RenderingServer.viewport_attach_to_screen(rid, Rect2(Vector2.ZERO, pixels), window.get_window_id())

## 固定画幅只改变窗口长边时，逻辑视口可能没有变化。演出相机移动时边饰仍跟随屏幕。
func _sync_frame() -> void:
	if not is_inside_tree():
		return
	var window := get_window() # 按引擎本帧最终的画布变换处理，仅在确有变化时重设投影。
	if window.content_scale_aspect != Window.CONTENT_SCALE_ASPECT_KEEP:
		return
	if _last_window_size != window.size:
		present(false)
	elif _extended and _last_canvas != window.global_canvas_transform:
		_last_canvas = window.global_canvas_transform
		transform = _last_canvas.affine_inverse() if not is_zero_approx(_last_canvas.determinant()) else Transform2D.IDENTITY
		RenderingServer.viewport_set_global_canvas_transform(window.get_viewport_rid(), window.get_final_transform())
