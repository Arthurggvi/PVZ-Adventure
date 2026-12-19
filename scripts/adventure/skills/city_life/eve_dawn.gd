## 启明星的通行信号。只有被动独立完成转阵营时亮绿灯，锚点由原效果追随真实目标。
extends "res://scripts/adventure/skills/eve_dawn_star_visual.gd"

## 灯相和雪徽。
const Patrol := preload("res://scripts/adventure/skills/city_life/eve_patrol.gd")
## 放行的短暂余光。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")

## 准备专属信号灯后交回原生生命周期。
func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	super()

## 小灯从成功转向的敌人身后升起，向右的两个箭头表示新的行进方向。
func _draw() -> void:
	var u := smoothstep(0.0, 0.37, _age) # 出现时从肩头升到帽沿。
	var a := Fx.gate(_age, 0.0, 0.08, 0.37, LIFETIME) # 仍在原生窗口内退出。
	var p := Vector2(4.0, -16.0 - 42.0 * u) # 相对目标碰撞中心。
	var green := Color("5effd7", a) # 放行时的冷绿灯。
	Fx.glow(self, p, Vector2(87, 102), Color(green, a * 0.63))
	Patrol.signal_lamp(self, p, 64.0, 2 if _age > 0.105 else 1, a)
	for i: int in 2: # 仅指示方向，不产生额外点选区。
		var at := p + Vector2(17 + 12 * i + 11 * u, 11) # 顺着转向漂出。
		draw_polyline(PackedVector2Array([at + Vector2(-6, -7), at, at + Vector2(-6, 7)]), green, 3, true)
