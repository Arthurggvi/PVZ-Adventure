## 不日城静态广告：三套独立矢量版式，基准画布512×288。
## 只绘制纸感色块、排版和几何，不包含渐变、发光、雨或反射；由屏幕材质统一合成。
## 可作为Node2D子节点，也可在其他CanvasItem的_draw中调用静态绘制入口。
extends Node2D

## 已完成并可用的版式数量，编号在街区生命周期内保持固定。
const DESIGN_COUNT: int = 3
## 原始设计尺寸；运行时按真实内屏投影矩形缩放。
const DESIGN_SIZE: Vector2 = Vector2(512.0, 288.0)
## 克制的紫黑底色，用于酒店广告。
const INK: Color = Color(0.1059, 0.0980, 0.1294, 1.0)
## 略暖的骨白，作为主要文字与展览海报底色。
const BONE: Color = Color(0.8588, 0.8353, 0.7804, 1.0)
## 灰金为承托色，保持低饱和。
const GOLD: Color = Color(0.5294, 0.4902, 0.4078, 1.0)
## 暗朱红只占很小面积，供票签和日期强调使用。
const RED: Color = Color(0.5686, 0.1765, 0.1647, 1.0)
## 低对比说明文字，不承担远处的主要阅读信息。
const QUIET: Color = Color(0.5098, 0.5020, 0.5255, 1.0)
## 商业交通广告的中性炭灰底色。
const CHARCOAL: Color = Color(0.1216, 0.1216, 0.1373, 1.0)

## 当前版式编号：0酒店、1画廊、2夜间交通。
@export_range(0, 2, 1) var design_index: int = 0:
	set(value):
		design_index = posmod(value, DESIGN_COUNT)
		queue_redraw()
## 实际绘制尺寸，位置由节点本身承担。
var _draw_size: Vector2 = DESIGN_SIZE
## 可选的项目字体；为空时使用Godot内置后备字体，避免额外资产依赖。
var _font: Font


## 配置版式与父节点局部坐标中的目标屏幕。
## [param index] 为固定版式编号；[param target_rect] 为实际内屏矩形，不含外框。
func configure(index: int, target_rect: Rect2) -> void:
	design_index = posmod(index, DESIGN_COUNT)
	position = target_rect.position
	_draw_size = Vector2(maxf(1.0, target_rect.size.x), maxf(1.0, target_rect.size.y))
	queue_redraw()


## 更换可选字体；[param font] 为空则使用内置字体，不会读取系统字体或安装字体包。
func set_advertisement_font(font: Font) -> void:
	_font = font
	queue_redraw()


## 只有版式或尺寸改变时才重绘，无逐帧动画和计时器。
func _draw() -> void:
	draw_advertisement(self, Rect2(Vector2.ZERO, _draw_size), design_index, _font)


## 在调用者的_draw回调里绘制广告。
## [param canvas] 为正在绘制的CanvasItem；[param target_rect] 为其局部内屏矩形。
## [param index] 为版式编号；[param font] 为可选字体。
## 本函数结束时把draw变换恢复为单位变换，应在调用者默认draw变换下使用。
static func draw_advertisement(canvas: CanvasItem, target_rect: Rect2, index: int = 0, font: Font = null) -> void:
	if not is_instance_valid(canvas) or target_rect.size.x <= 0.0 or target_rect.size.y <= 0.0:
		return
	var active_font: Font = font if font != null else ThemeDB.fallback_font # 项目字体优先，内置字体兜底。
	var normalized_index: int = posmod(index, DESIGN_COUNT) # 任意稳定街区编号都能映射到有效版式。
	var draw_scale: Vector2 = target_rect.size / DESIGN_SIZE # 目标屏幕包含统一相机产生的纵向投影缩短。
	canvas.draw_set_transform(target_rect.position, 0.0, draw_scale)
	match normalized_index:
		0:
			_draw_nocturne(canvas, active_font)
		1:
			_draw_gallery(canvas, active_font)
		2:
			_draw_night_service(canvas, active_font)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 返回可读版式名称，供导演预览或日志使用；[param index] 为版式编号。
static func get_design_name(index: int) -> String:
	match posmod(index, DESIGN_COUNT):
		0:
			return "NOCTURNE / AFTER HOURS"
		1:
			return "CITY GALLERY / FORM IN SILENCE"
		_:
			return "NIGHT SERVICE / 24 H"


## 返回屏幕建议出光色，供外部灯光合成；[param index] 为版式编号。
## 此颜色只描述广告综合色调，本组件不会自行创建发光材质或灯光。
static func get_light_tint(index: int) -> Color:
	match posmod(index, DESIGN_COUNT):
		1:
			return Color(0.80, 0.77, 0.70)
		2:
			return Color(0.57, 0.55, 0.52)
		_:
			return Color(0.59, 0.55, 0.50)


## 酒店版式：左侧大字、右侧建筑拱洞，灰金承托，保留大块暗面。
## [param canvas] 为绘制对象；[param font] 为实际使用的字体。
static func _draw_nocturne(canvas: CanvasItem, font: Font) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, DESIGN_SIZE), INK)
	_tracked_text(canvas, font, "NOCTURNE", Vector2(30.0, 45.0), 19, 3.5, BONE)
	canvas.draw_line(Vector2(30.0, 62.0), Vector2(258.0, 62.0), GOLD, 1.0, true)
	_text(canvas, font, "AFTER", Vector2(27.0, 137.0), 66, BONE)
	_text(canvas, font, "HOURS.", Vector2(27.0, 202.0), 66, BONE)
	# 右侧是一座开口的实色拱门，两层轮廓形成建筑意象，不画科技圆环。
	_arch_fill(canvas, Vector2(404.0, 119.0), 54.0, 235.0, GOLD)
	_arch_fill(canvas, Vector2(404.0, 119.0), 39.0, 235.0, INK)
	canvas.draw_rect(Rect2(399.0, 143.0, 4.0, 48.0), BONE)
	canvas.draw_rect(Rect2(350.0, 234.0, 108.0, 2.0), GOLD)
	_tracked_text(canvas, font, "ROOMS ABOVE THE CITY", Vector2(30.0, 249.0), 11, 1.1, QUIET)
	_text(canvas, font, "OPEN LATE", Vector2(380.0, 260.0), 11, Color(0.69, 0.36, 0.32))


## 画廊版式：骨白纸面、左侧主标题、右侧三面折形雕塑。
## [param canvas] 为绘制对象；[param font] 为实际使用的字体。
static func _draw_gallery(canvas: CanvasItem, font: Font) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, DESIGN_SIZE), BONE)
	_tracked_text(canvas, font, "THE CITY GALLERY", Vector2(30.0, 42.0), 12, 1.45, INK)
	_text(canvas, font, "FORM", Vector2(25.0, 128.0), 86, INK)
	_text(canvas, font, "IN SILENCE", Vector2(30.0, 170.0), 28, INK)
	# 三个稳定实色平面构成折形雕塑，靠比例与留白建立层次。
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(356.0, 64.0), Vector2(394.0, 38.0),
		Vector2(464.0, 65.0), Vector2(425.0, 91.0),
	]), Color(0.39, 0.37, 0.40))
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(425.0, 91.0), Vector2(464.0, 65.0),
		Vector2(443.0, 198.0), Vector2(404.0, 225.0),
	]), GOLD)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(356.0, 64.0), Vector2(425.0, 91.0),
		Vector2(404.0, 225.0), Vector2(336.0, 198.0),
	]), INK)
	canvas.draw_line(Vector2(380.0, 80.0), Vector2(362.0, 188.0), Color(0.32, 0.30, 0.33), 1.5, true)
	canvas.draw_rect(Rect2(30.0, 205.0, 12.0, 4.0), RED)
	_text(canvas, font, "EXHIBITION 03", Vector2(52.0, 212.0), 13, RED)
	canvas.draw_line(Vector2(30.0, 233.0), Vector2(482.0, 233.0), Color(0.66, 0.63, 0.58), 1.0, true)
	_text(canvas, font, "NEW WORKS / EVERY EVENING", Vector2(30.0, 260.0), 11, INK)
	_text(canvas, font, "03 - 30", Vector2(431.0, 260.0), 11, INK)


## 夜间交通版式：不对称文字块与两条切角竖带，红色只用于小票签。
## [param canvas] 为绘制对象；[param font] 为实际使用的字体。
static func _draw_night_service(canvas: CanvasItem, font: Font) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, DESIGN_SIZE), CHARCOAL)
	canvas.draw_rect(Rect2(30.0, 27.0, 62.0, 23.0), RED)
	_text(canvas, font, "24 H", Vector2(42.0, 44.0), 14, BONE)
	_tracked_text(canvas, font, "CITY TRANSIT", Vector2(111.0, 43.0), 12, 1.4, QUIET)
	_text(canvas, font, "NIGHT", Vector2(27.0, 137.0), 67, BONE)
	_text(canvas, font, "SERVICE", Vector2(29.0, 190.0), 49, BONE)
	# 竖带的切角与错位呼应移动方向，保持大色块和明确轮廓。
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(372.0, 62.0), Vector2(402.0, 62.0),
		Vector2(402.0, 204.0), Vector2(372.0, 234.0),
	]), BONE)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(425.0, 91.0), Vector2(444.0, 72.0),
		Vector2(444.0, 214.0), Vector2(425.0, 233.0),
	]), GOLD)
	canvas.draw_line(Vector2(343.0, 63.0), Vector2(343.0, 234.0), GOLD, 1.0, true)
	canvas.draw_rect(Rect2(373.0, 249.0, 71.0, 2.0), GOLD)
	_text(canvas, font, "AFTER DARK / EVERY HOUR", Vector2(30.0, 249.0), 11, QUIET)
	_text(canvas, font, "07", Vector2(453.0, 45.0), 17, GOLD)


## 绘制固定字号文本；[param canvas] 绘制对象，[param font] 字体，[param value] 内容。
## [param baseline] 为左侧基线位置，[param size] 字号，[param color] 为纯色文字。
static func _text(canvas: CanvasItem, font: Font, value: String, baseline: Vector2, size: int, color: Color) -> void:
	canvas.draw_string(font, baseline, value, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


## 绘制带字距的短品牌行，避免依赖某款系统字体的专属排版指标。
## [param canvas] 绘制对象，[param font] 字体，[param value] 内容，[param baseline] 基线。
## [param size] 字号，[param spacing] 每字后额外距离，[param color] 文字颜色。
static func _tracked_text(canvas: CanvasItem, font: Font, value: String, baseline: Vector2, size: int, spacing: float, color: Color) -> void:
	var cursor: Vector2 = baseline # 当前字符基线，每个字依其真实宽度推进。
	for character in value: # 当前英文字符，按实际字宽推进。
		_text(canvas, font, character, cursor, size, color)
		cursor.x += font.get_string_size(character, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x + spacing


## 绘制实心拱形；[param canvas] 绘制对象，[param spring] 起拱中心，[param radius] 半径。
## [param bottom] 为底部Y坐标，[param color] 为填色；使用有序多边形避免额外纹理。
static func _arch_fill(canvas: CanvasItem, spring: Vector2, radius: float, bottom: float, color: Color) -> void:
	var points: PackedVector2Array = PackedVector2Array() # 从左下角沿上半圆到右下角的有序边界。
	points.append(Vector2(spring.x - radius, bottom))
	for step in range(25): # 上半圆边界的采样序号。
		var angle: float = PI + float(step) * PI / 24.0 # 上半圆从左端经顶部到右端。
		points.append(spring + Vector2(cos(angle), sin(angle)) * radius)
	points.append(Vector2(spring.x + radius, bottom))
	canvas.draw_colored_polygon(points, color)
