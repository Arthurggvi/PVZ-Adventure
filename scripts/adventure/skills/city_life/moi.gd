## 哔哔外卖骑手。急停后，蛋糕盒绕握把的中点摆动，幽灵从外卖箱后探出。
extends "res://scripts/adventure/skills/city_life/stage.gd"

## 图集上手柄中央的坐标，两端的绿带都随拳头移动。
const GRIP := Vector2(328, 772)
## 左右承重带的起点，避开拇指和指尖。
const ANCHORS: Array[Vector2] = [Vector2(232, 786), Vector2(419, 770)]
## 盒盖两只铜环内圈的中心。
const SLOTS: Array[Vector2] = [Vector2(1082, 206), Vector2(1381, 214)]
## 盒子绕两孔中点悬挂。
const TOP := Vector2(1231.5, 210.0)
## 角色及其握把。
var _courier: Sprite2D
## 单独绕提手摇摆的蛋糕盒。
var _cake: Sprite2D
## 对手里的蛋糕发愁的小幽灵。
var _ghost: Sprite2D

## 提带置于蛋糕盒前，始终从握把下方进入铜环。
func build() -> void:
	_courier = piece(Rect2(45, 0, 932, 1018), GRIP, 2)
	_cake = piece(Rect2(983, 115, 493, 427), TOP)
	_ghost = piece(Rect2(1085, 647, 321, 268), Vector2(1248, 774))
	front.draw.connect(_straps)

## 用 [param t] 秒还原急停、亮出订单和蛋糕盒的阻尼摆动。幽灵从另一边稍后追上。
func pose(t: float) -> void:
	var brake := smoothstep(0.065, 0.37, t) # 角色向顾客探身。
	var glance := smoothstep(0.32, 0.67, t) # 停住后头歪向一侧。
	var hold := Vector2(134, 348) + Vector2(-6, -27) * brake + Vector2(6, 11) * glance # 提手恢复稳定。
	var phase := maxf(t - 0.16, 0.0) # 摆动滞后于上身。
	var swing := 0.51 * cos(phase * 12.4) * exp(-3.2 * phase) # 保持提带长度，摆幅逐次减小。
	_courier.transform = joint(hold, -0.069 + 0.095 * brake - 0.082 * glance, 0.382 + 0.020 * brake)
	_cake.transform = joint(hold + Vector2(0, 72).rotated(swing), 0.017 + swing, 0.342)
	var spirit := smoothstep(0.20, 0.59, t) # 追上右肩后向上浮动。
	_ghost.transform = joint(Vector2(324 + 41 * spirit, 358 - spirit * 182 - 21 * sin(t * 7.5)), 0.18 * cos(t * 8.4), 0.215 + 0.071 * spirit)
	_ghost.modulate.a = spirit * 0.94

## 两段织带都从当前握把反算至当前铜环。端点之间画实带和细反光边，不在原画上烘焙带子。
func _straps() -> void:
	for i: int in 2: # 两侧分别换算端点，提手与盒子不共用倾角。
		var grip := _courier.transform * (ANCHORS[i] - GRIP) # 手指外侧的承重点。
		var hole := _cake.transform * (SLOTS[i] - TOP) # 悬挂孔与盒子同转。
		var edge := (hole - grip).normalized().orthogonal() * 2.1 # 迎光的缎带边。
		front.draw_line(grip, hole, Color("112524"), 7.5, true)
		front.draw_line(grip, hole, Color("245149"), 5.7, true)
		front.draw_line(grip + edge, hole + edge, Color("729277"), 1.25, true)
	var visor := _courier.transform * (Vector2(848, 430) - GRIP) # 头盔上挂着的一滴雨。
	var drip := clampf((age - 0.48) / 0.32, 0.0, 1.0) # 先积聚，再落到画外。
	var bead := visor + Vector2(48.0 * drip, 163.0 * drip * drip) # 顺着檐口甩出。
	spark(visor, 11.0, Color("ffc56d"), 1.0 - smoothstep(0.0, 0.13, absf(age - 0.46)))
	if drip > 0.0 and drip < 1.0:
		front.draw_line(bead, bead - Vector2(1.0, 11.0 * drip), Color("fff3e7", 1.0 - drip), 2.5, true)
