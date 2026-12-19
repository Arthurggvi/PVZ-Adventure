## 商店卖出后的三枚收银硬币。
extends Node2D

## 收银位置用于卖出后记账的硬币弧线。
var wallet: Vector2
## 当前归一化进度。
var phase: float

## [param target] 为相对于发射点的收银落点。
func coins(target: Vector2) -> void:
	wallet = target
	var motion := create_tween().set_ignore_time_scale(true) # 三枚硬币同享一次节点生命周期。
	motion.tween_method(_advance, 0.0, 1.0, 0.46)
	motion.tween_callback(queue_free)

## [param value] 更新归一化动作进度，空闲时不重绘。
func _advance(value: float) -> void:
	phase = value
	queue_redraw()

## 铜币依次入账，尾迹之外不画任何东西。
func _draw() -> void:
	for index: int in 3: # 每枚币错开相同的一小段时间。
		var flight := clampf((phase - index * 0.11) / 0.78, 0.0, 1.0) # 单枚币的归一化行程。
		if flight <= 0 or flight >= 1:
			continue
		var center := wallet * flight - Vector2.DOWN * sin(PI * flight) * (55 + index * 8) # 收银弧线。
		draw_circle(center, 5.0, Color("#9a602b"))
		draw_circle(center - Vector2.ONE, 3.7, Color("#f7d77a"))
