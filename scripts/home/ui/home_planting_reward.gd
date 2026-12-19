## 单盆采收回执的局部动效。只显示已经到账的收益，不参与点击或发奖。
extends Control

## 金币盘面的明暗层次。
const GOLD := Color("#ffdd85")
## 盘面内缘与刻纹的暗色。
const GOLD_INK := Color("#80501d")
## 卡片翻至背面时的深绿底色。
const CARD_BACK := Color("#305d51")

## 钱币图案和卡片描边共用当次收益的强调色。
var _accent := GOLD
## 金币回执绘制三枚飞起的钱币；卡片回执使用单卡翻转。
var _gold := false
## 按 0 至 1 采样动效，控件闲置时不更新。
var _phase := 0.0
## 当前回执的单次播放，切盆或收起时销毁。
var _motion: Tween
## 从左侧插图旁显示的到账内容。
var _caption: Label
## 带圆角的深绿底板，随回执一起出场。
var _surface := StyleBoxFlat.new()
## 调整过尺寸与位置的底板区域，单位为逻辑像素。
var _plate := Rect2()

## 组装一次展示控件，复用家园字体。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.bg_color = Color("#213d36")
	_surface.set_border_width_all(1)
	_surface.set_corner_radius_all(12)
	_surface.shadow_color = Color("#0c201ccc")
	_surface.shadow_size = 6
	_surface.shadow_offset = Vector2(0, 3)
	_caption = Label.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_caption.add_theme_font_size_override("font_size", 19)
	add_child(_caption)
	resized.connect(_layout)
	hide()

## 显示 [param caption]；[param gold] 选择金币动画，否则使用卡片翻面和 [param accent] 品质色。
func start(caption: String, gold: bool, accent: Color) -> void:
	clear()
	_gold = gold
	_accent = GOLD if gold else accent
	_surface.border_color = _accent.darkened(.22)
	_caption.text = caption
	_caption.add_theme_color_override("font_color", _accent.lightened(.15))
	_set_phase(0.0)
	show()
	_motion = create_tween()
	_motion.tween_method(_set_phase, 0.0, 1.0, 1.42)
	_motion.tween_callback(hide)

## 收起时终止当前回执；下次播放从第一帧开始。
func clear() -> void:
	if is_instance_valid(_motion):
		_motion.kill()
	hide()

## 用 [param phase] 采样局部动画，位置变化时保留播放进度。
func _set_phase(phase: float) -> void:
	_phase = phase
	modulate.a = smoothstep(0.0, .14, phase) * (1.0 - smoothstep(.73, 1.0, phase))
	_layout()

## 将短暂回执定位在内容区的上半部，底部操作仍可见。
func _layout() -> void:
	var width := minf(270.0, maxf(1.0, size.x - 30.0)) # 窄窗口保留外侧边距。
	var rise := 18.0 * (1.0 - smoothstep(0.0, .35, _phase)) - 7.0 * smoothstep(.70, 1.0, _phase) # 入场轻抬，出场略上浮。
	_plate = Rect2((size.x - width) * .5, clampf(size.y * .32, 52.0, 108.0) + rise, width, 58.0)
	_caption.position = _plate.position + Vector2(62, 0)
	_caption.size = Vector2(maxf(0.0, width - 72.0), _plate.size.y)
	queue_redraw()

## 按奖励种类绘制局部插图与展开的光点，空闲时没有重绘。
func _draw() -> void:
	if _plate.size.x <= 1.0:
		return
	draw_style_box(_surface, _plate)
	var center := _plate.position + Vector2(31, 28) # 图案在底板左侧居中，文字不随翻面变形。
	if _gold:
		_draw_coins(center)
	else:
		_draw_card(center)
	var travel := smoothstep(.12, .62, _phase) # 光点向外展开后迅速隐去。
	var ink := Color(_accent, 1.0 - smoothstep(.38, .72, _phase)) # 色相随到账奖品。
	for index: int in 4: # 四粒光点的出射角按上半弧分布。
		var angle := -PI + .3 + float(index) * .83 # 避开左侧底板边缘及正文。
		var point := center + Vector2.from_angle(angle) * lerpf(12.0, 28.0, travel) # 飞离插图中心。
		var arm := lerpf(3.0, 1.0, travel) # 扩散时逐渐收小。
		draw_line(point - Vector2(arm, 0), point + Vector2(arm, 0), ink, 1.4, true)
		draw_line(point - Vector2(0, arm), point + Vector2(0, arm), ink, 1.4, true)

## 从 [param center] 扇出三枚金币；主币在同一位置停留供识别。
func _draw_coins(center: Vector2) -> void:
	for index: int in [-1, 1, 0]: # 先画两枚侧币，再叠上带刻纹的主币。
		var large := index == 0 # 主币大小和停留时间都更明显。
		var time := clampf((_phase - absf(index) * .055) / .46, 0.0, 1.0) # 侧币略晚弹出。
		var fan := smoothstep(0.0, .7, time) # 扇出的形状由三枚独立钱币构成。
		var spot := center + Vector2(index * 14.5 * fan, 12.0 * (1.0 - time) - sin(time * PI) * (13.0 if large else 19.0)) # 先弹起再落位。
		var radius := 12.0 if large else 8.5 # 逻辑像素半径。
		var turn := lerpf(.24, 1.0, absf(cos(time * TAU))) # 转侧面时只收缩横向。
		draw_set_transform(spot, float(index) * .16, Vector2(turn, 1.0))
		draw_circle(Vector2(0, 2), radius, GOLD_INK, true, -1.0, true)
		draw_circle(Vector2.ZERO, radius, GOLD, true, -1.0, true)
		draw_arc(Vector2.ZERO, radius - 2.0, 0.0, TAU, 24, Color("#b47834"), 1.2, true)
		draw_line(Vector2(-2, 3), Vector2(2, -3), GOLD_INK, 1.6, true)
	draw_set_transform(Vector2.ZERO)

## 在 [param center] 翻出带品质色和植物纹章的卡片图案。
func _draw_card(center: Vector2) -> void:
	var turn := smoothstep(0.0, .39, _phase) # 前半次旋转显示卡背，随后停在正面。
	var face := turn >= .5 # 卡背时不透出正面图案。
	var foreshorten := maxf(.10, absf(cos(turn * PI))) # 保留翻至侧面的薄边。
	var tilt := lerpf(-.25, .07, turn) # 入场稍微偏斜，停留时方便辨认。
	var spot := center + Vector2(1, (1.0 - turn) * 10.0) # 翻面同时从底缘升起。
	draw_set_transform(spot, tilt, Vector2(foreshorten, 1.0))
	draw_rect(Rect2(-13, -19, 28, 40), Color("#152a24"))
	draw_rect(Rect2(-14, -21, 28, 40), _accent)
	draw_rect(Rect2(-12, -19, 24, 36), Color("#f5ebd1") if face else CARD_BACK)
	if face:
		draw_colored_polygon(PackedVector2Array([Vector2(-8, 4), Vector2(-7, -3), Vector2(-2, -8), Vector2(7, -9), Vector2(7, -1), Vector2(2, 5), Vector2(-4, 7)]), CARD_BACK)
		draw_line(Vector2(-7, 8), Vector2(3, -5), Color("#8eb79d"), 1.7, true)
		draw_line(Vector2(-7, 13), Vector2(7, 13), _accent.darkened(.18), 1.3, true)
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(-7, -1), Vector2(0, -10), Vector2(7, -1), Vector2(0, 8)]), _accent.darkened(.12))
	draw_set_transform(Vector2.ZERO)
