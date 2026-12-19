## 卖出后的局部收银动作，与实际交易的验证和扣款分离。
extends Node

## 收银硬币的瞬态绘图节点。
const ShopFx := preload("res://scripts/rift/ui/production/rift_commerce_shop_fx.gd")

## [param ghost] 是可释放的卖出物图像，[param origin] 是其中心，[param wallet] 是硬币收银位置。
## [param done] 在店主接走物品时释放选物流程；硬币可在之后继续飞行。
func sell(ghost: Control, origin: Vector2, wallet: Vector2, done: Callable = Callable()) -> void:
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.pivot_offset = ghost.size * 0.5
	ghost.position = origin - ghost.pivot_offset
	var catch_point := origin + Vector2(88, -60) # 店主接住道具的柜台深处。
	var motion := ghost.create_tween().set_ignore_time_scale(true) # 缩小模拟向柜台深处抛送。
	motion.tween_property(ghost, "position", ghost.position + Vector2(36, -95), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	motion.parallel().tween_property(ghost, "rotation", -0.34, 0.16)
	motion.tween_property(ghost, "position", catch_point - ghost.pivot_offset, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	motion.parallel().tween_property(ghost, "scale", Vector2(0.32, 0.32), 0.14)
	motion.tween_callback(_coins.bind(catch_point, wallet))
	if done.is_valid():
		motion.tween_callback(_notify.bind(done))
	motion.tween_callback(ghost.queue_free)

## [param point] 为交货位置，[param wallet] 为账本图标中心，均为工台坐标。
func _coins(point: Vector2, wallet: Vector2) -> void:
	var coins := ShopFx.new() # 硬币尾声与下一笔交易独立。
	get_parent().add_child(coins)
	coins.position = point
	coins.z_index = 30
	coins.coins(wallet - point)
	RiftUiFeedback.cue(self, "coin")

## [param callback] 可能在工件移除时失效，仅通知仍存在的接收方。
func _notify(callback: Callable) -> void:
	if callback.is_valid():
		callback.call()
