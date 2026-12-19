## 予你信函的透视演出。信封、铰接封舌、带弧度的信纸和碎蜡使用同一个局部纸面空间。
extends Node2D

## 等比缩放信件时所用的战场设计尺寸。
const DESIGN := Vector2(1066.0, 600.0)
## 尺寸均为信件局部设计像素。
const HALF_WIDTH: float = 149.0
## 封舌沿信封上口翻转的轴。
const HINGE: float = -75.0
## 信封下沿，前后夹层在该处留有厚度。
const BASE: float = 79.0
## 透视投影焦距，深度坐标越大越接近视点。
const FOCAL: float = 720.0
## 航邮纹的藏青印色。
const INK := Color("273052")
## 蓝紫封套背衬。
const INDIGO := Color("565584")
## 纤维纸主色，适度留暖色以区别蓝冷信封。
const CREAM := Color("fff1d5")
## 信纸边角的烫印箔色。
const FOIL := Color("d9a772")
## 开封光缝与雨中反照。
const LUMEN := Color("c6ebff")
## 航邮脊条、拓印与封蜡的玫红。
const WAX := Color("a23d65")
## 未翻转的纸料采样边界，确保不同拆件纹理不随镜头滑动。
const QUAD_UV: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]

## 按需生成并跨施放复用，保留细纸纤维与纵向压纹。
static var _grain: Texture2D
## 背后阴影和透光共用的小尺寸柔光。
static var _glow: GradientTexture2D
## 开信演出当前的归一化时间。
var _time: float = 0.0
## 全部绘制层共用的入离场透明度。
var _opacity: float
## 信件围绕水平轴倾斜，单位弧度。
var _pitch: float
## 信件围绕竖直轴转动，单位弧度。
var _yaw: float

## 首次施放时才准备小分辨率静态材质，采用局部随机数保留原生抽选顺序。
func _ready() -> void:
	texture_filter = TEXTURE_FILTER_LINEAR
	if _grain == null:
		_grain = _make_grain()
	if _glow == null:
		var ramp := Gradient.new() # 柔光边缘自然衰减到透明。
		ramp.offsets = PackedFloat32Array([0.0, 0.32, 0.67, 1.0])
		ramp.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.66), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
		_glow = GradientTexture2D.new()
		_glow.width = 128
		_glow.height = 128
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.gradient = ramp

## [param progress] 由信函原生实际秒时间轴提供，取值为 0 到 1。
func paint(progress: float) -> void:
	_time = progress
	queue_redraw()

## 调度受力、断蜡、翻折、抽纸、烫印、移交的绘制顺序。
func _draw() -> void:
	if _time <= 0.0 or _time >= 1.0:
		return
	var arrival: float = ease(clampf(_time / 0.22, 0.0, 1.0), 0.36) # 信封进场快速，进入受力姿势前减速。
	var pinch: float = smoothstep(0.14, 0.29, _time) * (1.0 - smoothstep(0.30, 0.42, _time)) # 徒手掀开时先施力再弹开。
	var hinge: float = 2.88 * smoothstep(0.30, 0.63, _time) # 封舌先抬至接近侧面，再翻向背面。
	var lift: float = smoothstep(0.42, 0.76, _time) # 信纸在蜡封已经断开后从夹层抽出。
	var ink: float = smoothstep(0.58, 0.76, _time) # 纸露出大半后才揭晓内部墨印。
	var exit: float = smoothstep(0.89, 1.0, _time) # 留出完整展信姿势，再让借用角色的切入接管战场。
	var view: Rect2 = get_global_transform_with_canvas().affine_inverse() * get_viewport().get_visible_rect() # 支持窗口画布缩放。
	var fit: float = minf(view.size.x / DESIGN.x, view.size.y / DESIGN.y) # 保持信件宽高比。
	var stage: Vector2 = view.get_center() + Vector2(222.0 * (1.0 - arrival) - 106.0 * exit, 55.0 - 72.0 * (1.0 - arrival) + 45.0 * exit) * fit # 信件落进局部舞台，结束时向左下退开。
	var scale_factor: float = fit * lerpf(0.63, 1.02, arrival) * (1.0 + 0.044 * lift - 0.19 * exit) # 抽纸略向镜头靠近。
	_opacity = smoothstep(0.0, 0.15, _time) * (1.0 - exit)
	_pitch = lerpf(0.23, -0.22, arrival) + 0.31 * pinch + 0.19 * lift
	_yaw = lerpf(-0.70, 0.16, arrival) - 0.26 * lift - 0.29 * exit
	draw_set_transform(stage, lerpf(-0.25, 0.055, arrival) - 0.11 * pinch - 0.12 * lift + exit * 0.34, Vector2.ONE * scale_factor)
	_draw_halo(lift, pinch, ink)
	_draw_stock()
	if hinge > PI * 0.5:
		_draw_flap(hinge)
	if lift > 0.0:
		_draw_manuscript(lift, ink)
	_draw_pocket()
	if hinge <= PI * 0.5:
		_draw_flap(hinge)
	_draw_wax(pinch)
	_draw_splinters(lift, ink)
	draw_set_transform(Vector2.ZERO)

## [param lift] 为抽纸相位，[param pinch] 为蜡封的裂光，[param ink] 为信纸的揭晓亮度。
func _draw_halo(lift: float, pinch: float, ink: float) -> void:
	draw_texture_rect(_glow, Rect2(-237, 49, 474, 108), false, Color(INK, 0.64 * _opacity))
	draw_texture_rect(_glow, Rect2(-372, -291, 744, 520), false, Color("282952", 0.51 * _opacity))
	draw_texture_rect(_glow, Rect2(-239, -230 - 100.0 * lift, 478, 385), false, Color(LUMEN, (0.23 + 0.36 * ink) * _opacity))
	draw_texture_rect(_glow, Rect2(-103, -74, 206, 148), false, Color(CREAM, 0.71 * _opacity * pinch))
	var opening: float = smoothstep(0.07, 0.40, _time) # 印纹随进场逐步展开。
	for plate: int in range(3): # 一组错落的航邮盖销线绕过信封外侧。
		var focus: Vector2 = Vector2(109.0 - float(plate) * 85.0, -31.0 - 63.0 * lift) # 与信纸掀起的方向一致。
		var radius: float = 117.0 + float(plate) * 25.0 + 28.0 * lift # 透光的印弧从中间向外扩展。
		var alpha: float = _opacity * opening * (0.44 - float(plate) * 0.08) # 细弧留空间给主物件。
		draw_arc(focus, radius, -3.10 + float(plate) * 0.24, -3.10 + opening * (2.75 + float(plate) * 0.23), 48, Color(FOIL.lerp(LUMEN, float(plate) * 0.32), alpha), 1.55, true)
		draw_arc(focus, radius + 5.0, 0.63, 2.26, 24, Color(LUMEN, alpha * 0.55), 1.15, true)

## 封套背板、内衬与侧边厚度。在所有信纸和前兜之前绘制。
func _draw_stock() -> void:
	_face([Vector3(-HALF_WIDTH, HINGE, -11), Vector3(HALF_WIDTH, HINGE, -11), Vector3(HALF_WIDTH, BASE, -11), Vector3(-HALF_WIDTH, BASE, -11)],
		[Color("96a3c7"), Color("d8d7f1"), INDIGO, Color("68648f")], QUAD_UV)
	_face([Vector3(-HALF_WIDTH, HINGE + 5.0, -9), Vector3(HALF_WIDTH, HINGE + 5.0, -9), Vector3(HALF_WIDTH - 8.0, BASE - 7.0, -8), Vector3(-HALF_WIDTH + 8.0, BASE - 7.0, -8)],
		[INDIGO, Color("a9a4cc"), INK, Color("52436f")])
	_face([Vector3(-HALF_WIDTH, BASE, -11), Vector3(HALF_WIDTH, BASE, -11), Vector3(HALF_WIDTH - 2.0, BASE, 13), Vector3(-HALF_WIDTH + 2.0, BASE, 13)],
		[INDIGO, INK, Color("474167"), Color("7775a7")])
	_line([Vector3(-HALF_WIDTH, HINGE, -11), Vector3(HALF_WIDTH, HINGE, -11), Vector3(HALF_WIDTH, BASE, -11)], LUMEN, 1.6, 0.63)

## 纸兜在信纸未露出时自然挡住其下部；下缘沿原信封印有交错航邮边条。
func _draw_pocket() -> void:
	_face([Vector3(-HALF_WIDTH, HINGE, 10), Vector3(0, -37, 13), Vector3(HALF_WIDTH, HINGE, 10), Vector3(HALF_WIDTH - 1.0, BASE, 12), Vector3(-HALF_WIDTH + 1.0, BASE, 12)],
		[Color("9aa8ce"), Color("c9c8e3"), Color("e6e2f2"), Color("c3b7d9"), Color("737ca8")],
		[Vector2(0, 0), Vector2(0.5, 0.22), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	_face([Vector3(-HALF_WIDTH + 1.0, BASE, 12.5), Vector3(0, -19, 14), Vector3(HALF_WIDTH - 1.0, BASE, 12.5)],
		[Color("8e93bc"), Color("dcd3e9"), Color("a597c4")], [Vector2(0, 1), Vector2(0.5, 0.25), Vector2(1, 1)])
	_line([Vector3(-HALF_WIDTH, HINGE, 10), Vector3(0, -37, 13), Vector3(HALF_WIDTH, HINGE, 10)], CREAM, 2.0, 0.71)
	_line([Vector3(-HALF_WIDTH + 2.0, BASE - 1.0, 14), Vector3(0, -19, 14), Vector3(HALF_WIDTH - 2.0, BASE - 1.0, 14)], INDIGO, 1.45, 0.47)
	_line([Vector3(-HALF_WIDTH + 4.0, BASE - 13.0, 15), Vector3(HALF_WIDTH - 4.0, BASE - 13.0, 15)], INK, 1.2, 0.45)
	_line([Vector3(-HALF_WIDTH + 4.0, BASE - 4.0, 15), Vector3(HALF_WIDTH - 4.0, BASE - 4.0, 15)], CREAM, 1.2, 0.70)
	for edge: int in range(22): # 每个短斜纹只沿盒底局部压印。
		var x: float = -140.0 + float(edge) * 13.0 # 纸边上固定的局部坐标。
		_line([Vector3(x, BASE - 5.0, 15), Vector3(x + 6.0, BASE - 12.0, 15)], WAX if edge % 2 == 0 else INDIGO, 4.3, 0.72)
	_draw_address()

## 在前兜印下检验章、纸质小邮票和几行低对比的地址墨迹。
func _draw_address() -> void:
	var origin: Vector2 = _project(Vector3(-82, 30, 15)) # 印纹随封套运动。
	draw_arc(origin, 21.0, 0.38, TAU + 0.38, 31, Color(INDIGO, _opacity * 0.70), 1.8, true)
	draw_arc(origin, 15.8, 0.64, 5.55, 22, Color(INDIGO, _opacity * 0.56), 1.1, true)
	_draw_emblem(origin, 0.82, INDIGO, 0.68)
	for address: int in range(3): # 地址和盖销细线位于纸兜左下中央。
		var y: float = 22.0 + float(address) * 7.7 # 字段的局部基线。
		_line([Vector3(-55, y, 15), Vector3(-25, y + 1.0, 15), Vector3(23 - float(address) * 10.0, y, 15)], INK, 1.15, 0.43)
	_face([Vector3(86, 13, 16), Vector3(129, 13, 16), Vector3(129, 54, 16), Vector3(86, 54, 16)],
		[CREAM, Color("ffebcf"), Color("e7c99e"), Color("e4d4b7")], QUAD_UV)
	_face([Vector3(90, 17, 17), Vector3(125, 17, 17), Vector3(125, 50, 17), Vector3(90, 50, 17)],
		[INDIGO, Color("9291bd"), Color("675885"), INK])
	_draw_emblem(_project(Vector3(107.5, 34, 18)), 0.89, CREAM, 0.90)
	for tooth: int in range(8): # 小邮票上下边缘的打孔线。
		var x: float = 87.5 + float(tooth) * 5.7 # 冲孔在纸张轮廓内等距分布。
		draw_circle(_project(Vector3(x, 14.1, 18)), 0.9, Color(INDIGO, _opacity * 0.68), true, -1.0, true)
		draw_circle(_project(Vector3(x, 52.9, 18)), 0.9, Color(INDIGO, _opacity * 0.68), true, -1.0, true)

## 把整个封舌围绕轴旋转 [param angle] 弧度，介于翻开前侧和显露内侧的角度之间切换材质。
func _draw_flap(angle: float) -> void:
	var back: bool = angle > PI * 0.5 # 露出雨纹内衬时，封舌画在信纸背后。
	var lip: Array[Vector3] = [_flap_point(-HALF_WIDTH, 0, angle), _flap_point(HALF_WIDTH, 0, angle), _flap_point(89, 47, angle), _flap_point(22, 78, angle), _flap_point(0, 83, angle), _flap_point(-28, 75, angle), _flap_point(-90, 48, angle)] # 封尖略圆，左角和右角折到不同高度。
	var pale := Color("eee5f2") # 封舌外侧的纸白印纹。
	var colors: Array[Color] = [Color("adb2d6"), Color("e5e5f4"), Color("bfb4d7"), Color("b8a7ce"), Color("ac9cc6"), Color("968ab5"), Color("9fa8ce")] # 闭合外表与兜面保留色差。
	if back:
		colors = [Color("46436c"), Color("797aa7"), Color("5e5788"), INDIGO, Color("514474"), Color("634c77"), Color("475677")]
		pale = Color("dbd8ef")
	_face(lip, colors, [Vector2(0, 0), Vector2(1, 0), Vector2(0.80, 0.57), Vector2(0.58, 0.94), Vector2(0.50, 1), Vector2(0.41, 0.91), Vector2(0.20, 0.58)])
	_line([lip[0], lip[6], lip[5], lip[4], lip[3], lip[2], lip[1]], pale, 1.8, 0.77)
	_line([_flap_point(-129, 5, angle), _flap_point(-74, 41, angle), _flap_point(0, 73, angle), _flap_point(75, 40.5, angle), _flap_point(131, 5, angle)], FOIL if back else INDIGO, 1.2, 0.66)
	_line([_flap_point(-HALF_WIDTH, 1.6, angle), _flap_point(HALF_WIDTH, 1.6, angle)], INK, 1.8, 0.50)
	if back:
		for rib: int in range(8): # 内衬的雨翎细线随封舌立起，沿轴方向逐级缩短。
			var x: float = float(rib) * 32.0 - 112.0 # 内衬固定局部坐标。
			_line([_flap_point(x, 10, angle), _flap_point(x + 13.0, 27.0 + 28.0 * (1.0 - absf(x / 116.0)), angle)], Color("c2b0e0"), 1.0, 0.40)

## [param x] 为轴上横坐标，[param span] 为离轴的纸料距离；[param angle] 为围绕横轴翻折的弧度。
func _flap_point(x: float, span: float, angle: float) -> Vector3:
	return Vector3(x, HINGE + span * cos(angle), 12 + span * sin(angle))

## 带纵向弧度的多条信纸：[param lift] 决定从夹层抽出的距离，[param ink] 控制页眉与贴印亮度。
func _draw_manuscript(lift: float, ink: float) -> void:
	var underneath := Vector3(4.0, 4.8, -3.0) # 背纸错开少许可见厚度。
	_face([_leaf(-1, 0, lift) + underneath, _leaf(1, 0, lift) + underneath, _leaf(1, 1, lift) + underneath, _leaf(-1, 1, lift) + underneath],
		[Color("d8c2b5"), Color("fbebdc"), Color("c9a98e"), Color("b69799")], QUAD_UV)
	for band: int in range(6): # 曲纸的六条表面连续使用同一张纸纹。
		var top: float = float(band) / 6.0 # 每条表面在纸料中的垂直位置。
		var bottom: float = float(band + 1) / 6.0 # 下一条的开头复用本条接缝。
		var shade: Color = CREAM.lerp(Color("ca9f99"), pow(top, 2.0) * 0.64) # 夹层里的纸面比抽出的纸面更暗。
		var next: Color = CREAM.lerp(Color("ca9f99"), pow(bottom, 2.0) * 0.64) # 相邻条带连续。
		_face([_leaf(-1, top, lift), _leaf(1, top, lift), _leaf(1, bottom, lift), _leaf(-1, bottom, lift)],
			[shade.lerp(FOIL, 0.13), shade.lightened(0.10), next.lightened(0.10), next.lerp(FOIL, 0.13)],
			[Vector2(0, top), Vector2(1, top), Vector2(1, bottom), Vector2(0, bottom)])
	_line([_leaf(-1, 0, lift), _leaf(1, 0, lift), _leaf(1, 0.22, lift), _leaf(1, 0.70, lift), _leaf(1, 1, lift)], CREAM, 1.4, 0.84)
	_line([_leaf(-0.91, 0.85, lift), _leaf(-0.91, 0.05, lift), _leaf(0.91, 0.05, lift), _leaf(0.91, 0.85, lift)], FOIL, 1.6, 0.86)
	_line([_leaf(-0.85, 0.10, lift), _leaf(0.85, 0.10, lift)], INDIGO, 0.9, 0.55)
	for corner: int in range(2): # 左右页首压入雨珠形的金箔角花。
		var side: float = -1.0 if corner == 0 else 1.0 # 在不对称翻页姿态下保持金箔贴在纸上。
		_line([_leaf(0.88 * side, 0.25, lift), _leaf(0.75 * side, 0.15, lift), _leaf(0.86 * side, 0.07, lift), _leaf(0.88 * side, 0.13, lift), _leaf(0.75 * side, 0.15, lift)], FOIL, 1.45, 0.77)
	for rule: int in range(4): # 纸页左半部的信笺墨行在抽纸位置够高时才出现。
		var y: float = 0.31 + float(rule) * 0.105 # 左列的行距随纸张一同变形。
		var right: float = 0.22 - float(rule % 3) * 0.12 # 长短不同的笔段对应真实换行。
		_line([_leaf(-0.78, y, lift), _leaf(-0.42, y + 0.005, lift), _leaf(right, y, lift)], INK, 1.7, 0.49 * ink)
		_line([_leaf(right + 0.07, y, lift), _leaf(right + 0.15, y - 0.009, lift)], WAX, 1.25, 0.53 * ink)
	var baseline: Vector2 = _project(_leaf(-0.77, 0.26, lift)) # 墨题跟随实际信纸运动，从信件内部揭晓。
	var font: Font = ThemeDB.fallback_font # 复用战斗界面字形回退。
	draw_string(font, baseline, Global.localization.revision_text("ui.adventure.skills.rainy_postman_letter_art._draw_manuscript", "予 你"), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 23, Color(INK, _opacity * ink))
	_draw_leaf_stamp(lift, ink)

## [param x] 为 -1 至 1 的横向纸面位置，[param v] 为向下的纸面比例，[param lift] 是抽出量。
func _leaf(x: float, v: float, lift: float) -> Vector3:
	var flex: float = sin(lift * PI) # 抽纸越过信封口的中段时弯曲最大。
	return Vector3(x * (117.0 - 10.0 * v * (1.0 - lift)) + 9.0 * lift + (v - 0.5) * flex * 15.0,
		-64.0 - 153.0 * lift + 145.0 * v + x * 7.0 * flex, 2.0 + 16.0 * lift + 19.0 * sin(v * PI) * (1.0 - lift * 0.63) - 6.5 * x * x)

## 用 [param lift] 定位信纸上的印章，以 [param ink] 让烫金的细齿和注销波纹分批可见。
func _draw_leaf_stamp(lift: float, ink: float) -> void:
	var center: Vector2 = _project(_leaf(0.48, 0.34, lift)) # 印章被压在右半张纸上。
	var pulse: float = 1.0 + 0.26 * sin(ink * PI) # 烫印从短促膨胀收为清楚的双圈墨迹。
	var radius: float = 23.0 * pulse # 大章与封套上的小邮票尺寸不同。
	draw_circle(center, radius + 2.0, Color(FOIL, _opacity * ink * 0.23), true, -1.0, true)
	draw_arc(center, radius, -0.18, TAU - 0.18, 44, Color(WAX, _opacity * ink * 0.90), 2.2, true)
	draw_arc(center, radius - 5.0, 0.32, 6.08, 40, Color(INDIGO, _opacity * ink * 0.80), 1.1, true)
	_draw_emblem(center, 1.08 * pulse, WAX, 0.92 * ink)
	var ink_teeth := PackedVector2Array() # 八角邮局日期环周围的细齿合批绘制。
	for tooth: int in range(24): # 细齿的数量固定，避免在高分辨率额外增加绘制量。
		var direction: Vector2 = Vector2.from_angle(float(tooth) * TAU / 24.0) # 朝向印章边缘的径向。
		ink_teeth.append(center + direction * (radius - 4.0))
		ink_teeth.append(center + direction * (radius - 1.2))
	draw_multiline(ink_teeth, Color(WAX, _opacity * ink * 0.78), 1.0, true)
	for stripe: int in range(3): # 邮戳的盖销波纹从印面延展到右缘。
		var y: float = 0.44 + float(stripe) * 0.07 # 低于主章中心，随着纸弧起伏。
		_line([_leaf(0.43, y, lift), _leaf(0.62, y + 0.035, lift), _leaf(0.82, y - 0.02, lift)], WAX, 1.4, 0.65 * ink)

## 左右短翎夹住一颗邮差水滴。[param center] 为投影位置，[param scale_factor] 为比例，[param ink]、[param alpha] 为印色及浓度。
func _draw_emblem(center: Vector2, scale_factor: float, ink: Color, alpha: float) -> void:
	var scale_vec: Vector2 = Vector2.ONE * scale_factor # 同一徽记用于蜡面和两类邮戳。
	var mark := PackedVector2Array([center + Vector2(0, -10) * scale_vec, center + Vector2(5, -1) * scale_vec, center + Vector2(5, 4) * scale_vec, center + Vector2(0, 8) * scale_vec, center + Vector2(-5, 4) * scale_vec, center + Vector2(-5, -1) * scale_vec, center + Vector2(0, -10) * scale_vec]) # 雨滴的尖顶和凸底。
	draw_polyline(mark, Color(ink, _opacity * alpha), 1.15 * scale_factor, true)
	var wings := PackedVector2Array() # 倒短翎如同航邮徽记的横线。
	for wing: int in range(4): # 左右两侧分别保留两条墨纹。
		var facing: float = -1.0 if wing < 2 else 1.0 # 左右镜像。
		var y: float = float(wing % 2) * 4.1 # 上方展开，下方收窄。
		wings.append(center + Vector2(facing * (13.5 - y), y - 1.0) * scale_vec)
		wings.append(center + Vector2(facing * 7.0, y + 2.4) * scale_vec)
	draw_multiline(wings, Color(ink, _opacity * alpha * 0.86), 1.13 * scale_factor, true)

## [param pinch] 为蜡面压痕，蜡从完整有边缘的凸印裂为释放惯性的角块。
func _draw_wax(pinch: float) -> void:
	var burst: float = smoothstep(0.27, 0.55, _time) # 碎蜡从封舌根部脱开后留有可见位移。
	if burst >= 1.0:
		return
	var center: Vector2 = _project(Vector3(0, 5.0, 22.0)) # 原来把封舌和纸兜粘在一起的蜡面位置。
	var edge_opacity: float = 1.0 - smoothstep(0.31, 0.78, burst) # 碎块逐渐消失，留出后层信纸。
	if burst <= 0.0:
		var rim := PackedVector2Array() # 蜡边不完全规则，保留滴注后凝固的形状。
		for vertex: int in range(42): # 该蜡环只在完整封印帧绘制。
			rim.append(center + _wax_edge(float(vertex) * TAU / 41.0))
		draw_texture_rect(_glow, Rect2(center - Vector2(37, 31), Vector2(74, 73)), false, Color(INK, _opacity * 0.81))
		draw_colored_polygon(rim.slice(0, -1), Color(WAX.darkened(0.22), _opacity))
		draw_polyline(rim, Color(Color("e383a1").lerp(CREAM, pinch * 0.67), _opacity), 2.5, true)
		draw_circle(center - Vector2(1, 1.2), 16.2, Color(WAX, _opacity), true, -1.0, true)
		draw_arc(center, 15.4, -2.36, 3.56, 32, Color(Color("ef9aaf"), _opacity * 0.79), 1.65, true)
		_draw_emblem(center, 0.87, CREAM, 0.86)
		var crack: float = smoothstep(0.18, 0.27, _time) # 印心先出现发白的细裂纹。
		draw_polyline(PackedVector2Array([center + Vector2(-12, -16), center + Vector2(-3, -7), center + Vector2(-8, 0), center + Vector2(6, 4), center + Vector2(2, 12), center + Vector2(10, 20)]), Color(CREAM, _opacity * crack), 1.5, true)
		return
	for shard: int in range(6): # 崩开的碎块保持蜡印原始弧形边缘。
		var start: float = -0.41 + float(shard) * TAU / 6.0 # 原蜡盘中该碎块的扇区起点。
		var axis: Vector2 = Vector2.from_angle(start + PI / 6.0) # 沿破裂方向抛散。
		var origin: Vector2 = center + axis * (11.0 + float(shard % 3) * 12.0) * burst + Vector2(0, 51.0 * burst * burst) # 初始推力与下坠分开。
		var points := PackedVector2Array([origin + Vector2(1.8, -2.1).rotated(start * 1.8)]) # 碎块破面呈错角而非统一三角。
		for edge: int in range(7): # 由局部弧线重建碎片原环，抛出时沿自身方向旋转。
			var angle: float = start + float(edge) * (TAU / 6.0 - 0.035) / 6.0 # 碎块之间保留细裂缝。
			points.append(origin + _wax_edge(angle).rotated(burst * (0.87 + float(shard) * 0.14)))
		draw_colored_polygon(points, Color(WAX.darkened(0.10 + float(shard % 3) * 0.12), _opacity * edge_opacity))
		draw_polyline(points, Color(Color("ffb1b7").lerp(CREAM, pinch * 0.76), _opacity * edge_opacity * 0.92), 1.55, true)

## 依据 [param angle] 得出一圈不规则的蜡缘投影。
func _wax_edge(angle: float) -> Vector2:
	var ripple: float = 1.0 + 0.069 * sin(angle * 7.0 + 0.5) + 0.047 * cos(angle * 11.0 - 0.6) # 手滴封蜡留下大小不同的凸起。
	return Vector2.from_angle(angle) * Vector2(24.0, (22.5 - 2.5 * absf(_pitch))) * ripple

## 根据 [param lift]、[param ink] 绘制断蜡的短碎芒和信纸揭晓时的纸纤维亮点。
func _draw_splinters(lift: float, ink: float) -> void:
	var rupture: float = clampf((_time - 0.27) / 0.36, 0.0, 1.0) # 亮点与真实封蜡在同一时刻跳起。
	var gleam: float = sin(rupture * PI) * _opacity # 散落后迅速熄掉。
	var seal: Vector2 = _project(Vector3(0, 7, 24)) # 蜡屑从封印中部向侧边溅出。
	var slashes := PackedVector2Array() # 同一批薄亮线集中提交。
	for piece: int in range(15): # 小碎屑与六块有形碎蜡使用不同尺度。
		var direction: Vector2 = Vector2.from_angle(float(piece) * 2.39996) # 均匀但不规则的溅射方向。
		var p: Vector2 = seal + direction * (25.0 + (69.0 + float(piece % 6) * 14.0) * rupture) + Vector2(0, 81.0 * rupture * rupture) # 短射线后接引力下坠。
		slashes.append(p - direction * (3.0 + float(piece % 3) * 3.0))
		slashes.append(p)
	draw_multiline(slashes, Color(Color("ffced3"), gleam), 2.05, true)
	var opening: float = sin(ink * PI) * _opacity # 打印光沿信纸边缘聚合，揭晓完成后让出章面。
	for glint: int in range(9): # 边缘亮点分布在信纸两侧和顶端。
		var x: float = -0.96 + float(glint) * 0.24 # 取实际纸幅上沿作为亮点起点。
		var p: Vector2 = _project(_leaf(x, 0.01, lift)) + Vector2(x * ink * 33.0, -5.0 - float(glint % 4) * ink * 23.0) # 纸张甩动时细光有轻微惯性。
		var radius: float = 2.7 + float(glint % 3) * 2.1 # 两种大小的折光点丰富纸边。
		draw_line(p - Vector2(radius, 0), p + Vector2(radius, 0), Color(CREAM, opening * 0.91), 1.0, true)
		draw_line(p - Vector2(0, radius * 1.3), p + Vector2(0, radius * 1.3), Color(LUMEN, opening * 0.96), 1.2, true)

## 把局部 [param point] 以当前俯仰和偏航转入镜头；返回相对于信件中心的透视投影。
func _project(point: Vector3) -> Vector2:
	var camera: Vector3 = point.rotated(Vector3.RIGHT, _pitch).rotated(Vector3.UP, _yaw) # 正深度靠近镜头。
	return Vector2(camera.x, camera.y) * FOCAL / maxf(FOCAL - camera.z, 120.0)

## [param vertices] 每点对应一色 [param colors]；提供 [param atlas] 时按原纸面比例贴附纤维。
func _face(vertices: Array[Vector3], colors: Array[Color], atlas: Array[Vector2] = []) -> void:
	var points := PackedVector2Array() # 透视后的多边形，色条随实际各个面一起转动。
	var paint_colors := PackedColorArray() # 阴影和材质颜色随整封信统一退场。
	var signed_area: float = 0.0 # 边缘转到几乎不可见时跳过，以免提交退化封舌。
	for vertex: int in range(vertices.size()): # 几何点与每点材质色一一对应。
		var point: Vector2 = _project(vertices[vertex]) # 当前几何点的投影。
		if vertex > 0:
			signed_area += points[-1].cross(point)
		points.append(point)
		paint_colors.append(Color(colors[vertex], _opacity))
	signed_area += points[-1].cross(points[0])
	if absf(signed_area) < 0.5:
		return
	draw_polygon(points, paint_colors, PackedVector2Array(atlas), _grain if not atlas.is_empty() else null)

## [param vertices] 是待投影轮廓，以 [param ink]、[param width]、[param alpha] 绘制一笔局部印边。
func _line(vertices: Array[Vector3], ink: Color, width: float, alpha: float) -> void:
	var points := PackedVector2Array() # 折痕和墨线与实体几何共用投影。
	for point: Vector3 in vertices: # 每个边缘顶点都映射到信封局部画布。
		points.append(_project(point))
	draw_polyline(points, Color(ink, _opacity * alpha), width, true)

## 生成一张固定的细麻纸纹；所有纸面仅需同一张 128×96 色纹理。
static func _make_grain() -> Texture2D:
	var rng := RandomNumberGenerator.new() # 纸纹生成器独立于抽角色、战斗和卡牌随机数。
	rng.seed = 89723
	var bytes := PackedByteArray() # 不留 CPU 图像副本，直接按连续 RGB 写入。
	bytes.resize(128 * 96 * 3)
	for y: int in range(96): # 纵列略有纤维的长短变化。
		for x: int in range(128): # 散粒和斜织纹在单位像素位置叠加。
			var grain: float = sin(float(x) * 1.16 + cos(float(y) * 0.24) * 2.5) * 5.4 # 裁纸时留下不均匀长条压纹。
			var cloud: float = cos(float(x) * 0.17 + float(y) * 0.21) * 3.8 + sin(float(y) * 0.14) * 3.1 # 纸浆浓淡形成非常低对比的斑。
			var light: int = clampi(roundi(244.0 + grain + cloud - rng.randf() * 14.0), 193, 255) # 少量暖灰纤维会在高光里显露。
			var pixel: int = (y * 128 + x) * 3 # RGB 三通道的首位索引。
			bytes[pixel] = light
			bytes[pixel + 1] = maxi(0, light - 2)
			bytes[pixel + 2] = maxi(0, light - 6)
	return ImageTexture.create_from_image(Image.create_from_data(128, 96, false, Image.FORMAT_RGB8, bytes))
