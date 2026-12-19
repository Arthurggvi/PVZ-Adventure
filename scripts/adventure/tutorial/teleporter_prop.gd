## 戴夫道具使用同一手绘造型。落地与手持共用本体和各自演出的光电脉冲。
extends Node2D

## 锈铜、钢壳、紫铜电极与玻璃的绘制调色。
const INK := Color("2e292b")
const IRON := Color("5c6762")
const BRASS := Color("b99756")
const LIGHT := Color("e9cb82")
const GLASS := Color("163b42")
const CYAN := Color("85f2d7")
## 同一块仪表字体用来刻机器铭牌。
const FONT := preload("res://assets/fonts/方正少儿_GBK.ttf")
## 从左到右是红、绿、蓝三枚按钮。
const SWITCH_COLORS := [Color("d97152"), Color("9cc957"), Color("50a5d1")]
## 电量为 0 时停机、1 时满格。
var power := 0.0
## 电极开始点亮后的秒数，空闲时不重画。
var _elapsed := 0.0
## 上一次按键，-1 表示没有按键正在弹起。
var _switch := -1
## 按键按下后用于弹簧回弹的时间（秒）。
var _press := 0.0

## 静态道具不需要逐帧重绘。
func _ready() -> void:
	set_process(false)

## [param amount] 是目标蓄电量；[param button] 为刚被按下的红/绿/蓝按钮，-1 只更新电量。
func energize(amount: float, button: int = -1) -> void:
	power = clampf(amount, 0.0, 1.0)
	if button >= 0:
		_switch = button
		_press = 0.29
	set_process(power > 0.0 or _press > 0.0)
	queue_redraw()

## [param delta] 只驱动灯丝、读数及可见按键位置。
func _process(delta: float) -> void:
	_elapsed += delta
	_press = maxf(0, _press - delta)
	set_process(power > 0.0 or _press > 0.0)
	queue_redraw()

## 机箱以铜皮斜面、胶木面板、卡扣与脚架表现体积。
func _draw() -> void:
	_plate([Vector2(-90,-24), Vector2(-75,-20), Vector2(-76,8), Vector2(-94,9)], IRON)
	_plate([Vector2(58,-21), Vector2(88,-29), Vector2(85,3), Vector2(61,10)], IRON)
	_plate([Vector2(64,-96), Vector2(99,-106), Vector2(92,-18), Vector2(63,-1)], Color("696052"))
	_plate([Vector2(-68,-118), Vector2(-40,-131), Vector2(80,-127), Vector2(99,-106), Vector2(66,-94)], LIGHT)
	_plate([Vector2(-89,-96), Vector2(-70,-116), Vector2(67,-114), Vector2(79,-97),
		Vector2(68,-4), Vector2(-79,1)], BRASS, 5.0)
	_plate([Vector2(-76,-87), Vector2(65,-87), Vector2(57,-12), Vector2(-70,-8)], Color("63563c"))
	_plate([Vector2(-65,-82), Vector2(56,-83), Vector2(53,-58), Vector2(-64,-57)], LIGHT, 2.3)
	draw_string(FONT, Vector2(-54,-62), Global.localization.revision_text("ui.guide.teleporter_prop._draw", "传送机"), HORIZONTAL_ALIGNMENT_LEFT, -1, 23, INK)
	draw_line(Vector2(-58,-109), Vector2(62,-107), Color("f1d59a"), 2.0, true)
	draw_line(Vector2(-69,-13), Vector2(56,-17), Color("9d7e49"), 2.0, true)
	for corner: Vector2 in [Vector2(-73,-94), Vector2(63,-94), Vector2(-72,-16), Vector2(60,-17)]: # 黄铜面板铆钉。
		draw_circle(corner, 4.0, INK, true, -1.0, true)
		draw_line(corner + Vector2(-1.5,1), corner + Vector2(1.5,-1), LIGHT, 1.0, true)
	for slot: int in range(4): # 右侧凹入导热格栅。
		var point := Vector2(83, -82 + slot * 11) # 沿机箱侧面透视缩短。
		draw_line(point, point + Vector2(9,-4), INK, 3.0, true)
	_draw_buttons()
	_draw_coil()

## 按键下沉与琥珀读数独立呈现，让每次误按有可读反馈。
func _draw_buttons() -> void:
	for index: int in range(3): # 从左至右保持相同颜色位置。
		var point := Vector2(-46 + index * 37, -35 - index * 0.6) # 机箱前面的胶木按钮座。
		var depth: float = 5.0 * sin(_press / 0.29 * PI) if _switch == index else 0.0 # 局部机械回弹。
		var tint: Color = SWITCH_COLORS[index] # 活跃按钮高光跟随相同颜色。
		draw_circle(point, 13, INK, true, -1.0, true)
		draw_circle(point + Vector2(0, -3 + depth), 9, tint, true, -1.0, true)
		draw_arc(point + Vector2(0, -3 + depth), 6, -2.65, -0.46, 12, tint.lightened(0.53), 1.4, true)
		if depth > 0.0:
			draw_arc(point, 16 + depth, 0, TAU, 36, Color(tint, 0.38), 1.5, true)
	var status := Vector2(52,-39) # 右端独立的上电指示。
	draw_circle(status, 4.8, INK, true, -1.0, true)
	draw_circle(status, 2.9, Color("e4b35c").lerp(CYAN, power) if power > 0.0 else Color("774638"), true, -1.0, true)

## 玻璃磁线圈由电极、透射高光与逐格读数构成。
func _draw_coil() -> void:
	_plate([Vector2(-40,-120), Vector2(-38,-161), Vector2(-24,-173), Vector2(28,-171),
		Vector2(41,-159), Vector2(44,-119)], GLASS)
	_plate([Vector2(-41,-119), Vector2(46,-119), Vector2(43,-108), Vector2(-40,-107)], IRON, 2.6)
	_plate([Vector2(-39,-162), Vector2(-27,-175), Vector2(29,-174), Vector2(43,-162),
		Vector2(33,-156), Vector2(-30,-157)], Color("d1a66a"), 2.5)
	var flicker: float = 0.78 + 0.22 * sin(_elapsed * 25.0) # 满电时的灯丝跳动幅度。
	for index: int in range(5): # 线圈从底部依次上电。
		var y: float = -126.0 - index * 6.3 # 六像素盘绕高度。
		var charge: float = clampf(power * 5.0 - index, 0.0, 1.0) * flicker # 当前一匝亮度。
		var coil: PackedVector2Array = PackedVector2Array([Vector2(-24,y-4),Vector2(-16,y+1),
			Vector2(1,y+2),Vector2(18,y),Vector2(25,y-4)]) # 椭圆前半周留出背面暗边。
		draw_polyline(coil, Color("74574e").lerp(CYAN, charge), 3.3, true)
		if charge > 0.0:
			draw_polyline(coil, Color(CYAN, 0.18 * charge), 10.0, true)
	draw_polyline(PackedVector2Array([Vector2(-29,-153),Vector2(-31,-132),Vector2(-27,-125)]),
		Color(0.65,0.94,0.82,0.42), 2.8, true)

## [param points] 为道具局部坐标铆板外形；[param fill] 和 [param rim] 分别为板色与描边像素。
func _plate(points: Array[Vector2], fill: Color, rim: float = 3.0) -> void:
	var path := PackedVector2Array(points) # 填色、闭合描边共用同一路径。
	draw_colored_polygon(path, fill)
	path.append(path[0])
	draw_polyline(path, INK, rim, true)
