## 快进时的四角速度线、提示标记和按钮光圈，统一使用独立于游戏倍率的显示时钟。
extends Control

## 矢量图形的布局参考尺寸，其他视口等比适配四角与标记。
const DESIGN_SIZE := Vector2(1066.0, 600.0)
## 单条速度线从内向外掠出的周期，单位为实际秒。
const LOOP_SECONDS: float = 0.86
## 快进标记完成退场的时间，单位为实际秒。
const INTRO_SECONDS: float = 1.24
## 外缘暗衬与快进标记的阴影，用于衬出亮色轮廓。
const INK := Color("#0c161b")
## 快进标记上方带有明暗变化的底板颜色。
const PLATE_LIGHT := Color("#263b35")
## 速度线的亮芯与倍速数字，保持高亮且不频繁全屏闪烁。
const WHITE := Color("#f4ffe7")
## 快进箭头、线尾及按钮光圈的主色。
const LIME := Color("#bff078")
## 左上角的速度线起点，四角沿屏幕对角线镜像复用。
const CORNER_LANES: PackedVector2Array = [
	Vector2(-5.0, 139.0), Vector2(-5.0, 97.0), Vector2(-5.0, 54.0),
	Vector2(35.0, -5.0), Vector2(88.0, -5.0), Vector2(143.0, -5.0), Vector2(200.0, -5.0),
]
## 四角内侧共同的透视方向参考点，保证线条朝外发散。
const STREAK_ORIGIN := Vector2(326.0, 208.0)
## 四角暗衬从边缘向内收敛的轮廓，单位为参考画布像素。
const CORNER_SHADE: PackedVector2Array = [
	Vector2.ZERO, Vector2(280.0, 0.0), Vector2(0.0, 190.0),
]
## 快进标记的斜切底板，原点在标记中央。
const PLATE: PackedVector2Array = [
	Vector2(-95.0, -31.0), Vector2(110.0, -31.0), Vector2(110.0, 13.0),
	Vector2(92.0, 31.0), Vector2(-110.0, 31.0), Vector2(-110.0, -16.0),
]

## 以其布局矩形绘制光圈，和本提示位于同一 HUD 容器。
@export var speed_button: Button
## 菜单可在少数 Boss 阶段打开但不暂停，显示时仍收起提示。
@export var pause_menu: Control
## 本场战斗已提交的快进状态，暂停时保留。
var _active := false
## 循环动效相位，始终限制在 [code][0, 1)[/code]。
var _phase := 0.0
## 本次开启后的实际秒数，最多记录到快进标记退场。
var _intro_elapsed := 0.0
## 按钮外侧复用的圆角描边。
var _button_frame := StyleBoxFlat.new()
## 快进标记的闭合描边路径，由底板轮廓在初始化时生成。
var _plate_outline: PackedVector2Array


## 准备绘制资源并跟踪战斗按钮和菜单的可见状态。
func _ready() -> void:
	_button_frame.draw_center = false
	_button_frame.set_border_width_all(2)
	_button_frame.set_corner_radius_all(7)
	_button_frame.shadow_size = 6
	_plate_outline = PLATE.duplicate()
	_plate_outline.append(PLATE[0])
	speed_button.visibility_changed.connect(_refresh_visibility)
	pause_menu.visibility_changed.connect(_refresh_visibility)
	_refresh_visibility()


## 根据已提交的倍速状态 [param active] 开关提示，每次开启重播快进入场。
func set_active(active: bool) -> void:
	if _active == active:
		return
	_active = active
	if _active:
		_phase = 0.0
		_intro_elapsed = 0.0
	_refresh_visibility()


## 根据暂停状态通知 [param what] 收起或续播提示，也处理无菜单的演出暂停。
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		_refresh_visibility()


## 仅在快进的战场 HUD 中绘制，暂停或收起时停止逐帧更新。
func _refresh_visibility() -> void:
	var show_indicator: bool = _active and is_inside_tree() and can_process() \
		and speed_button.is_visible_in_tree() and not pause_menu.is_visible_in_tree() # 恢复时续接暂停前的相位。
	visible = show_indicator
	set_process(show_indicator)
	if show_indicator:
		queue_redraw()


## 将 [param delta] 换算为实际秒数，让提示与启动音效保持同一节奏。
func _process(delta: float) -> void:
	var seconds: float = delta / maxf(Engine.time_scale, 0.001) # 去除引擎倍速对帧步长的影响。
	_phase = fposmod(_phase + seconds / LOOP_SECONDS, 1.0)
	_intro_elapsed = minf(_intro_elapsed + seconds, INTRO_SECONDS)
	queue_redraw()


## 先绘制贴边速度线，再绘制按钮和短暂的矢量快进标记。
func _draw() -> void:
	if not _active or size.x <= 0.0 or size.y <= 0.0:
		return
	var unit: float = minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y) # 矢量描边与字号随短边缩放。
	var boost: float = 1.0 - smoothstep(0.12, 0.73, _intro_elapsed) # 入场线条更粗，随后回落到清晰的巡航亮度。
	_draw_corner(Vector2.ZERO, Vector2.ONE, unit, 0.00, boost)
	_draw_corner(Vector2(size.x, 0.0), Vector2(-1.0, 1.0), unit, 0.28, boost)
	_draw_corner(Vector2(0.0, size.y), Vector2(1.0, -1.0), unit, 0.53, boost)
	_draw_corner(size, -Vector2.ONE, unit, 0.77, boost)
	draw_set_transform(Vector2.ZERO)

	var breathe: float = 0.5 + 0.5 * cos(TAU * _phase) # 细光圈保留稳定的最低亮度。
	_button_frame.border_color = Color(LIME, minf(1.0, 0.80 + 0.18 * breathe + 0.15 * boost))
	_button_frame.shadow_color = Color(LIME, 0.20 + 0.15 * breathe + 0.19 * boost)
	draw_style_box(_button_frame, speed_button.get_rect().grow(2.0 + 3.0 * boost))
	if _intro_elapsed < INTRO_SECONDS:
		_draw_badge(unit)


## 以 [param corner] 为原点，按 [param mirror] 和 [param unit] 变换角部图形。
## [param offset] 错开四角的节奏，[param boost] 提升开启时的宽度与亮度。
func _draw_corner(corner: Vector2, mirror: Vector2, unit: float, offset: float, boost: float) -> void:
	draw_set_transform(corner, 0.0, mirror * unit)
	draw_polygon(CORNER_SHADE, PackedColorArray([Color(INK, 0.57 + 0.13 * boost), Color(INK, 0.0), Color(INK, 0.0)]))
	for index: int in range(CORNER_LANES.size()): # 各轨迹的长短、粗细和起点错开。
		var edge: Vector2 = CORNER_LANES[index] # 这条轨迹穿出屏幕的位置。
		var direction: Vector2 = (STREAK_ORIGIN - edge).normalized() # 由该边缘点朝透视中心的单位向量。
		var motion: float = fposmod(_phase + float(index) * 0.173 + offset, 1.0) # 单条轨迹的往复进度。
		var contrast: float = float(index % 3) * 0.5 # 三种相间线型，形成稳定的粗细对比。
		var envelope: float = smoothstep(0.0, 0.16, motion) * (1.0 - smoothstep(0.82, 1.0, motion)) # 离场与重新入场自然衔接。
		var nose: Vector2 = edge + direction * lerpf(103.0, -51.0, motion * motion) # 逐渐加速向外掠出。
		var length: float = lerpf(53.0, 105.0, contrast) * (1.0 + 0.18 * boost) # 主线和副线长短分明。
		var half_width: float = lerpf(1.7, 3.8, contrast) + 0.9 * boost # 亮芯半宽，深色外缘另外绘制。
		_draw_streak(nose, direction, length, half_width, envelope * (0.84 + 0.16 * boost))


## 从 [param nose] 沿 [param direction] 向内拖出 [param length] 像素尾迹。
## [param half_width] 为亮芯最宽处的半宽，[param opacity] 同时衰减亮芯和暗衬。
func _draw_streak(nose: Vector2, direction: Vector2, length: float, half_width: float, opacity: float) -> void:
	var ridge: Vector2 = nose + direction * length * 0.23 # 光束前锋之后是最亮最宽的位置。
	var tail: Vector2 = nose + direction * length # 融入战场的透明尾端。
	var width: Vector2 = direction.orthogonal() * half_width # 与运动方向垂直的线宽。
	var shadow := Color(INK, opacity * 0.85) # 雪地、天空或浅色 UI 边缘也能看清速度线。
	draw_polygon(PackedVector2Array([nose - direction * 6.0, ridge - width * 1.9, tail + direction * 14.0, ridge + width * 1.9]),
		PackedColorArray([Color(INK, opacity * 0.52), shadow, Color(INK, 0.0), shadow]))
	draw_polygon(PackedVector2Array([nose, ridge - width, tail, ridge + width]),
		PackedColorArray([Color(WHITE, opacity * 0.76), Color(WHITE, opacity), Color(LIME, 0.0), Color(LIME, opacity)]))


## 以 [param unit] 缩放快进标记，双箭头错峰冲入后整体向右淡出。
func _draw_badge(unit: float) -> void:
	var arrive: float = 1.0 - pow(1.0 - clampf(_intro_elapsed / 0.20, 0.0, 1.0), 3.0) # 起步迅速，停留前平滑减速。
	var leave: float = smoothstep(0.93, INTRO_SECONDS, _intro_elapsed) # 保留可读时间再退场。
	var opacity: float = smoothstep(0.0, 0.10, _intro_elapsed) * (1.0 - leave) # 标记整体透明度。
	var anchor := Vector2(size.x * 0.5, size.y * 0.222) # 位于卡栏下，短暂提示占用上部战场。
	anchor.x += lerpf(-29.0, 0.0, arrive) * unit + 25.0 * leave * unit
	var badge_scale: Vector2 = Vector2.ONE * unit * (0.91 + 0.09 * arrive - 0.06 * leave) # 小幅收放给入场留出速度感。
	draw_set_transform(anchor + Vector2(0.0, 5.0) * unit, 0.0, badge_scale)
	draw_colored_polygon(PLATE, Color(INK, opacity * 0.52))
	draw_set_transform(anchor, 0.0, badge_scale)
	var top := Color(PLATE_LIGHT, opacity * 0.99) # 向上受光的斜切底板色。
	var bottom := Color(INK, opacity * 0.98) # 为箭头和文字留足对比度的底板色。
	draw_polygon(PLATE, PackedColorArray([top, top, bottom, bottom, bottom, top]))
	draw_polyline(_plate_outline, Color(LIME, opacity * 0.64), 1.35, true)
	draw_line(Vector2(-96.0, -30.0), Vector2(-44.0, -30.0), Color(LIME, opacity), 2.6, true)
	draw_line(Vector2(-25.0, -17.0), Vector2(-25.0, 17.0), Color(WHITE, opacity * 0.26), 1.0, true)
	_draw_chevron(Vector2(-81.0, 0.0), 0.00, LIME, opacity)
	_draw_chevron(Vector2(-51.0, 0.0), 0.08, WHITE, opacity)
	var font: Font = get_theme_default_font() # 复用战斗字体和中文回退。
	draw_string(font, Vector2(-12.0, 15.0), speed_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 40, Color(WHITE, opacity))
	draw_string(font, Vector2(50.0, 7.0), Global.localization.revision_text("ui.ui.main_game_ui.battle_speed_indicator._draw_badge", "快进"), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 19, Color(LIME, opacity))
	var sweep: float = smoothstep(0.08, 0.58, _intro_elapsed) # 一次擦亮顶部斜边的高光。
	var sheen: float = sin(PI * sweep) * opacity # 进出均柔化，避免循环闪烁。
	var glint_x: float = lerpf(-73.0, 102.0, sweep) # 由左向右追随两枚箭头。
	draw_line(Vector2(glint_x - 25.0, -30.0), Vector2(glint_x, -30.0), Color(WHITE, sheen), 2.4, true)
	draw_set_transform(Vector2.ZERO)


## 在 [param center] 绘制 [param tint] 色的折角箭头，按 [param delay] 实际秒错开入场。
## [param opacity] 来自标记的整体透明度，退场时共同收起。
func _draw_chevron(center: Vector2, delay: float, tint: Color, opacity: float) -> void:
	var progress: float = 1.0 - pow(1.0 - clampf((_intro_elapsed - delay) / 0.17, 0.0, 1.0), 3.0) # 速度先快后缓。
	var origin: Vector2 = center + Vector2(lerpf(-15.0, 0.0, progress), 0.0) # 箭头沿所指方向冲入。
	var light: float = smoothstep(delay, delay + 0.10, _intro_elapsed) * opacity # 第二枚箭头稍晚显形。
	draw_polygon(PackedVector2Array([
		origin + Vector2(-10.0, -17.0), origin + Vector2(-1.0, -17.0),
		origin + Vector2(17.0, 0.0), origin + Vector2(-1.0, 17.0), origin + Vector2(-10.0, 17.0),
	]), PackedColorArray([Color(tint, light * 0.54), Color(tint, light), Color(tint, light),
		Color(tint, light), Color(tint, light * 0.54)]))
