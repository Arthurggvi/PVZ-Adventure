## 固定战场外的常春藤。沿较长的边绘制，近游戏区保留细金线，余下位置用深绿底收边。
extends Control

## 右边或下边需要把细边翻到朝向棋盘的一侧。
var trailing := false
## 平板的装饰沿水平方向生长，手机沿垂直方向生长。
var _horizontal := false
## 深底色遮住原本在画外等待入场的单位。
const BASE := Color("102c2c")
## 仅当真的出现宽高差时，左右两端按需共享一张引擎纹理。
var _foliage: Texture2D

## [param area] 是内容区以外的矩形，[param horizontal] 区分上下和左右留边。
func place(area: Rect2, horizontal: bool) -> void:
	if _foliage == null and minf(area.size.x, area.size.y) >= 4.0:
		_foliage = load("res://assets/adventure/ui/mobile_foliage.res") as Texture2D
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_horizontal = horizontal
	visible = area.has_area()
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	position = area.position
	size = area.size.max(Vector2.ZERO)
	queue_redraw()

## 将卷叶的 [param across] 和 [param along] 局部坐标换到当前边，零点靠近游戏内容。
func _point(across: float, along: float) -> Vector2:
	var width := size.y if _horizontal else size.x # 垂直游戏边界的可见厚度。
	var x := across if trailing else width - across # 让两个画框内沿始终面对画面。
	return Vector2(along, x) if _horizontal else Vector2(x, along)

## 只在窗口尺寸变化时重画。两端取原图的不同部分，裁剪到装饰区，不拉伸叶片。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BASE)
	var width := size.y if _horizontal else size.x # 实际画框宽度与设备比例相关。
	var length := size.x if _horizontal else size.y # 允许任意长度。
	if width < 4.0:
		return
	if _foliage != null:
		var art := _foliage.get_size() # 竖构图的原画按长边取景。
		var ratio := maxf(size.x / art.x, size.y / art.y) # 手机贴合长边，平板贴合上下边。
		var crop := size / ratio # 对应实际留边的纹理像素。
		var origin := (art - crop) * (0.79 if trailing else 0.17) # 两侧各取一簇独立花叶。
		draw_texture_rect_region(_foliage, Rect2(Vector2.ZERO, size), Rect2(origin, crop))
	var edge := minf(10.0, width * 0.35) # 紧贴游戏画面的木质暗边与黄铜线。
	draw_line(_point(edge * 0.5, 0), _point(edge * 0.5, length), Color("172c29"), edge)
	draw_line(_point(1.1, 0), _point(1.1, length), Color("c5a169"), 1.9)
	draw_line(_point(edge, 0), _point(edge, length), Color("6b7952"), 1.4)
	if width > 27.0:
		for ratio: float in [0.13, 0.5, 0.87]: # 内侧铆钉固定在画框上。
			var pivot := _point(edge, length * ratio) # 菱形装饰中心。
			draw_colored_polygon(PackedVector2Array([pivot + Vector2.UP * 7, pivot + Vector2.RIGHT * 6,
				pivot + Vector2.DOWN * 7, pivot + Vector2.LEFT * 6]), Color("b99352"))
			draw_circle(pivot, 2.75, Color("31453b"))
