## 固定插画的安全构图。绘制原纹理的连续分区，把额外空间分给天空和海面，保留中间主体及其着色器坐标。
extends Control

## 原画由场景自行加载，释放时和原场景一起离树。
var _picture: Texture2D
## 主体左右边界为横向坐标，上下边界为纵向坐标，均用原图归一化比例。
var _subject: Rect2
## 拱窗与两边的灯都需要完整显示时，改由货架后方的墙面吸收额外宽度。
var _middle := false
## 美术与按钮对齐时的原始逻辑大小。
const DESIGN := Vector2(1066, 600)

## 将 [param source] 的静态绘制替换为三段同源纹理。中间的 [param subject] 等比显示，空矩形沿用原控件的覆盖策略。
## [param middle] 表示横向可扩展区在中间。纵向范围若覆盖全图，平板只裁两侧，保留完整高度。
static func attach(source: TextureRect, subject: Rect2, middle: bool = false) -> void:
	if not Global.mobile.enabled or source.texture == null or not subject.has_area():
		return
	var art := new() # 不建立新视口，沿用上层 TextureRect 的材质和过滤策略。
	art._picture = source.texture
	art._subject = subject
	art._middle = middle
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.use_parent_material = true
	source.texture = null
	source.add_child(art)
	source.move_child(art, 0)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.resized.connect(art.queue_redraw)

## 将完整贴图均匀铺在短边。主体在长边上保持原尺寸，多余区域分给两侧边景。
func _draw() -> void:
	if _picture == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var original := _picture.get_size() # 纹理的像素尺寸与 Control 的逻辑尺寸分开。
	var axis := Vector2.AXIS_X if size.aspect() >= DESIGN.aspect() else Vector2.AXIS_Y # 横屏宽度或平板高度。
	if axis == Vector2.AXIS_Y and is_equal_approx(_subject.size.y, 1.0):
		var width := original.y * size.aspect() # 塔尖到礁石占满全高，平板可直接裁掉两侧远海。
		draw_texture_rect_region(_picture, Rect2(Vector2.ZERO, size),
			Rect2((original.x - width) * 0.5, 0.0, width, original.y))
		return
	var natural: float = DESIGN[axis] * size[1 - axis] / DESIGN[1 - axis] # 原图在当前短边下的长边长度。
	var spare: float = (size[axis] - natural) * 0.5 # 原构图中心不移动。
	var start: float = _subject.position[axis] # 主体起始边界。
	var end: float = _subject.end[axis] # 主体结束边界。
	var uv := [0.0, start, end, 1.0] # 横向分三列或纵向分三行。
	var edges := [0.0, spare + natural * start, spare + natural * end, size[axis]] # 相邻采样段共用边界。
	if _middle and axis == Vector2.AXIS_X:
		edges[1] = natural * start
		edges[2] = size.x - natural * (1.0 - end)
	for index: int in 3: # 所有区段仍使用原图 UV，水波动画的遮罩与灯塔不会错位。
		var from := Rect2(Vector2.ZERO, original) # 对应原图的像素切片。
		var to := Rect2(Vector2.ZERO, size) # 在窗口中绘制的逻辑区域。
		from.position[axis] = original[axis] * uv[index]
		from.size[axis] = original[axis] * (uv[index + 1] - uv[index])
		to.position[axis] = edges[index]
		to.size[axis] = edges[index + 1] - edges[index]
		draw_texture_rect_region(_picture, to, from)
