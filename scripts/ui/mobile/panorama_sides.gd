## 扩绘的左右画带随原画机位移动。宽度变化只影响额外景物，原画坐标和命中多边形保持不变。
extends Control

## 与中央原画有少量重叠的两段原生纹理，图集由场景批次加载。
var _strip: Texture2D
## 图集中对应原画左右边界的列号，单位为像素。
var _joins: Vector2
## 图集第一条画带的宽度，第二条紧贴其后。
var _split: float
## 由两幅画作的同一实景地标标定的自然倍率。
var _natural: float
## 当前横向倍率，极端宽屏下只延展外侧的景物。
var _ratio: float
## 平板及折叠屏在上下方向的扩绘图集。
var _upright: Texture2D
## 上下两段分界行。
var _row: float
## 两条横边在图集内的像素位置。
var _lines: Vector2
## 横向和纵向都使用中央原画的等比投影。
var _vertical := false

## [param artwork] 是母图尺寸。[param strip] 的左右段以 [param split] 分隔。
## [param joins] 对应两条原画接缝，[param ratio] 是从画带像素到场景单位的换算比例。
func configure(artwork: Vector2, strip: Texture2D, split: float, joins: Vector2, ratio: float) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = artwork
	_strip = strip
	_split = split
	_joins = joins
	_natural = ratio
	_ratio = ratio

## [param strip] 是上下画带，[param split] 为分界行，[param joins] 对应原画的顶边与底边。
func configure_height(strip: Texture2D, split: float, joins: Vector2) -> void:
	_upright = strip
	_row = split
	_lines = joins

## [param margins] 是两轴各侧空出的原画单位数。镜头推进时不移动拼接点。
func fit(margins: Vector2) -> void:
	var portrait := margins.y > margins.x # 横屏平板会增加上下可见区域。
	var texture := _upright if portrait else _strip # 根据缺少画面的方向选择场景已持有的图集。
	visible = margins[margins.max_axis_index()] > 0.01 and texture != null
	if not visible:
		return
	var seam := _lines if portrait else _joins # 纵向使用分界行，横向使用分界列。
	var coverage := minf(seam.x, (texture.get_height() if portrait else texture.get_width()) - seam.y) # 两侧要同时盖满。
	var base := size.x / _upright.get_width() if portrait else _natural # 纵向插画和原画等宽。
	var ratio := maxf(base, (maxf(margins.x, margins.y) + 1.0) / coverage) # 超出图集自然尺寸时只延长画带。
	if portrait != _vertical or not is_equal_approx(_ratio, ratio):
		_vertical = portrait
		_ratio = ratio
		(material as ShaderMaterial).set_shader_parameter("extra_height", portrait)
		queue_redraw()

## 图集只保留两侧，中央场景及动态效果仍由原来的合成器绘制。
func _draw() -> void:
	if _vertical:
		var height := _upright.get_height() - _row # 图集后段高度。
		var base := size.y - (_lines.y - _row) * _ratio # 后段在原画底部的起点。
		draw_texture_rect_region(_upright, Rect2(0, -_lines.x * _ratio, size.x, _row * _ratio), Rect2(0, 0, _upright.get_width(), _row))
		draw_texture_rect_region(_upright, Rect2(0, base, size.x, height * _ratio), Rect2(0, _row, _upright.get_width(), height))
		return
	if _strip == null:
		return
	var width := _strip.get_width() - _split # 图集后段宽度。
	var right := size.x - (_joins.y - _split) * _ratio # 后段在母图中的起始横坐标。
	draw_texture_rect_region(_strip, Rect2(-_joins.x * _ratio, 0, _split * _ratio, size.y), Rect2(0, 0, _split, _strip.get_height()))
	draw_texture_rect_region(_strip, Rect2(right, 0, width * _ratio, size.y), Rect2(_split, 0, width, _strip.get_height()))
