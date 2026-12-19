## 主城纸角和悬赏册页共用的实体铆钉。只在原像素比例下绘制，接触点对应海滨母图上的原钉。
extends Node2D

## 海滨城镇母图尺寸，两侧适配同一视口，不使用窗口的物理像素作排版。
const CANVAS := Vector2(1672.0, 941.0)
## 原画报纸左下钉头的中心。
const ANCHOR := Vector2(1028.5, 726.0)
## 按压动作的最大取景增量。悬赏令与主城都以原画倍率为基准。
const LENS_PUSH := 0.055
## 钉在原木板上的印刷品四角，按母图像素计，顺序为左上、右上、右下、左下。
const BROADSIDE := [Vector2(1021.0, 635.0), Vector2(1148.0, 590.0),
	Vector2(1148.0, 692.0), Vector2(1021.0, 737.0)]
## 常驻城镇的贴图按纸面原尺寸准备，取景才准备细版。
const BOARD_PRINT := "res://assets/adventure/ui/daily_trial/harbor_broadside_board.res"
## 高清印版沿用原始像素，原生纹理导入允许现有批次在桌面后台解码。
const CLOSE_PRINT := "res://assets/adventure/ui/daily_trial/harbor_broadside.webp"

## 压下后钉帽接近纸面，轮廓中心和固定点始终重合。
var _pressure := 0.0
## 悬赏厅的压条长度，按城镇母图像素计。城镇一侧已有原画纸边。
var rule_span := 0.0
## 只有城镇的铆钉负责挂起告示报纸。
var board_print: Texture2D
## 城镇放大率由父画布提供，纸张沿木板同倍率变化。
var board_lens := 1.0
## 报纸随环境亮度变化，活字和画一起接受光照。
var board_tint := Color.WHITE

## [param hour] 是主城已采样的当地时刻。低角度受光下纸张保持原板的冷灰。
static func broadside_tint(hour: float) -> Color:
	var sun := sin((hour - 6.0) * TAU / 24.0) # 只取同一时钟的照度包络，保留昼夜色调。
	return Color("829094").lerp(Color("e2d0ae"), smoothstep(-0.15, 0.58, sun))

## [param pressure] 从静置的 0 到接触的 1，只改变钉头与接触影。
func set_pressure(pressure: float) -> void:
	var next := clampf(pressure, -0.18, 1.0) # 镜头匀速段会多次保持与纸面接触。
	if is_equal_approx(_pressure, next):
		return
	_pressure = next
	queue_redraw()

## [param extent] 为视口逻辑尺寸。两边复用同一母图坐标约定。
func fit_page(extent: Vector2) -> void:
	var fit := minf(extent.x / CANVAS.x, extent.y / CANVAS.y) # 适配主城仍使用的等比留边。
	scale = Vector2.ONE * fit
	position = (extent - CANVAS * fit) * 0.5 + ANCHOR * fit

## 钉帽以曲面高光、内沿和接触阴影表现硬质黄铜，绘图范围仅覆盖原钉。
func _draw() -> void:
	if board_print != null:
		var shape := PackedVector2Array() # 四角仍在木板上，缩放与下方原画保持一致。
		for corner: Vector2 in BROADSIDE: # 补偿独立钉帽的逆比例。
			shape.append((corner - ANCHOR) * board_lens)
		draw_polygon(shape, PackedColorArray([board_tint]), PackedVector2Array([
			Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]), board_print)
	if rule_span > 0.0:
		var tilt := -0.38 * smoothstep(0.40, 1.0, _pressure) # 接触帧沿城镇纸角的斜边，释放时先展平。
		var span := lerpf(rule_span, 119.0, smoothstep(0.0, 0.40, _pressure)) # 平放后的压条才延伸到底线。
		draw_line(Vector2.ZERO, Vector2.from_angle(tilt) * span, Color("b790624d"), 1.25, true)
	var reach := lerpf(1.24, 0.48, _pressure) # 压紧后画在材质下方的接触影靠回钉帽。
	var lift := lerpf(0.74, 0.0, _pressure) # 钉帽移动不到一个原画像素。
	var crown := Vector2(0.0, -lift) # 两侧景别共享钉心和高光方向。
	draw_set_transform(Vector2(0.6, reach), 0.0, Vector2(1.17, 0.75))
	draw_circle(Vector2.ZERO, 4.5, Color("3022168c"), true, -1.0, true)
	draw_set_transform(crown, 0.0, Vector2(1.0, lerpf(0.90, 0.77, _pressure)))
	draw_circle(Vector2.ZERO, 4.05, Color("443321"), true, -1.0, true)
	draw_circle(Vector2(0.0, -0.26), 3.32, Color("98713d"), true, -1.0, true)
	draw_circle(Vector2(-0.46, -0.67), 2.68, Color("b28b4f"), true, -1.0, true)
	draw_arc(Vector2(-0.07, -0.45), 2.95, -2.86, -1.2, 11, Color("d9b771"), 0.68, true)
	draw_arc(Vector2(0.12, -0.12), 2.7, 0.05, 1.70, 11, Color("5d4229"), 0.57, true)
	draw_set_transform(Vector2.ZERO)
