## 保留中央拱廊的净空，同时限制出战栏高度。备选板与临时拖动层继续使用战斗画布原来的比例。
extends CardSlotRoot

## [method CardSlotRoot.configure_battle_layout] 给出工具栏右边界。
## 档案在本场另有缩放。余量不足时才压窄票夹，中心始终参考实际画布。
func _fit_battle_bar() -> void:
	if not _combat_layout or not is_instance_valid(_right_tool):
		return
	position.x = maxf(143.0,_selection_x)
	super()
	var limit := 1.0 if Global.mobile.enabled else (0.8 if OS.has_feature("mobile") else 0.735) # 手机上先收窄两排间隙，保留原生票面。
	_battle_bar.scale = Vector2.ONE * minf(limit,_battle_bar.scale.x)
	var center := get_global_transform_with_canvas().affine_inverse()*(get_viewport_rect().size*0.5) # 视口中心换到卡槽坐标。
	var span := _battle_bar.get_combined_minimum_size().x*_battle_bar.scale.x # 同一行中的阳光、翻页、卡片和工具。
	var room := _right_tool.global_position.x-_battle_bar.global_position.x-span-6.0 # 不占用速度键。
	position.x += roundf(clampf(center.x-_battle_bar.position.x-span*0.5,0.0,maxf(0,room)))
